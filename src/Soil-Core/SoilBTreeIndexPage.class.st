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
	^ items
		findBinary: [ :each | aKey - each key ]
		ifNone: [ :before | before ]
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
	item key = aKey ifTrue: [
				needWrite := true.
				aBTree addDirtyPage: self.
				(ret notNil and: [page isNotEmpty])
					ifTrue: [ item key: page items first key]
				   ifFalse: [self itemRemoveAt: aKey]].
	^ ret
]

{ #category : #removing }
SoilBTreeIndexPage >> removeEntryOf: aPage at: item for: aBTree [
	"item is one of my items: it points to aPage, or to an index page that can have the entry"
	| page |
	item value = aPage offset ifFalse: [
		page := aBTree pageAt: item value.
		page isIndexPage ifFalse: [ ^ false ].
		(page removeEntryOf: aPage for: aBTree) ifFalse: [ ^ false ] ].
	needWrite := true.
	aBTree addDirtyPage: self.
	(page isNil or: [ page isEmpty ])
		ifTrue: [ items remove: item ]
		ifFalse: [ 
			"the index page below can have lost its first entry. We need a new item, as the
			copies of this page in open transactions share the old one"
			items at: (items identityIndexOf: item) put: page smallestKey -> page offset ].
	^ true
]

{ #category : #removing }
SoilBTreeIndexPage >> removeEntryOf: aPage for: aBTree [
	"remove the entry that points to aPage, here or in an index page below, and answer
	whether there was one. The key of the entry can be smaller than all keys of aPage, as
	it stays when the first items of a page are cleaned. So we go down by key, but compare
	the page offset"
	| item |
	(aPage isNotEmpty and: [ (item := self findKey: aPage smallestKey) isNotNil ]) ifTrue: [
		(self removeEntryOf: aPage at: item for: aBTree) ifTrue: [ ^ true ] ].
	"an empty page has no key to look for, and with duplicate keys the entry can be before
	the one we found"
	^ items copy anySatisfy: [ :each | 
		each ~~ item and: [ self removeEntryOf: aPage at: each for: aBTree ] ]
]

{ #category : #removing }
SoilBTreeIndexPage >> removeItem: anItem for: aBTree [
	| item page ret aKey |
	
	aKey := anItem key.
	item := self findKey: aKey.
	page := aBTree pageAt: item value.
	ret := page remove: aKey for: aBTree.
	"if the key is in the index, we have to update or remove"
	item key = aKey ifTrue: [
				needWrite := true.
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
