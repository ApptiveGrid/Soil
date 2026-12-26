"
As a B+Tree, the SoilBTree has data only in the leaves, which are all instances of SoilBTreeDataPage.

The data pages form a linked list and can be traversed fast in the direction of the next page. 

There are two subclasses: one for the hearder, one for the following data pages
"
Class {
	#name : #SoilAbstractBTreeDataPage,
	#superclass : #SoilBTreePage,
	#instVars : [
		'previous',
		'next',
		'valueSize'
	],
	#category : #'Soil-Core-Index-BTree'
}

{ #category : #testing }
SoilAbstractBTreeDataPage class >> isAbstract [
	<ignoreForCoverage>
	^ self == SoilAbstractBTreeDataPage
]

{ #category : #private }
SoilAbstractBTreeDataPage >> find: aKey with: aBTree [
	^ self

]

{ #category : #utilities }
SoilAbstractBTreeDataPage >> headerSize [
	^ super headerSize  
		+ (self pointerSize * 2) "prev and next"

]

{ #category : #initialization }
SoilAbstractBTreeDataPage >> initialize [ 
	super initialize.
	next := 0. "0 means this is the last page"
	previous := 0  "0 means this is the first page"
]

{ #category : #adding }
SoilAbstractBTreeDataPage >> insertItem: anItem for: iterator [

	| index newPage pageWithItem replaced return appending |

	index := iterator index.
	index addDirtyPage: self.

	replaced := index hasUniqueKeys 
		ifTrue: [ self addItem: anItem ]
		ifFalse: [ 
			(self itemIndexForKey: anItem key value: anItem value) > 0
				ifTrue: [ self itemAt: anItem key put: anItem value ]
				ifFalse: [ self addItemDuplicate: anItem ] ].
	"overwriting a key does not change the size of an index"
	replaced ifNil: [ index increaseSize ].
			
	return := SoilBTreeReturnWrapper new returnValue: replaced value.

	self hasRoom ifTrue: [  iterator currentPage: self. ^ return ].
	"We have to split"
	appending := self isAppendOf: anItem.
	newPage := index splitPage: self appending: appending.
	"the page that holds the item now is the one that gets the transaction of the commit.
	Asked for the value as well, a duplicate key can be on both pages"
	pageWithItem := ((newPage itemIndexForKey: anItem key value: anItem value) > 0
						ifTrue: [ newPage ]
						ifFalse: [ self ]).
	iterator currentPage: pageWithItem.
	
	"check that the current and new pages are balanced. When appending,
	the new page holds only the new item"
	appending ifFalse: [ newPage bTreeAssertion ].
	self bTreeAssertion.
	
	"we need to add the new page to the index above"
	^ return indexEntry: (newPage smallestKey -> newPage offset)
]

{ #category : #testing }
SoilAbstractBTreeDataPage >> isAppendOf: anItem [
	"anItem was added at the end of the last page, with a key greater than
	any other: as happens with ascending keys"

	^ self isLastPage and: [
		  items size > 1 and: [ items last key = anItem key and: [ (items at: items size - 1) key < anItem key ] ] ]
]

{ #category : #testing }
SoilAbstractBTreeDataPage >> isIndexPage [
	^false
]

{ #category : #testing }
SoilAbstractBTreeDataPage >> isLastPage [
	^ next == 0
]

{ #category : #accessing }
SoilAbstractBTreeDataPage >> next [
	^next
]

{ #category : #accessing }
SoilAbstractBTreeDataPage >> next: anInteger [
	next := anInteger.
	needWrite := true
]

{ #category : #accessing }
SoilAbstractBTreeDataPage >> nextPageIn: btree [
	^btree pageAt: next
]

{ #category : #accessing }
SoilAbstractBTreeDataPage >> previous [
	^ previous
]

{ #category : #accessing }
SoilAbstractBTreeDataPage >> previous: anObject [
	previous := anObject.
	needWrite := true
]

{ #category : #accessing }
SoilAbstractBTreeDataPage >> previousPageIn: btree [
	^btree pageAt: previous
]

{ #category : #reading }
SoilAbstractBTreeDataPage >> readHeaderFrom: aStream [
	super readHeaderFrom: aStream.
	previous := (aStream next: self pointerSize) asInteger.
	next := (aStream next: self pointerSize) asInteger
]

{ #category : #removing }
SoilAbstractBTreeDataPage >> remove: aKey for: aBTree [
	"remove and return the item"
	| return | 
	return :=  self itemRemoveAt: aKey ifAbsent: nil.
	return ifNotNil: [ aBTree addDirtyPage: self ].
	^ return
]

{ #category : #removing }
SoilAbstractBTreeDataPage >> removeItem: anItem for: aBTree [
	"remove and return the item"
	| return keyIndex | 
	keyIndex := self itemIndexForKey: anItem key value: anItem value. 
	
	keyIndex = 0 ifTrue: [ ^nil ]. "nothing found"
	
	return := items at: keyIndex.
	items removeAt: keyIndex.
	aBTree addDirtyPage: self.
	^ return
]

{ #category : #accessing }
SoilAbstractBTreeDataPage >> valueSize [ 
	^ valueSize
]

{ #category : #accessing }
SoilAbstractBTreeDataPage >> valueSize: anInteger [ 
	valueSize := anInteger 
]

{ #category : #writing }
SoilAbstractBTreeDataPage >> writeHeaderOn: aStream [ 
	super writeHeaderOn: aStream.
	aStream
		nextPutAll: (previous asByteArrayOfSize: self pointerSize);
		nextPutAll: (next asByteArrayOfSize: self pointerSize)
]
