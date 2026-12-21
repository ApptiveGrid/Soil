"
Abstract superclass for all index related pages that store items. Just a place for all shared code.
"
Class {
	#name : #SoilIndexItemsPage,
	#superclass : #SoilIndexPage,
	#instVars : [
		'items',
		'lastTransaction',
		'keySize'
	],
	#category : #'Soil-Core-Index-Common'
}

{ #category : #accessing }
SoilIndexItemsPage class >> indexClass [
	^ self subclassResponsibility
]

{ #category : #testing }
SoilIndexItemsPage class >> isAbstract [
	<ignoreForCoverage>
	^ self == SoilIndexItemsPage
]

{ #category : #testing }
SoilIndexItemsPage class >> value: aValue matches: anotherValue [
	"the one place where an index value is compared with another. A page read back
	from disk holds its values as byte arrays, a page written in this image and a
	journal entry hold SoilObjectIds, and the two are never equal. So across
	representations the bytes decide. Within one representation its own #= does,
	because an object id that has no index yet (a new object before commit) has no
	bytes of its own - it only matches itself, and as bytes every such id of a
	segment would look the same"
	aValue = anotherValue ifTrue: [ ^ true ].
	^ aValue class ~= anotherValue class
		and: [ aValue asByteArray = anotherValue asByteArray ]
]

{ #category : #adding }
SoilIndexItemsPage >> addItem: anAssociation [
	"If the key is already there, it will be replaced"
	needWrite := true.

	items 
		findBinaryIndex: [ :each |  anAssociation key - each key ] 
		do: [:index | | removedItem |
			"replace the found index with the new value and return 
			the removed value"
			removedItem := items at: index.
			items at: index put: anAssociation.
			^ removedItem ]
		ifNone: [ :lower :upper |
			"upper will be an index bigger than collection size if 
			the element needs to be appended"
			(upper > items size) ifTrue: [
				items addLast: anAssociation.
				^ nil ].
			"if lower is greater than zero than lower and upper are 
			valid indexes where we need to insert in between"
			(lower > 0) ifTrue: [ 
				items add: anAssociation afterIndex: lower.
				^ nil ].
			"lower will be zero if the element needs to be added to 
			the front of the page"
			items addFirst: anAssociation.
			^ nil ]
]

{ #category : #adding }
SoilIndexItemsPage >> addItemDuplicate: anAssociation [

	| index |
	needWrite := true.
 	"add new item, supports multiple keys. To override, use itemAt:put:"
	items 
		findBinaryIndex: [ :each | anAssociation key - each key ] 
		do: [:idx |
			"if we have the key already, skip to the last and insert after"
			index := idx.
			[ index < items size and: [ (items at: index + 1) key = anAssociation key ] ] whileTrue: [ 
				index := index + 1 ].
			items add: anAssociation afterIndex: index.
			^ nil]
		ifNone: [ :lower :upper |
			"upper will be an index bigger than collection size if 
			the element needs to be appended"
			(upper > items size) ifTrue: [
				items addLast: anAssociation.
				^ nil ].
			"if lower is greater than zero than lower and upper are 
			valid indexes where we need to insert in between"
			(lower > 0) ifTrue: [ 
				items add: anAssociation afterIndex: lower.
				^ nil ].
			"lower will be zero if the element needs to be added to 
			the front of the page"
			items addFirst: anAssociation.
			^ nil ]
]

{ #category : #converting }
SoilIndexItemsPage >> asSoilFreePage [
	^ SoilFreePage new 
		offset: offset;
		pageSize: pageSize;
		markDirty
]

{ #category : #accessing }
SoilIndexItemsPage >> associationAt: anInteger [ 
	^ self
		associationAt: anInteger 
		ifAbsent: nil
]

{ #category : #accessing }
SoilIndexItemsPage >> associationAt: anInteger ifAbsent: aBlock [
	^ items 
		findBinary: [ :each | anInteger - each key] 
		ifNone: [ aBlock value ].
]

{ #category : #testing }
SoilIndexItemsPage >> canBeRemoved [
	^ self presentItemCount == 0
]

{ #category : #removing }
SoilIndexItemsPage >> cleanRemovedIn: index [
	self subclassResponsibility
]

{ #category : #accessing }
SoilIndexItemsPage >> firstItem [

	^ items isNotEmpty ifTrue: [ items first ]
]

{ #category : #testing }
SoilIndexItemsPage >> hasRoom [
	| used itemSize |
	itemSize := self keySize + self valueSize.
	used := self headerSize + 2 "items size" +(items size * itemSize).
	^ used <= (self pageSize - itemSize)
]

{ #category : #utilities }
SoilIndexItemsPage >> headerSize [
	^ super headerSize + 8 "last transaction number"
]

{ #category : #accessing }
SoilIndexItemsPage >> indexOfKey: anInteger [ 
	anInteger ifNil: [ ^ 0 ].
	^ items 
		findBinaryIndex: [ :each | anInteger - each key] 
		ifNone: [ 0 ]
]

{ #category : #accessing }
SoilIndexItemsPage >> indexOfKeyOrClosestAfter: key [ 
	"Answer the index of key in this page if present, else of the first key that comes
	after it, or 0 when no key of this page comes at or after key. This is useful if we
	enter the list at an unknown point"
	items isEmpty ifTrue: [ ^ 0 ].
	self lastKey < key ifTrue: [ ^ 0 ].
	^ items 
		findBinaryIndex: [ :each | key - each key ] 
		do: [ :found | found ] 
		ifNone: [ :before :after | after min: items size ]
]

{ #category : #initialization }
SoilIndexItemsPage >> initialize [
	super initialize.
	items := OrderedCollection new
]

{ #category : #initialization }
SoilIndexItemsPage >> initializeInIndex: aSoilSkipList [
]

{ #category : #testing }
SoilIndexItemsPage >> isDirty [
	^ self needsWrite or: [ self needsCleanup ] 
]

{ #category : #testing }
SoilIndexItemsPage >> isEmpty [
	^ items isEmpty 
]

{ #category : #testing }
SoilIndexItemsPage >> isNotEmpty [
	^ items isNotEmpty
]

{ #category : #testing }
SoilIndexItemsPage >> isOlderThan: aVersionNumber [ 
	^ lastTransaction <= aVersionNumber 
]

{ #category : #accessing }
SoilIndexItemsPage >> itemAfter: key [ 
	| i item |
	i := items findBinaryIndex: [ :each | key - each key] do: [ :e | e ] ifNone: [ ^ nil ] .
	(i == items size) ifTrue: [ ^ nil].
	item := items at: i + 1.
	^ item
]

{ #category : #accessing }
SoilIndexItemsPage >> itemAfterIndex: index [ 
	| item |
	(index >= items size) ifTrue: [ ^ nil].
	
	item := items at: index + 1.
	^ item
]

{ #category : #accessing }
SoilIndexItemsPage >> itemAt: anInteger ifAbsent: aBlock [
	^ items 
		findBinaryIndex: [ :each |  anInteger - each key ] 
		do: [:ind | items at: ind ]
		ifNone: aBlock 
]

{ #category : #accessing }
SoilIndexItemsPage >> itemAt: key put: anObject [
	"With duplicate keys there can be many items for key. If one of them has the value
	already, it is that one we replace: any other would lose its value"
	| index removedItem |
	index := self itemIndexForKey: key value: anObject.
	index = 0 ifTrue: [ 
		index := items 
			findBinaryIndex: [ :each |  key - each key ] 
			ifNone: [ KeyNotFound signal: 'this method is just for replacing items' ] ].
	removedItem := items at: index.
	items at: index put: (key -> anObject).
	needWrite := true.
	^ removedItem
]

{ #category : #accessing }
SoilIndexItemsPage >> itemAtIndex: index [
	^ items at: index 
]

{ #category : #accessing }
SoilIndexItemsPage >> itemBefore: key [

	| item |
	item := items findBinary: [ :each | key - each key] do: [ :e | e ] ifNone: [ ^ nil ] .
	^ items before: item ifAbsent: nil
]

{ #category : #accessing }
SoilIndexItemsPage >> itemBeforeIndex: index [

	(index == 1) ifTrue: [ ^ nil ].
	^ items at: index - 1
]

{ #category : #accessing }
SoilIndexItemsPage >> itemCapacity [
	^ ((self pageSize - (self headerSize + 2 "items size" )) / (self keySize + self valueSize)) floor
]

{ #category : #accessing }
SoilIndexItemsPage >> itemIndexForKey: key [ 
	| index prevIndex |
	index := items 
		findBinaryIndex: [ :each | key - each key ] 
		do: [ :idx |  ^ idx ] 
		ifNone: [ ^ 0 ].
	"we are at a position where the key is present but we want to
	resolve the first key occurrence so we scan left"
	prevIndex := index.
	[ prevIndex > 1 ] whileTrue: [ 
		((items at: prevIndex - 1) key = key) ifFalse: [ ^ prevIndex ].
		prevIndex := prevIndex - 1.
  ].
	^ 0 
]

{ #category : #accessing }
SoilIndexItemsPage >> itemIndexForKey: key value: anObject [  
	| index prevIndex nextIndex |
	index := items 
		findBinaryIndex: [ :each | key - each key ] 
		do: [ :idx | 
			"now that we've found the key let's check if the value does
			match as well"
			(self class value: (items at: idx) value matches: anObject) 
				ifTrue: [ ^ idx ].
			idx] 
		ifNone: [ ^ 0 ].
	"we've found the key but not anObject as value. We scan backward to find 
	all keys that are the same to find anObject"
	prevIndex := index.
	[ prevIndex > 1 and: [ (items at: prevIndex - 1) key = key] ] whileTrue: [ 
		prevIndex := prevIndex - 1.
		(self class value: (items at: prevIndex) value matches: anObject) ifTrue: [ 
			^ prevIndex ] ].
	"backward scanning didn't help so we scan forward to find the same key in 
	the other direction still looking for anObject"
	nextIndex := index.
	[ nextIndex <= items size and: [ (items at: nextIndex) key = key] ] whileTrue: [ 
		(self class value: (items at: nextIndex) value matches: anObject) ifTrue: [ 
			^ nextIndex ] .
		nextIndex := nextIndex + 1 ].
		
	^ 0 
]

{ #category : #accessing }
SoilIndexItemsPage >> itemRemoveAt: key [ 
	^ self 
		itemRemoveAt: key 
		ifAbsent: [ KeyNotFound signalFor: key in: self ]
]

{ #category : #accessing }
SoilIndexItemsPage >> itemRemoveAt: anInteger ifAbsent: aBlock [
	| item |
	items 
		findBinaryIndex: [ :each |  anInteger - each key ] 
		do: [:ind | item := items removeAt: ind ]
		ifNone: [ ^ aBlock value ].
	needWrite := true.
	^ item
]

{ #category : #accessing }
SoilIndexItemsPage >> itemRemoveIndex: anInteger [
	| item |
	item := items at: anInteger.
	items removeAt: anInteger.
	needWrite := true.
	^ item
]

{ #category : #accessing }
SoilIndexItemsPage >> items [
	^ items
]

{ #category : #accessing }
SoilIndexItemsPage >> keySize [
	^ keySize
]

{ #category : #accessing }
SoilIndexItemsPage >> keySize: anInteger [ 
	(anInteger == 0) ifTrue: [ Error signal: 'cannot use key size 0' ].
	keySize := anInteger
]

{ #category : #accessing }
SoilIndexItemsPage >> label [ 
	^ 'items page'
]

{ #category : #accessing }
SoilIndexItemsPage >> lastItem [

	^ items isNotEmpty ifTrue: [ items last ] ifFalse: [ nil ]
]

{ #category : #accessing }
SoilIndexItemsPage >> lastKey [

	^ items isNotEmpty ifTrue: [ items last key ]
]

{ #category : #accessing }
SoilIndexItemsPage >> lastTransaction [
	^ lastTransaction
]

{ #category : #accessing }
SoilIndexItemsPage >> lastTransaction: anInteger [ 
	lastTransaction := anInteger
]

{ #category : #testing }
SoilIndexItemsPage >> needsCleanup [ 
	^ items size > self presentItemCount 
]

{ #category : #accessing }
SoilIndexItemsPage >> numberOfItems [
	^ items size
]

{ #category : #copying }
SoilIndexItemsPage >> postCopy [ 
	super postCopy.
	items := items copy.
]

{ #category : #utilities }
SoilIndexItemsPage >> presentItemCount [
	^ (items reject: [ :each | each value isRemoved ]) size 
]

{ #category : #reading }
SoilIndexItemsPage >> readFrom: aStream [ 
	super readFrom: aStream.
	self readItemsFrom: aStream
]

{ #category : #reading }
SoilIndexItemsPage >> readItemsFrom: aStream [ 
	| numberOfItems |
	"calculate the maximum number of items that can be stored in this
	page so we spend that amount removing the need for the collection 
	to grow"
	items := OrderedCollection new: self itemCapacity.
	numberOfItems := (aStream next: self itemsSizeSize) asInteger.
	numberOfItems timesRepeat: [ 
		items add: ((aStream next: self keySize) asInteger -> (aStream next: self valueSize) ) ]
]

{ #category : #writing }
SoilIndexItemsPage >> readLastTransactionFrom: aStream [ 
	lastTransaction := (aStream next: 8) asInteger.

]

{ #category : #accessing }
SoilIndexItemsPage >> setItems: aCollection [ 
	items := aCollection
]

{ #category : #accessing }
SoilIndexItemsPage >> smallestKey [
	^ items first key
]

{ #category : #accessing }
SoilIndexItemsPage >> valueAt: anInteger [ 
	^ self 
		valueAt: anInteger 
		ifAbsent: nil 
]

{ #category : #accessing }
SoilIndexItemsPage >> valueAt: anInteger ifAbsent: aBlock [
	^ (self 
		associationAt: anInteger
		ifAbsent: aBlock) value
]

{ #category : #accessing }
SoilIndexItemsPage >> valueSize [
	^ self subclassResponsibility
]

{ #category : #accessing }
SoilIndexItemsPage >> valueSize: anInteger [ 
	^ self subclassResponsibility
]

{ #category : #writing }
SoilIndexItemsPage >> writeItemsOn: aStream [ 
	aStream nextPutAll: (items size asByteArrayOfSize: self itemsSizeSize).
	items do: [ :assoc |
		aStream 
			nextPutAll: (assoc key asByteArrayOfSize: self keySize);
			nextPutAll: (assoc value asByteArrayOfSize: self valueSize)].

]

{ #category : #writing }
SoilIndexItemsPage >> writeOn: aStream [ 
	super writeOn: aStream.
	self writeItemsOn: aStream
	
]
