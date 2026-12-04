"
A SoilIndexedCollection is a collection of objects that is reachable through
several indexes at once. The index is a SoilIndexedDictionary (#index:selector:): it
holds every element under its primary key, which the collection takes from the element by the
selector it was given. The keys are those of a dictionary, a string shorter than the key size is
ordered by its length first, as in any dictionary. The collection refuses an element whose primary
key is taken already. Every SoilDerivedIndex added with #addIndex: derives its own key from the
objects that are added, so the same object can be looked up by different properties; behind the
attribute its key carries the primary key of the element as the bytes of the number the primary
orders it by. The index has to be set before derived indexes are added.

#add: builds all keys first, so a value that cannot be indexed fails before anything is written,
and refuses an element whose primary key, or whose value in a unique derived index, is taken.

A derived index that is multi key, see SoilDerivedIndex>>#beMultiKey, holds an element under one key for each
value of a collection its selector answers. #add: writes an entry for each, #remove: takes them all out, every one
has to be there, and #update: compares the values the element had with the ones it has and writes the differences
only. The primary key, and with it the size of the collection, counts elements; the size of a multi key index counts
entries, and an element that is found by two values of a range is found twice.

A derived index of a big collection is added with #addIndexInBackground: and built in portions, see there and
#buildNextPortionOf:size:, instead of in one transaction by #addIndex:. Until the last portion the index is building:
#add:, #update: and #remove: keep it up to date, and are tolerant of an entry that is not there yet, but a query
does not use it.

Take care: like SoilIndexedDictionary a SoilIndexedCollection has to be a root
object of the database.
"
Class {
	#name : #SoilIndexedCollection,
	#superclass : #Object,
	#instVars : [
		'transaction',
		'index',
		'indexSelector',
		'derivedIndexes',
		'writtenKeys'
	],
	#category : #'Soil-Core-Index-Common'
}

{ #category : #accessing }
SoilIndexedCollection class >> defaultPortionSize [
	"how many elements of the primary a portion of the build of an index in the background goes through"
	^ 1000
]

{ #category : #accessing }
SoilIndexedCollection class >> soilTransientInstVars [
	^ #( transaction writtenKeys )
]

{ #category : #adding }
SoilIndexedCollection >> add: anObject [
	| value keys primaryKey objectId |
	index ifNil: [ ^ SoilUnsupportedError signal: 'the collection has no index' ].
	self registerRecordCheck.
	"all keys first, so that nothing is written for a value that cannot be indexed"
	value := anObject perform: indexSelector.
	primaryKey := self primaryKeyBytesForValue: value.
	keys := derivedIndexes collect: [ :each | each keysFor: anObject primaryKey: primaryKey ].
	self assertPrimaryFree: value.
	derivedIndexes with: keys do: [ :each :eachKeys |
		each isUnique ifTrue: [ eachKeys do: [ :key | self assertFreeKey: key of: anObject in: each ] ] ].
	objectId := index at: value put: anObject.
	self rememberAddedKey: (self primaryIndexKeyOf: value) objectId: objectId in: index.
	derivedIndexes with: keys do: [ :each :eachKeys |
		eachKeys do: [ :key | self addKey: key objectId: objectId to: each ].
		eachKeys isEmpty ifFalse: [
			self rememberKeys: (eachKeys collect: [ :key | each indexKey: key ]) objectId: objectId in: each ] ].
	^ anObject
]

{ #category : #adding }
SoilIndexedCollection >> addIndex: anIndex [
	"adds a derived index and builds it from the elements the collection holds, in the transaction of
	the caller. The elements this transaction added before are held as well. Every key is built first,
	so a value that cannot be indexed, or a value that is held twice in a unique index, fails before
	anything is written: the collection does not have the index then, and the journal of the
	transaction holds nothing of it. The keys and the object ids of all elements are kept in memory
	meanwhile. The commit fails with a SoilIndexHasConcurrentChange when another transaction
	changed the primary or an element since this one read, see SoilIndexRebuildCheck"
	| entries elementIds |
	self assertCanAdd: anIndex.
	anIndex primaryKeySize: self primaryKeySize.
	transaction ifNil: [
		"not a root yet, so it holds no element and has nothing to build"
		derivedIndexes add: anIndex.
		^ anIndex ].
	elementIds := Set new.
	entries := self entriesOf: anIndex elementIds: elementIds.
	transaction makeRoot: anIndex.
	entries do: [ :each | self addKey: each key objectId: each value to: anIndex ].
	derivedIndexes add: anIndex.
	transaction addCommitValidation: (SoilIndexRebuildCheck indexId: index id elementIds: elementIds).
	^ anIndex
]

{ #category : #adding }
SoilIndexedCollection >> addIndexInBackground: anIndex [
	"adds a derived index that is built in portions, in the transactions of later calls of #buildNextPortionOf:size:,
	instead of at once as #addIndex: does it. For a collection that is too big to be built in one transaction,
	which would have to hold every key in memory and would fail whenever another transaction writes an element
	meanwhile. Only for an index that is not unique, one that is is refused with a SoilUnsupportedError: a
	value held twice would only be seen when the build gets to it, with the index half built; it is added with
	#addIndex:. A multi key index is fine.

	The transaction writes the collection and the index as building and nothing else. A transaction that
	read the collection before and writes an element finds the record of the collection changed and fails at its
	commit, see SoilCollectionRecordCheck; one that reads it afterwards finds the index and keeps it up to date.
	The index is not read until it is complete: a query on its property is a full scan.
	A collection that is not a root yet holds no element and the index is complete"
	self assertCanAdd: anIndex.
	anIndex isUnique ifTrue: [
		^ SoilUnsupportedError signal: 'derived index on #' , anIndex selector asString , ': a unique index is not built in the background, add it with #addIndex:' ].
	anIndex primaryKeySize: self primaryKeySize.
	transaction ifNil: [
		derivedIndexes add: anIndex.
		^ anIndex ].
	anIndex beBuilding.
	transaction makeRoot: anIndex.
	derivedIndexes add: anIndex.
	^ anIndex
]

{ #category : #private }
SoilIndexedCollection >> addKey: aKey objectId: anObjectId to: anIndex [
	"writes the entry to a derived index and remembers its key, see #writtenKeys. This is the only place
	the collection adds a key to a derived index. The entry of a deferred key, one with the id of an object that is
	new in the transaction, is held back by the transaction until the id is set, see SoilDeferredKey"
	(aKey isKindOf: SoilDeferredKey)
		ifTrue: [ transaction deferKey: aKey objectId: anObjectId ]
		ifFalse: [ anIndex addKey: aKey objectId: anObjectId ].
	self rememberAddedKey: (anIndex indexKey: aKey) objectId: anObjectId in: anIndex
]

{ #category : #private }
SoilIndexedCollection >> assertCanAdd: anIndex [
	"anIndex can be added to the collection: it has its index, and no index on the selector of the primary
	key or on the property of anIndex yet"
	index ifNil: [ ^ SoilUnsupportedError signal: 'set the index before adding derived indexes' ].
	anIndex selector == indexSelector ifTrue: [ ^ SoilUnsupportedError signal: 'the primary key is #' , indexSelector asString , ', an index on it is not needed' ].
	(self indexFor: anIndex selector) ifNotNil: [
		^ SoilUnsupportedError signal: 'the collection has an index on #' , anIndex selector asString , ' already' ]
]

{ #category : #private }
SoilIndexedCollection >> assertFreeKey: aKey of: anObject in: anIndex [
	"only for a unique index: the value of anObject must not be held by another element. The entries that
	are held back for a deferred key count"
	(aKey isKindOf: SoilDeferredKey) ifFalse: [ ^ anIndex assertFreeKey: aKey of: anObject ].
	(transaction deferredObjectIdFor: aKey) ifNil: [ ^ self ].
	SoilKeyAlreadyPresent new
		indexSelector: anIndex selector;
		value: (anObject perform: anIndex selector);
		key: aKey;
		signal
]

{ #category : #private }
SoilIndexedCollection >> assertPrimaryFree: aValue [
	"the primary key is held by one element only, the transaction's own writes included"
	| key |
	(index newIterator at: aValue ifAbsent: [ nil ]) ifNil: [ ^ self ].
	key := self primaryKeyBytesForValue: aValue.
	SoilKeyAlreadyPresent new
		indexSelector: indexSelector;
		value: aValue;
		key: key;
		signal
]

{ #category : #accessing }
SoilIndexedCollection >> at: aValue [
	"the element whose primary attribute is aValue"
	^ self at: aValue ifAbsent: [ KeyNotFound signalFor: aValue in: self ]
]

{ #category : #accessing }
SoilIndexedCollection >> at: aValue ifAbsent: aBlock [
	^ index at: aValue ifAbsent: aBlock
]

{ #category : #building }
SoilIndexedCollection >> buildNextPortionOf: anIndex [
	^ self buildNextPortionOf: anIndex size: self class defaultPortionSize
]

{ #category : #building }
SoilIndexedCollection >> buildNextPortionOf: anIndex size: anInteger [
	"goes through the next anInteger elements of the primary after the position the build of the derived index
	reached, and puts into the index the entries it does not hold yet, in the transaction of the caller, which
	should be a fresh one: it reads the primary at its read version, and holds nothing of the build in between.
	The position and, after the last portion, the state complete are written to the record of the index in the same
	commit as the entries, so a call that is repeated, by a job of a queue for instance, goes on where the last one
	stopped, also after a crash. An entry the index holds already is left as it is: it is a writer's, who keeps
	the index up to date from the start of the build. Answers true while the index is still building after this
	portion, false when the portion was the last one or when the index is complete.

	The commit fails with a SoilIndexHasConcurrentChange when a transaction committed since this one read has
	written one of the elements of the portion or has an entry of an index for it, see SoilIndexPortionCheck, or has
	changed the record of the collection. The caller repeats in a new transaction. An element whose value cannot be
	indexed is an error, it stops the build at that element until it is repaired"
	| derived query iterator count elementIds last |
	anInteger < 1 ifTrue: [ ^ SoilUnsupportedError signal: 'a portion has at least one element' ].
	derived := derivedIndexes
		detect: [ :each | each id = anIndex id ]
		ifNone: [ ^ SoilUnsupportedError signal: 'the index is not an index of this collection' ].
	derived isBuilding ifFalse: [ ^ false ].
	self registerRecordCheck.
	query := self indexQuery.
	derived buildPosition ifNotNil: [ :position | query after: position ].
	iterator := query iterator.
	elementIds := Set new.
	count := 0.
	[ count < anInteger and: [ iterator atEnd not ] ] whileTrue: [ | element bytes objectId |
		element := iterator next theNonSoilProxy.
		bytes := self primaryKeyBytesOf: element.
		objectId := self objectIdOf: element.
		objectId isInitialized ifTrue: [ elementIds add: objectId ].
		(derived keysFor: element primaryKey: bytes) do: [ :key |
			(self includesKey: key in: derived) ifFalse: [ self addKey: key objectId: objectId to: derived ] ].
		last := bytes.
		count := count + 1 ].
	iterator atEnd
		ifTrue: [ derived beComplete ]
		ifFalse: [ derived buildPosition: last ].
	transaction markDirty: derived.
	transaction addCommitValidation: (SoilIndexPortionCheck indexId: index id elementIds: elementIds).
	^ derived isBuilding
]

{ #category : #private }
SoilIndexedCollection >> bytesOf: aKey size: anInteger [
	"the key as bytes for the error of a key that is not there: a deferred key has none"
	^ (aKey isKindOf: SoilDeferredKey)
		ifTrue: [ ByteArray new: anInteger ]
		ifFalse: [ aKey asByteArrayOfSize: anInteger ]
]

{ #category : #accessing }
SoilIndexedCollection >> derivedIndexes [
	"the derived indexes"
	^ derivedIndexes
]

{ #category : #accessing }
SoilIndexedCollection >> index [
	^ index
]

{ #category : #accessing }
SoilIndexedCollection >> index: aDictionary selector: aSymbol [
	"the dictionary that holds every element under its primary key, and the selector the collection
	sends to an element to get that key. A dictionary on a SoilSkipList, with its key size set"
	index ifNotNil: [ ^ SoilUnsupportedError signal: 'the index is set already' ].
	index := aDictionary.
	indexSelector := aSymbol asSymbol.
	^ aDictionary
]

{ #category : #accessing }
SoilIndexedCollection >> indexFor: aSelector [
	"the derived index on the property, nil if there is none, one that is building included. The primary is
	not one of them"
	^ derivedIndexes
		detect: [ :each | each selector = aSelector asSymbol ]
		ifNone: [ nil ]
]

{ #category : #accessing }
SoilIndexedCollection >> indexQuery [
	"an index query over the primary, in the order of its keys"
	^ SoilIndexQuery on: index
]

{ #category : #accessing }
SoilIndexedCollection >> indexSelector [
	^ indexSelector
]

{ #category : #initialization }
SoilIndexedCollection >> initialize [
	super initialize.
	derivedIndexes := OrderedCollection new
]

{ #category : #private }
SoilIndexedCollection >> newWrittenKeysFor: aJournal [
	"the written keys for the entries aJournal holds, in their order: an add of a key for an index and an element
	puts it among the keys of the element, a removal takes it out"
	| keys ids |
	keys := SoilWrittenIndexKeys journal: aJournal.
	ids := ({ index } , derivedIndexes) collect: [ :each | each id ].
	aJournal entries do: [ :each |
		(each isKindOf: SoilAddKeyEntry) ifTrue: [
			(ids includes: each id) ifTrue: [ keys addKey: each key at: each id objectId: each value ] ].
		(each isKindOf: SoilRemoveKeyEntry) ifTrue: [
			(ids includes: each id) ifTrue: [ keys removeKey: each key at: each id objectId: each oldValue ] ] ].
	^ keys
]

{ #category : #private }
SoilIndexedCollection >> noteMissingKey: aKey in: anIndex [
	"anIndex, which is building, does not hold aKey and the transaction wanted to take it out. It lets be, and
	fails its commit if the build puts the key in meanwhile, see SoilIndexKeyMissingCheck"
	transaction ifNil: [ ^ self ].
	transaction addCommitValidation: (SoilIndexKeyMissingCheck indexId: anIndex id key: (anIndex indexKey: aKey))
]

{ #category : #private }
SoilIndexedCollection >> primaryIndexKeyOf: aValue [
	"the number the primary orders aValue by, the key of a dictionary. A value it cannot take is
	an error that names the collection's primary key"
	"a negative number would be packed as its absolute value and meet the positive one"
	(aValue isInteger and: [ aValue < 0 ]) ifTrue: [
		^ SoilUnsupportedError signal:
			'primary key #' , indexSelector asString , ': ' , aValue printString , ' is negative' ].
	^ [ index index indexKey: aValue ]
		on: Error
		do: [ :error |
			SoilUnsupportedError signal:
				'primary key #' , indexSelector asString , ': ' , aValue printString
				, ' cannot be used as a key, ' , error messageText ]
]

{ #category : #private }
SoilIndexedCollection >> primaryKeyBytesForValue: aValue [
	"the key of the primary as the bytes of its whole key size, what a derived index puts behind
	its attribute"
	^ (self primaryIndexKeyOf: aValue) asByteArrayOfSize: self primaryKeySize
]

{ #category : #private }
SoilIndexedCollection >> primaryKeyBytesOf: anObject [
	^ self primaryKeyBytesForValue: (anObject perform: indexSelector)
]

{ #category : #accessing }
SoilIndexedCollection >> primaryKeySize [
	"the width of the keys of the primary in bytes, which a derived index puts behind its attribute"
	^ index keySize
]

{ #category : #accessing }
SoilIndexedCollection >> query [
	"a new query for the elements of this collection, described in values, see SoilQuery"
	^ SoilQuery on: self
]

{ #category : #accessing }
SoilIndexedCollection >> readableIndexFor: aSelector [
	"the derived index on the property that holds every element, nil if there is none or it is building yet"
	^ derivedIndexes
		detect: [ :each | each selector = aSelector asSymbol and: [ each isBuilding not ] ]
		ifNone: [ nil ]
]

{ #category : #importing }
SoilIndexedCollection >> rebuildDerivedIndexes [
	"fills the derived indexes from the index of the collection, as #addIndex: does for a new one. For a
	collection that was imported: its derived indexes are there, empty, because a graph export carries the
	index of the collection and only the definition of the others. Every key of an index is built before
	anything is written to it"
	derivedIndexes do: [ :each |
		(self entriesOf: each elementIds: Set new) do: [ :entry |
			self addKey: entry key objectId: entry value to: each ].
		each isBuilding ifTrue: [ each beComplete ] ]
]

{ #category : #private }
SoilIndexedCollection >> registerRecordCheck [
	"a transaction that adds, removes or updates an element has to find the collection as it read it when it
	commits, the collection is not written for that. Registered once: the transaction ignores an equal check"
	transaction ifNotNil: [ transaction addCommitValidation: (SoilCollectionRecordCheck on: self) ]
]

{ #category : #private }
SoilIndexedCollection >> rememberAddedKey: aKey objectId: anObjectId in: anIndex [
	"the entry that was just added to anIndex, aKey as the journal holds it"
	transaction ifNil: [ ^ self ].
	self writtenKeys addKey: aKey at: anIndex id objectId: anObjectId
]

{ #category : #private }
SoilIndexedCollection >> rememberKeys: someKeys objectId: anObjectId in: anIndex [
	"anIndex holds the element under someKeys, as the journal holds them, now that it was written"
	transaction ifNil: [ ^ self ].
	self writtenKeys at: anIndex id objectId: anObjectId put: someKeys
]

{ #category : #private }
SoilIndexedCollection >> rememberRemovedKey: aKey objectId: anObjectId in: anIndex [
	"the entry that was just taken out of anIndex, aKey as the journal holds it"
	transaction ifNil: [ ^ self ].
	self writtenKeys removeKey: aKey at: anIndex id objectId: anObjectId
]

{ #category : #removing }
SoilIndexedCollection >> remove: anObject [
	"takes anObject out of the primary and of every derived index, every entry of a multi key index. The keys
	are computed from the object as it is now, so a key attribute that was changed without #update: finds no
	entry and the removal is refused with a SoilKeyNotPresent, except in an index that is building, which may not hold it yet, see
	#addIndexInBackground:. Every index is checked before any entry is removed, so a refused removal leaves the element in all of them. The object itself stays
	in the database, only its entries go; what happens to its record is up to the garbage collection"
	| value primaryKey keys objectId |
	index ifNil: [ ^ SoilUnsupportedError signal: 'the collection has no index' ].
	self registerRecordCheck.
	value := anObject perform: indexSelector.
	primaryKey := self primaryKeyBytesForValue: value.
	keys := derivedIndexes collect: [ :each | each keysFor: anObject primaryKey: primaryKey ].
	objectId := self objectIdOf: anObject.
	(self holdsPrimaryKey: (self primaryIndexKeyOf: value) objectId: objectId) ifFalse: [
		SoilKeyNotPresent new
			indexSelector: indexSelector;
			key: primaryKey;
			elementId: value;
			signal ].
	derivedIndexes with: keys do: [ :each :eachKeys |
		eachKeys do: [ :key |
			"an index that is building does not hold the entry yet, see #removeKey:objectId:from:"
			((self holdsKey: key objectId: objectId in: each) or: [ each isBuilding ]) ifFalse: [
				SoilKeyNotPresent new
					indexSelector: each selector;
					key: key;
					elementId: value;
					signal ] ] ].
	index removeKey: value.
	self rememberRemovedKey: (self primaryIndexKeyOf: value) objectId: objectId in: index.
	derivedIndexes with: keys do: [ :each :eachKeys |
		eachKeys do: [ :key | self removeKey: key objectId: objectId from: each ] ].
	^ anObject
]

{ #category : #private }
SoilIndexedCollection >> buildEntriesOf: anIndex into: someEntries elementIds: someIds [
	"the key -> object id of every element for anIndex, of every value of the element for a multi key
	index. Reads all elements through the primary and writes nothing. An element that anIndex cannot take is an error. The object id is that of the
	record of the transaction, the one a new element is given its index in at the commit"
	| iterator seen |
	seen := Set new.
	iterator := self indexQuery iterator.
	[ iterator atEnd ] whileFalse: [ | element keys objectId |
		element := iterator next theNonSoilProxy.
		keys := anIndex keysFor: element primaryKey: (self primaryKeyBytesOf: element).
		objectId := self objectIdOf: element.
		objectId isInitialized ifTrue: [ someIds add: objectId ].
		keys do: [ :key |
			(anIndex isUnique and: [ (seen includes: (anIndex indexKey: key)) ]) ifTrue: [
				SoilKeyAlreadyPresent new
					indexSelector: anIndex selector;
					value: (element perform: anIndex selector);
					key: key;
					signal ].
			seen add: (anIndex indexKey: key).
			someEntries add: key -> objectId ] ]
]

{ #category : #private }
SoilIndexedCollection >> committedKeysIn: anIndex of: aCopy [
	"the keys anIndex held for the committed state of an element, aCopy of the object as it was
	read, as index keys. The primary key they carry is the committed one. For the primary, which is not a
	derived index, the key is the number it orders the committed value by"
	anIndex == index ifTrue: [ ^ { self primaryIndexKeyOf: (aCopy perform: indexSelector) } ].
	^ (anIndex
		keysFor: aCopy
		primaryKey: (self primaryKeyBytesOf: aCopy))
		collect: [ :each | anIndex indexKey: each ]
]

{ #category : #private }
SoilIndexedCollection >> committedCopyOf: anObjectId [
	"a separate copy of the object as the transaction's read version holds it, made with a
	materializer of its own. Not the object of the transaction: materializing the record
	of the transaction would overwrite it"
	^ (transaction recordWithId: anObjectId)
		transaction: transaction;
		materializeObjectUsing: transaction newMaterializer
]

{ #category : #private }
SoilIndexedCollection >> entriesOf: anIndex elementIds: someIds [
	| entries |
	entries := OrderedCollection new.
	self buildEntriesOf: anIndex into: entries elementIds: someIds.
	^ entries
]

{ #category : #private }
SoilIndexedCollection >> holdsKey: aKey objectId: anObjectId in: anIndex [
	"whether anIndex holds the element with anObjectId under aKey. The entry of a deferred key is held back
	by the transaction, it is the one it holds for that object"
	(aKey isKindOf: SoilDeferredKey) ifFalse: [ ^ anIndex holdsKey: aKey objectId: anObjectId ].
	anObjectId ifNil: [ ^ false ].
	^ (transaction deferredObjectIdFor: aKey) = anObjectId
]

{ #category : #private }
SoilIndexedCollection >> holdsPrimaryKey: aKey objectId: anObjectId [
	"whether the primary holds the element with anObjectId under aKey"
	anObjectId ifNil: [ ^ false ].
	^ ((index newIterator at: aKey ifAbsent: [ ^ false ]) asSoilObjectId) = anObjectId
]

{ #category : #private }
SoilIndexedCollection >> includesKey: aKey in: anIndex [
	"whether anIndex holds an entry under aKey, one that is held back for a deferred key included"
	(aKey isKindOf: SoilDeferredKey) ifFalse: [ ^ anIndex includesKey: aKey ].
	^ (transaction deferredObjectIdFor: aKey) notNil
]

{ #category : #private }
SoilIndexedCollection >> objectIdOf: anObject [
	"the object id of anObject in the transaction, nil when it is not in the database"
	^ anObject isSoilProxy
		ifTrue: [ anObject objectId ]
		ifFalse: [ transaction objectIndex at: anObject ifPresent: [ :record | record objectId ] ifAbsent: [ nil ] ]
]

{ #category : #private }
SoilIndexedCollection >> oldKeysOf: anObject objectId: anObjectId [
	"the keys every index holds the element under, as index keys, a collection for each index, the primary
	first: the keys the written keys hold, else the keys from the committed version of the object. The
	collection is empty where there is none, an element that is not in the database and has no entry. Where
	the transaction wrote only some of the keys of an element, the written keys ask for the committed version
	of the object, once for all indexes"
	| copy keys |
	keys := self writtenKeys.
	^ ({ index } , derivedIndexes) collect: [ :each |
		anObjectId
			ifNil: [ #() ]
			ifNotNil: [
				keys keysAt: each id objectId: anObjectId resolving: [
					anObjectId isInitialized
						ifTrue: [
							copy ifNil: [ copy := self committedCopyOf: anObjectId ].
							self committedKeysIn: each of: copy ]
						ifFalse: [ #() ] ] ] ]
]

{ #category : #private }
SoilIndexedCollection >> removeKey: aKey objectId: anObjectId from: anIndex [
	"takes the entry out of a derived index and remembers it, see #writtenKeys. This is the only place the
	collection removes a key from a derived index. An index that is building may not hold the entry yet, as the
	build has not been there: nothing is taken out then, and the commit fails if the build puts the entry in
	meanwhile, see #noteMissingKey:in:. The entry of a deferred key is taken back from the transaction, which
	holds it back until the id of the new object is set: it was never in the index. One that is not held back
	is an error, it could not be taken out of the index"
	(aKey isKindOf: SoilDeferredKey) ifTrue: [
		(transaction cancelDeferredKey: aKey) ifFalse: [
			^ SoilUnsupportedError signal: 'derived index on #' , anIndex selector asString , ': ' , aKey printString
				, ' is not held back, so it is not an entry of the transaction' ].
		^ self rememberRemovedKey: aKey objectId: anObjectId in: anIndex ].
	(anIndex isBuilding and: [ (anIndex holdsKey: aKey objectId: anObjectId) not ]) ifTrue: [
		^ self noteMissingKey: aKey in: anIndex ].
	anIndex removeKey: aKey.
	self rememberRemovedKey: (anIndex indexKey: aKey) objectId: anObjectId in: anIndex
]

{ #category : #removing }
SoilIndexedCollection >> removeIndex: anIndex [
	"takes a derived index out of the collection. It is only unhooked: the file of the index stays as an
	orphan for the garbage collection, there is no second way to delete. The primary cannot be removed"
	| found |
	anIndex id = index id ifTrue: [ ^ SoilUnsupportedError signal: 'the index of the collection cannot be removed' ].
	found := derivedIndexes
		detect: [ :each | each id = anIndex id ]
		ifNone: [ ^ SoilUnsupportedError signal: 'the index is not an index of this collection' ].
	"by id, the indexes of a collection that was read are proxies"
	derivedIndexes removeAllSuchThat: [ :each | each id = anIndex id ].
	^ found
]

{ #category : #serializing }
SoilIndexedCollection >> soilClusterRootIn: aTransaction [
	transaction ifNotNil: [ ^ self ].
	transaction := aTransaction.
	transaction markDirty: self.
	index ifNotNil: [ transaction makeRoot: index ].
	derivedIndexes do: [ :each | transaction makeRoot: each ]
]

{ #category : #serializing }
SoilIndexedCollection >> soilLoadedIn: aTransaction [
	transaction := aTransaction
]

{ #category : #updating }
SoilIndexedCollection >> update: anObject [
	"puts every index of the element under the keys of its attributes as they are now, after one
	of them was changed. The keys an index holds it under are the old ones, see #oldKeysOf:objectId:.
	An index whose keys did not change is not written. An index whose key did is changed with a
	removal of the old and an addition of the new key; a multi key index is changed with the removal of
	the keys it does not have any more and the addition of those it did not have, the keys of the values
	that stay are not touched. When the primary key changes, the element moves in every derived index as
	well, as the primary key is part of their keys. Everything is checked before anything is written: every
	old entry has to be there and to point at the element, else a SoilKeyNotPresent, every new key of the
	primary and of a unique derived index has to be free, else a SoilKeyAlreadyPresent. The index core
	overwrites a key it moves to, so that is checked here"
	| objectId value newPrimaryKey primaryBytes newKeys oldKeys oldPrimaryKey changes movedId |
	index ifNil: [ ^ SoilUnsupportedError signal: 'the collection has no index' ].
	self registerRecordCheck.
	objectId := self objectIdOf: anObject.
	value := anObject perform: indexSelector.
	newPrimaryKey := self primaryIndexKeyOf: value.
	primaryBytes := self primaryKeyBytesForValue: value.
	newKeys := derivedIndexes collect: [ :each | each keysFor: anObject primaryKey: primaryBytes ].
	oldKeys := self oldKeysOf: anObject objectId: objectId.
	oldPrimaryKey := oldKeys first isEmpty ifFalse: [ oldKeys first anyOne ].
	oldKeys := oldKeys allButFirst.
	(oldPrimaryKey notNil and: [ self holdsPrimaryKey: oldPrimaryKey objectId: objectId ]) ifFalse: [
		SoilKeyNotPresent new
			indexSelector: indexSelector;
			key: (oldPrimaryKey ifNil: [ primaryBytes ] ifNotNil: [ oldPrimaryKey asByteArrayOfSize: self primaryKeySize ]);
			elementId: value;
			signal ].
	derivedIndexes with: oldKeys do: [ :each :old |
		"an index that is not multi key holds the element under one key, which has to be there. One that is
		building is not complete, what it does not hold is left alone, see #removeKey:objectId:from:"
		each isBuilding ifFalse: [
			(old isEmpty and: [ each isMultiKey not ]) ifTrue: [
				SoilKeyNotPresent new
					indexSelector: each selector;
					key: primaryBytes;
					elementId: value;
					signal ].
			old do: [ :oldKey |
				(self holdsKey: oldKey objectId: objectId in: each) ifFalse: [
					SoilKeyNotPresent new
						indexSelector: each selector;
						key: (self bytesOf: oldKey size: each layout keySize);
						elementId: value;
						signal ] ] ] ].
	"for each derived index the keys to take out, the keys to put in and the keys it holds the element under afterwards"
	changes := (1 to: derivedIndexes size) collect: [ :i | | each now old |
		each := derivedIndexes at: i.
		now := Dictionary new.
		(newKeys at: i) do: [ :key | now at: (each indexKey: key) put: key ].
		old := (oldKeys at: i) asSet.
		{ each. (old reject: [ :key | now includesKey: key ]) asArray.
			(now keys reject: [ :key | old includes: key ]) asArray collect: [ :key | now at: key ].
			now keys } ].
	newPrimaryKey = oldPrimaryKey ifFalse: [ self assertPrimaryFree: value ].
	changes do: [ :each |
		each first isUnique ifTrue: [
			each third do: [ :key | self assertFreeKey: key of: anObject in: each first ] ] ].
	newPrimaryKey = oldPrimaryKey ifFalse: [
		index removeKey: oldPrimaryKey.
		self rememberRemovedKey: oldPrimaryKey objectId: objectId in: index.
		movedId := index at: value put: anObject.
		self rememberAddedKey: newPrimaryKey objectId: movedId in: index.
		self rememberKeys: { newPrimaryKey } objectId: movedId in: index ].
	changes do: [ :each |
		(each second isEmpty and: [ each third isEmpty ]) ifFalse: [
			each second do: [ :key | self removeKey: key objectId: objectId from: each first ].
			each third do: [ :key | self addKey: key objectId: objectId to: each first ].
			self rememberKeys: each fourth objectId: objectId in: each first ] ].
	^ anObject
]

{ #category : #accessing }
SoilIndexedCollection >> values [
	^ self index values
]

{ #category : #private }
SoilIndexedCollection >> writtenKeys [
	"what the collection remembers of the keys it added in this transaction, see
	SoilWrittenIndexKeys. It belongs to the journal of the transaction: another journal, which a
	commit that continues the transaction starts, has not got what the written keys hold, so they
	are made again. The entries a journal holds when they are made are taken from it, in their order"
	| journal |
	journal := transaction journal.
	(writtenKeys notNil and: [ writtenKeys journal == journal ]) ifTrue: [ ^ writtenKeys ].
	^ writtenKeys := self newWrittenKeysFor: journal
]
