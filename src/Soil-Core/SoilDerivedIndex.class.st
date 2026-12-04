"
A SoilDerivedIndex indexes the objects of a SoilIndexedCollection under one key. The
key is derived from the indexed object by sending it #selector.

Like a SoilIndexedDictionary it keeps a SoilSkipList whose keys are the derived keys
and whose values are the object ids of the indexed objects. The key size is set per
derived index with #keySize:, the value size is always 8 (a SoilObjectId).

The index is connected on first use, see #index, like the index of a SoilIndexedDictionary.
Before the creating transaction commits it lives in memory only; the journal entry
written in #soilBasicSerialize: creates the file when the transaction commits.

A multi key index is declared with #beMultiKey or #multiKeySelector:keySize:. Its selector answers a
collection of values, not one, and an element has one entry for each of them, keyed by the value and
the primary key of the element. The collection may be empty, the element has no entry then. Equal
values are one entry. A string or a byte array is no collection of values, it is refused, as is nil.
Only a non-unique index can be multi key.

A derived index that is added with SoilIndexedCollection>>#addIndexInBackground: is built in portions while the
collection is written to, see there. Until the last portion it is building, #isBuilding: the writers of the collection
keep it up to date, but it is not read, and a query on its property is a full scan. #buildPosition, the primary key
of the last element of the portions so far, and the state are part of the record of this index, not of the record of the
collection: a portion writes them in the commit of its entries. An index that was written before there was a state
is complete.
"
Class {
	#name : #SoilDerivedIndex,
	#superclass : #Object,
	#instVars : [
		'selector',
		'id',
		'index',
		'layout',
		'segment',
		'transaction',
		'multiKey',
		'buildState',
		'buildPosition',
		'lateKeys'
	],
	#category : #'Soil-Core-Index-Common'
}

{ #category : #'instance creation' }
SoilDerivedIndex class >> multiKeySelector: aSymbol keySize: anInteger [
	"an index whose selector answers a collection of values, an entry for each, see #beMultiKey"
	^ (self selector: aSymbol)
		beMultiKey;
		keySize: anInteger;
		yourself
]

{ #category : #'instance creation' }
SoilDerivedIndex class >> selector: aSymbol [
	^ self new
		selector: aSymbol;
		createIndex;
		yourself
]

{ #category : #'instance creation' }
SoilDerivedIndex class >> selector: aSymbol keySize: anInteger [
	^ (self selector: aSymbol)
		keySize: anInteger;
		yourself
]

{ #category : #'instance creation' }
SoilDerivedIndex class >> uniqueSelector: aSymbol keySize: anInteger [
	"an index in which every object has its own value, the attribute takes the whole key size"
	^ (self selector: aSymbol)
		beUnique;
		keySize: anInteger;
		yourself
]

{ #category : #accessing }
SoilDerivedIndex class >> soilTransientInstVars [
	^ #( index segment transaction lateKeys )
]

{ #category : #visiting }
SoilDerivedIndex >> acceptSoil: aSoilVisitor [
	aSoilVisitor visitDerivedIndex: self
]

{ #category : #adding }
SoilDerivedIndex >> addKey: aKey objectId: objectId [
	"aKey is the key built with #keyFor:primaryKey:, it does not depend on the object id of the element, so the
	entry of a new object is found in this transaction already. When it depends on the object id of another
	new object the journal entry holds a late key, see #journalKeyFor:"
	| oldValue |
	oldValue := self newIterator at: aKey add: objectId.

	transaction addJournalEntry: (SoilAddKeyEntry new
			 segment: [ self segment ];
			 id: id;
			 key: (self journalKeyFor: aKey);
			 value: objectId;
			 oldValue: oldValue).
	^ objectId
]

{ #category : #testing }
SoilDerivedIndex >> assertFreeKey: aKey of: anObject [
	"only for a unique index: the value of anObject must not be held by another element"
	(self includesKey: aKey) ifTrue: [
		SoilKeyAlreadyPresent new
			indexSelector: selector;
			value: (anObject perform: selector);
			key: aKey;
			signal ]
]

{ #category : #accessing }
SoilDerivedIndex >> at: aValue ifAbsent: aBlock [
	"the object whose attribute is aValue, for a unique index. The value is encoded like the one
	of an added object"
	| key |
	key := [ layout keyFor: (self provisionalValueFor: aValue) primaryKey: nil ]
		on: SoilUnsupportedError
		do: [ :error |
			SoilUnsupportedError signal: 'derived index on #' , selector asString , ': ' , error messageText ].
	^ self newIterator at: key ifAbsent: [ ^ aBlock value ]
]

{ #category : #initialization }
SoilDerivedIndex >> beBuilding [
	"the index is built in portions and not read until the last one, see SoilIndexedCollection>>#addIndexInBackground:.
	Only for an index that is not unique, the build cannot see a value that is held twice before it has
	reached it"
	self isUnique ifTrue: [
		^ SoilUnsupportedError signal: 'derived index on #' , selector asString , ': a unique index is not built in the background' ].
	buildState := #building.
	buildPosition := nil
]

{ #category : #initialization }
SoilDerivedIndex >> beComplete [
	"the index holds an entry for every element, the build is done"
	buildState := #complete.
	buildPosition := nil
]

{ #category : #initialization }
SoilDerivedIndex >> beMultiKey [
	"the selector answers a collection of values and the element has an entry for each of them. Only
	for an index that is not unique, a unique index with several keys per element is not supported"
	self isUnique ifTrue: [
		^ SoilUnsupportedError signal: 'derived index on #' , selector asString , ': a unique index cannot hold several keys per element' ].
	multiKey := true
]

{ #category : #initialization }
SoilDerivedIndex >> beUnique [
	"every object has its own value: the key is the attribute alone, without the primary key"
	self isMultiKey ifTrue: [
		^ SoilUnsupportedError signal: 'derived index on #' , selector asString , ': a unique index cannot hold several keys per element' ].
	layout := SoilDerivedKeyLayout
		keySize: layout keySize
		unique: true
		primaryKeySize: layout primaryKeySize
]

{ #category : #accessing }
SoilDerivedIndex >> buildPosition [
	"the primary key of the last element the portions of the build have gone through, as the bytes of its
	whole key size; nil when the build has not begun or is not running"
	^ buildPosition
]

{ #category : #accessing }
SoilDerivedIndex >> buildPosition: aByteArray [
	buildPosition := aByteArray
]

{ #category : #initialization }
SoilDerivedIndex >> createIndex [
	"only a SoilSkipList is supported as backend"
	index := SoilSkipList new
		initializeHeaderPage;
		id: id;
		keySize: 16;
		valueSize: 8;
		maxLevel: 16;
		uniqueKeys: true;
		yourself.
	"the width of the primary key is set when the index is added to a collection"
	layout := SoilDerivedKeyLayout keySize: 16 unique: false primaryKeySize: 8
]

{ #category : #accessing }
SoilDerivedIndex >> id [
	^ id
]

{ #category : #accessing }
SoilDerivedIndex >> id: aString [
	"the id of the index this derived index uses. Only for one whose index is not
	connected yet - the importer gives an imported index the id of the index it
	created for it. Once connected, the index keeps the id it was connected under."
	index ifNotNil: [
		SoilUnsupportedError signal: 'the index of this derived index is connected already' ].
	id := aString
]

{ #category : #accessing }
SoilDerivedIndex >> index [
	"connected on first use, not when materialized, see SoilIndexedDictionary>>index.
	A copy-on-write version, so that all changes are per transaction"
	^ index ifNil: [
		index := ((transaction segmentAt: segment) indexAt: id) asCopyOnWrite.
		index id: id.
		index ]
]

{ #category : #initialization }
SoilDerivedIndex >> initialize [
	super initialize.
	id := SoilIndexedDictionary newIndexId
]

{ #category : #testing }
SoilDerivedIndex >> holdsKey: aKey objectId: anObjectId [
	"whether the entry under aKey points to the object with anObjectId, the one
	a removal would take out"
	| value |
	anObjectId ifNil: [ ^ false ].
	value := self newIterator at: aKey ifAbsent: [ ^ false ].
	^ value asSoilObjectId = anObjectId
]

{ #category : #testing }
SoilDerivedIndex >> includesKey: aKey [
	^ (self newIterator at: aKey ifAbsent: [ nil ]) notNil
]

{ #category : #accessing }
SoilDerivedIndex >> indexKey: aKey [
	"the number the index orders aKey by"
	^ self index indexKey: aKey
]

{ #category : #testing }
SoilDerivedIndex >> importedIndexHasUniqueKeys [
	"the entries of an index of a collection are all different keys, the header of the index of an
	import says so, see SoilGraphImporter>>#importIndexesOf:"
	^ true
]

{ #category : #testing }
SoilDerivedIndex >> isPresentOnDisk [
	^ self index isPresentOnDisk
]

{ #category : #private }
SoilDerivedIndex >> finalKeyFor: anAttribute primaryKey: aByteArray [
	"the key for an attribute whose ids all have their index, see SoilLateKey>>#resolve. An id that has none is an
	error: the object it belongs to is not written by the commit"
	^ [ layout keyFor: anAttribute primaryKey: aByteArray ]
		on: SoilUnsupportedError
		do: [ :error |
			SoilUnsupportedError signal: 'derived index on #' , selector asString , ': ' , error messageText ]
]

{ #category : #searching }
SoilDerivedIndex >> find: aValue [
	"all objects whose attribute is aValue, in the order of their primary keys"
	^ (self queryFor: aValue) iterator upToEnd
]

{ #category : #private }
SoilDerivedIndex >> forgetLateKeys [
	"the transaction committed and goes on. What the page of this index holds under provisional keys is in the persistent
	index under the final ones now, so the copy is made anew from it, see SoilTransaction>>#forgetLateKeys"
	lateKeys := nil.
	index := nil
]

{ #category : #testing }
SoilDerivedIndex >> isBuilding [
	"whether the index is built in portions and not complete yet. It is maintained by the writers but nobody
	reads it. Nil for an index that was written before there were states, which is complete"
	^ buildState == #building
]

{ #category : #testing }
SoilDerivedIndex >> isMultiKey [
	"whether the selector answers a collection of values. Nil for an index that was written before
	there were such, which is not"
	^ multiKey == true
]

{ #category : #testing }
SoilDerivedIndex >> isUnique [
	^ layout isUnique
]

{ #category : #journal }
SoilDerivedIndex >> journalKeyFor: aKey [
	"the key a journal entry holds for aKey, a ByteArray of the whole key size or its number: the number, or for a key
	with a provisional id the SoilLateKey that makes the final key when the transaction commits. Both entries for such
	a key, the add and the removal, hold the same, so that they cancel each other when both are in a transaction"
	| number |
	number := self index indexKey: aKey.
	^ lateKeys
		ifNil: [ number ]
		ifNotNil: [ :late | late at: number ifAbsent: [ number ] ]
]

{ #category : #accessing }
SoilDerivedIndex >> keyFor: anObject primaryKey: aByteArray [
	"the key of anObject, a ByteArray of the whole key size. The attribute may not be
	indexable, the error says index and value. For an index that is not multi key"
	^ self keyForValue: (anObject perform: selector) primaryKey: aByteArray
]

{ #category : #accessing }
SoilDerivedIndex >> keyForValue: aValue primaryKey: aByteArray [
	"the key of the entry of the element with primary key aByteArray for the value aValue, a
	ByteArray of the whole key size. A value that contains the id of an object that is new in the transaction, an
	id that has no index yet, gets the key with the provisional id of the transaction in its place, see
	SoilTransaction>>#provisionalObjectIdFor:. The key is the same each time it is asked for, so the page of the
	transaction holds one entry for each new object. The final key is made when the transaction commits, see
	#journalKeyFor:"
	| provisional key |
	provisional := self provisionalValueFor: aValue.
	key := [ layout keyFor: provisional primaryKey: aByteArray ]
		on: SoilUnsupportedError
		do: [ :error |
			SoilUnsupportedError signal: 'derived index on #' , selector asString , ': ' , error messageText ].
	provisional == aValue ifFalse: [
		self rememberLateKey: key attribute: aValue primaryKey: aByteArray ].
	^ key
]

{ #category : #accessing }
SoilDerivedIndex >> keySize [
	"the width of a key in bytes"
	^ layout keySize
]

{ #category : #accessing }
SoilDerivedIndex >> keySize: anInteger [
	"before the first entry is added: the key size is part of the layout and of the header
	of the index"
	self index keySize: anInteger.
	layout := SoilDerivedKeyLayout
		keySize: anInteger
		unique: layout isUnique
		primaryKeySize: layout primaryKeySize
]

{ #category : #accessing }
SoilDerivedIndex >> keysFor: anObject primaryKey: aByteArray [
	"the keys of all entries of anObject, each a ByteArray of the whole key size, in the order of the
	values. One key for an index that is not multi key. For a multi key index one for each value, equal
	values are one, and none for an empty collection. All keys are built before one is answered, so a
	value that cannot be indexed is an error for the element"
	| values keys seen |
	self isMultiKey ifFalse: [ ^ { self keyFor: anObject primaryKey: aByteArray } ].
	values := anObject perform: selector.
	(values isCollection and: [ values isString not and: [ (values isKindOf: ByteArray) not ] ]) ifFalse: [
		^ SoilUnsupportedError signal: 'derived index on #' , selector asString , ': a multi key index needs a collection of values, not '
			, values printString ].
	keys := OrderedCollection new.
	seen := Set new.
	values do: [ :each | | key |
		key := self keyForValue: each primaryKey: aByteArray.
		(seen includes: key) ifFalse: [
			seen add: key.
			keys add: key ] ].
	^ keys
]

{ #category : #accessing }
SoilDerivedIndex >> layout [
	^ layout
]

{ #category : #'instance creation' }
SoilDerivedIndex >> newIterator [
	^ self index newIterator
		returnProxyForTransaction: transaction;
		journal: transaction soil journal;
		readVersion: transaction readVersion
]

{ #category : #printing }
SoilDerivedIndex >> printOn: aStream [
	super printOn: aStream.
	aStream << ' on #' << selector asString
]

{ #category : #accessing }
SoilDerivedIndex >> primaryKeySize: anInteger [
	"the width of the primary key of the collection this index belongs to, which the layout
	puts behind the attribute"
	layout := SoilDerivedKeyLayout
		keySize: layout keySize
		unique: layout isUnique
		primaryKeySize: anInteger
]

{ #category : #private }
SoilDerivedIndex >> provisionalIdFor: anObjectId [
	transaction ifNil: [
		^ SoilUnsupportedError signal: 'derived index on #' , selector asString , ': ' , anObjectId printString
			, ' has no index yet and the index is not in a transaction' ].
	^ transaction provisionalObjectIdFor: anObjectId
]

{ #category : #private }
SoilDerivedIndex >> provisionalValueFor: aValue [
	"aValue, or when it is an object id that has no index yet, or a SoilCompositeKey with such a part, the same with
	the provisional id of the transaction in its place, see SoilTransaction>>#provisionalObjectIdFor:"
	(aValue isKindOf: SoilObjectId) ifTrue: [
		^ aValue isInitialized ifTrue: [ aValue ] ifFalse: [ self provisionalIdFor: aValue ] ].
	(aValue isKindOf: SoilCompositeKey) ifTrue: [
		^ aValue hasUninitializedIds
			ifTrue: [
				aValue collectParts: [ :each |
					((each isKindOf: SoilObjectId) and: [ each isInitialized not ])
						ifTrue: [ self provisionalIdFor: each ]
						ifFalse: [ each ] ] ]
			ifFalse: [ aValue ] ].
	^ aValue
]

{ #category : #searching }
SoilDerivedIndex >> query [
	"a query for the whole index, in key order"
	^ SoilIndexQuery on: self
]

{ #category : #searching }
SoilDerivedIndex >> queryFor: aValue [
	"a query for the entries whose attribute is aValue"
	^ self query range: (self rangeSignalling: [ layout rangeFor: (self provisionalValueFor: aValue) ]); yourself
]

{ #category : #searching }
SoilDerivedIndex >> queryFrom: aLowValue to: aHighValue [
	"a query for the entries whose attribute lies from aLowValue to aHighValue, both included, nil for
	an open end"
	^ self query
		range: (self rangeSignalling: [
			layout
				rangeFrom: (self provisionalValueFor: aLowValue)
				to: (self provisionalValueFor: aHighValue) ]);
		yourself
]

{ #category : #searching }
SoilDerivedIndex >> queryFrom: aLowValue to: aHighValue includeFirst: firstBoolean includeLast: lastBoolean [
	"a query for the entries whose attribute lies between aLowValue and aHighValue, each end
	included or not, nil for an open end"
	^ self query
		range: (self rangeSignalling: [
			layout
				rangeFrom: (self provisionalValueFor: aLowValue)
				to: (self provisionalValueFor: aHighValue)
				includeFirst: firstBoolean
				includeLast: lastBoolean ]);
		yourself
]

{ #category : #searching }
SoilDerivedIndex >> queryStartingWith: someBytes [
	"a query for the entries whose attribute starts with someBytes, a string or a byte array"
	^ self query range: (self rangeSignalling: [ layout rangeStartingWith: someBytes ]); yourself
]

{ #category : #private }
SoilDerivedIndex >> rememberLateKey: aKey attribute: anAttribute primaryKey: aByteArray [
	"aKey was made with provisional ids for the attribute anAttribute, see #keyForValue:primaryKey:. It is
	remembered under its number so that the journal entries for it, which are made with the key and not with the
	attribute, can make the final key"
	| number |
	number := self index indexKey: aKey.
	(lateKeys ifNil: [ lateKeys := Dictionary new ])
		at: number
		ifAbsentPut: [
			SoilLateKey
				index: self
				provisional: number
				attribute: anAttribute
				primaryKey: aByteArray ].
	transaction registerLateKeyIndex: self
]

{ #category : #removing }
SoilDerivedIndex >> removeKey: aKey [
	"takes the entry under aKey out of the index, as SoilIndexedDictionary>>removeKey:ifAbsent: does,
	with the journal entry for the commit"
	| oldValue |
	oldValue := self newIterator removeKey: aKey.
	transaction addJournalEntry: (SoilRemoveKeyEntry new
			segment: [ self segment ];
			id: id;
			key: (self journalKeyFor: aKey);
			oldValue: oldValue asSoilObjectId).
	^ oldValue
]

{ #category : #private }
SoilDerivedIndex >> rangeSignalling: aBlock [
	"the range aBlock builds from the layout, an error it signals names this index"
	^ aBlock
		on: SoilUnsupportedError
		do: [ :error |
			SoilUnsupportedError signal: 'derived index on #' , selector asString , ': ' , error messageText ]
]

{ #category : #journal }
SoilDerivedIndex >> segment [
	^ segment
]

{ #category : #journal }
SoilDerivedIndex >> segment: anObject [
	segment := anObject
]

{ #category : #accessing }
SoilDerivedIndex >> selector [
	^ selector
]

{ #category : #accessing }
SoilDerivedIndex >> selector: aStringOrSymbol [
	selector := aStringOrSymbol asSymbol
]

{ #category : #serializing }
SoilDerivedIndex >> soilBasicSerialize: aSerializer [
	super soilBasicSerialize: aSerializer.
	aSerializer registerIndex: self.
	self isPresentOnDisk ifFalse: [
		transaction
			addJournalEntry: (self index newIndexEntry
				id: id;
				segment: (transaction objectIdOf: self) segment)
			head: true ]
]

{ #category : #serializing }
SoilDerivedIndex >> soilClusterRootIn: aTransaction [
	transaction ifNotNil: [ ^ self ].
	transaction := aTransaction
]

{ #category : #serializing }
SoilDerivedIndex >> soilLoadedIn: aTransaction [
	transaction := aTransaction
]

{ #category : #serializing }
SoilDerivedIndex >> soilMaterialized: aMaterializer [
	"remember where the index is - the segment of the cluster root this was read
	from. It is connected when it is first used, see #index"
	transaction := aMaterializer transaction.
	segment := aMaterializer segment
]

{ #category : #accessing }
SoilDerivedIndex >> valueIn: anObject forKey: aKey [
	"the value of anObject that the entry under aKey stands for, nil if there is none. For a multi key
	index, whose selector answers several, a hit of a query comes by one of them"
	| bytes primaryKey |
	bytes := aKey asByteArrayOfSize: layout keySize.
	primaryKey := bytes last: layout primaryKeySize.
	^ (anObject perform: selector) asArray
		detect: [ :each | (self keyForValue: each primaryKey: primaryKey) = bytes ]
		ifNone: [ nil ]
]

{ #category : #accessing }
SoilDerivedIndex >> values [
	^ self newIterator values
]
