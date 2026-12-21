"
As a B+Tree, the SoilBTree index has index nodes.

The entries are indexKey -> pageNumber

The pageNumber can be that of another index page or of a data page.

For the root index page, we have a subclass SoilBTreeRootPage
"
Class {
	#name : #SoilBTreeIndexPage,
	#superclass : #SoilBTreePage,
	#category : #'Soil-Core-Index-BTree'
}

{ #category : #accessing }
SoilBTreeIndexPage class >> pageCode [ 
	^ 5
]

{ #category : #private }
SoilBTreeIndexPage >> find: aKey with: aBTree [
	| item page |
	item := self findKey: aKey.
	page := aBTree pageAt: item value.
	^ page find: aKey with: aBTree
]

{ #category : #searching }
SoilBTreeIndexPage >> findKey: aKey [
	"answer the item with the largest key that is <= aKey, or nil if all keys are after it.
	This is the item whose page can contain aKey"
	| low high last |
	items isEmpty ifTrue: [ ^ nil ].
	"when appending, it is always the last one"
	last := items last.
	last key <= aKey ifTrue: [ ^ last ].
	"binary search: the keys up to low are <= aKey, those from high on are after it"
	low := 0.
	high := items size.
	[ high - low > 1 ] whileTrue: [ | middle |
		middle := low + high // 2.
		(items at: middle) key <= aKey
			ifTrue: [ low := middle ]
			ifFalse: [ high := middle ] ].
	^ low = 0 ifTrue: [ nil ] ifFalse: [ items at: low ]
]

{ #category : #initialization }
SoilBTreeIndexPage >> initializeInIndex: aSoilSkipList [ 
	keySize := aSoilSkipList keySize
]

{ #category : #adding }
SoilBTreeIndexPage >> insertItem: item for: iterator [
	| foundItem return newPage  |
	
	foundItem := self findKey: item key.
	
	return := (iterator index pageAt: foundItem value) insertItem: item for: iterator.
	return indexEntryNeeded ifFalse: [  ^ return ].
	
	"We need to add to this index page"
	self addItem: return indexEntry.
	iterator index addDirtyPage: self.
	self hasRoom ifTrue: [  ^ return indexEntry: nil].
		
	"no space, we have to split"
	newPage := iterator index splitIndexPage: self.
	
	"check that the current and new pages are balanced"
	newPage bTreeAssertion.
	self bTreeAssertion.
	
	
	"we need to add the new page to the index above"
	^ return indexEntry: (newPage smallestKey -> newPage offset)
]

{ #category : #testing }
SoilBTreeIndexPage >> isIndexPage [
	^ true
]

{ #category : #testing }
SoilBTreeIndexPage >> needsCleanup [
	"We can recycle empty index pages"
	^ self isEmpty
]

{ #category : #printing }
SoilBTreeIndexPage >> printOn: aStream [ 
	aStream << 'index page : #' << offset asString
]

{ #category : #reading }
SoilBTreeIndexPage >> readItemsFrom: aStream [ 
	| numberOfItems |
	"calculate the maximum number of items that can be stored in this
	page so we spend that amount removing the need for the collection 
	to grow"
	items := OrderedCollection new: self itemCapacity.
	numberOfItems := (aStream next: self itemsSizeSize) asInteger.
	numberOfItems timesRepeat: [ 
		items add: ((aStream next: self keySize) asInteger -> (aStream next: self pointerSize) asInteger ) ]
]

{ #category : #removing }
SoilBTreeIndexPage >> remove: aKey for: aBTree [
	| item page ret  |
	
	item := self findKey: aKey.
	page := aBTree pageAt: item value.
	ret := page remove: aKey for: aBTree.
	"if the key is in the index, we have to update or remove"
	(self hasKey: aKey) ifTrue: [
				aBTree addDirtyPage: self.
				(ret notNil and: [page isNotEmpty])
					ifTrue: [ item key: page items first key]
				   ifFalse: [self itemRemoveAt: aKey]].
	^ ret
]

{ #category : #removing }
SoilBTreeIndexPage >> removeItem: anItem for: aBTree [
	| item page ret aKey |
	
	aKey := anItem key.
	item := self findKey: aKey.
	page := aBTree pageAt: item value.
	ret := page remove: aKey for: aBTree.
	"if the key is in the index, we have to update or remove"
	(self hasKey: aKey) ifTrue: [
				aBTree addDirtyPage: self.
				(ret notNil and: [page isNotEmpty])
					ifTrue: [ item key: page items first key]
				   ifFalse: [self itemRemoveAt: aKey]].
	^ ret
]

{ #category : #accessing }
SoilBTreeIndexPage >> valueSize [
	"our values are indexes of other pages"
	^ self pointerSize
]

{ #category : #accessing }
SoilBTreeIndexPage >> valueSize: anInteger [
	"ignore, not used, the index pages store the pageID as the value, size is static defined in #pointerSize"
]
