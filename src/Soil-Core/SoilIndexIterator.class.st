Class {
	#name : #SoilIndexIterator,
	#superclass : #Object,
	#instVars : [
		'index',
		'currentPage',
		'currentKey',
		'itemStrategy',
		'currentPageIndex'
	],
	#category : #'Soil-Core-Index-Common'
}

{ #category : #enumerating }
SoilIndexIterator >> associationsDo: aBlock [
	| item |
	"set currentPage to nil to force starting at the first element"
	currentPage := nil.
	[ (item := self nextAssociation ) notNil ] 
		whileTrue: [ aBlock value: item ]
]

{ #category : #accessing }
SoilIndexIterator >> at: aKeyObject [
	^ self 
		at: aKeyObject 
		ifAbsent: [ KeyNotFound signalFor: aKeyObject in: self  ] 
]

{ #category : #accessing }
SoilIndexIterator >> at: aKeyObject add: anObject [

	^ self basicAt: (index indexKey: aKeyObject) add: anObject
]

{ #category : #accessing }
SoilIndexIterator >> at: aKeyObject ifAbsent: aBlock [
	^ self find: aKeyObject ifAbsent: aBlock
]

{ #category : #accessing }
SoilIndexIterator >> at: aKeyObject put: anObject [
	<ignoreForCoverage>
	self
		deprecated: 'Please use #at:add:'
		transformWith: '`@receiver at: `@arg1 put: `@arg2' -> '`@receiver at: `@arg1 add: `@arg2'.

	^ self at: aKeyObject add: anObject
]

{ #category : #testing }
SoilIndexIterator >> atEnd [
	"whether there is no entry left to read with #next. Looks ahead and leaves the position where it was"
	| page key pageIndex nextAssociation |
	page := currentPage.
	key := currentKey.
	pageIndex := currentPageIndex.
	nextAssociation := self nextAssociation.
	currentPage := page.
	currentKey := key.
	currentPageIndex := pageIndex.
	^ nextAssociation isNil
]

{ #category : #accessing }
SoilIndexIterator >> atIndex: anInteger [
	| current |
	current := self firstAssociation.
	2 to: anInteger do: [ :idx |
		current := self nextAssociation ].
	^ current value
]

{ #category : #private }
SoilIndexIterator >> basicAt: key add: anObject [
	self subclassResponsibility 
]

{ #category : #private }
SoilIndexIterator >> basicNextAssociation [
	| item |
	currentPage ifNil: [ 
		currentPage := index store headerPage.
		currentKey := nil.
		currentPageIndex := 0 ].
	[ currentPage isNil ] whileFalse: [  
		"if there is a current key the item after that key is next
		if present"
		item := currentPageIndex > 0
			ifTrue: [  
				(currentPage itemAfterIndex: currentPageIndex)
					ifNotNil: [ :i | 
						currentPageIndex := currentPageIndex + 1.
						currentKey := i key. 
						^ i ]
					ifNil: [ 
						"if we did not find an element after the current key we
						need to proceed with the next page.
						For the last page there is no next page and we return nil"
						(currentPage isLastPage) ifTrue: [ ^ nil ].
						"if there is a next page we set it to current and restart"
						currentPage := self nextPage.
						currentKey := nil.
						currentPageIndex := 0 ] ]
			ifFalse: [
				"without currentKey we are looking for the first item in a page.
				If the currentPage is empty we advance the page and restart"
				currentPage isEmpty 
					ifTrue: [ 
						currentPage := self nextPage.
						currentKey := nil.
						currentPageIndex := 0. ]
					ifFalse: [
						"if the currentPage has an item we set currentKey and 
						return the found item"
						currentPage firstItem ifNotNil: [ :item2 | 
							currentKey := item2 key.
							currentPageIndex := 1. 
							^ item2 ] ] ] ].
	"if we end up here then there was no next page to continue looking for the
	next item"
	^ nil 
]

{ #category : #private }
SoilIndexIterator >> basicNextKeyCloseTo: key [
	"the key of the first item at or after key on the pages, whether this iterator sees it or
	not -- see #nextKeyCloseTo:. Leaves the cursor on that item, or behind the last item of
	the page key belongs to when nothing follows"
	| indexKey pageForKey |
	indexKey := index indexKey: key.
	self findPageFor: indexKey.
	currentPageIndex := currentPage indexOfKeyOrClosestAfter: indexKey.
	currentPageIndex > 0 ifTrue: [ 
		^ currentKey := (currentPage itemAtIndex: currentPageIndex) key ].
	"No key of this page comes at or after key. That does not mean the index has none:
	#indexOfKeyOrClosestAfter: looks at a single page while #findPageFor: stops at the page key
	would belong to, and key can land in the gap between that page and the one after it.
	So we look on, and the first item we meet is the entry key asked for."
	pageForKey := currentPage.
	[ (currentPage := self nextPage) notNil ] whileTrue: [ 
		currentPage isEmpty ifFalse: [ 
			currentPageIndex := 1.
			^ currentKey := currentPage firstItem key ] ].
	"nothing follows that holds anything, so key sits behind the whole index"
	currentPage := pageForKey.
	currentPageIndex := currentPage numberOfItems + 1.
	currentKey := currentPage lastKey.
	^ nil
]

{ #category : #private }
SoilIndexIterator >> basicPreviousAssociation [
	| item |
	"Find the association before"
	currentKey ifNil: [ ^ self error: 'you need to navigate first using find: or last, for example'].
	currentPage ifNil: [ self findPageFor: currentKey].
	[ currentPage isNil ] whileFalse: [  
		item := currentPageIndex > 0 
			ifTrue: [  
				(currentPage itemBeforeIndex: currentPageIndex)
					ifNotNil: [ :i | 
						currentPageIndex := currentPageIndex - 1.
						currentKey := i key. 
						^ i ]
					ifNil: [ 
						"are we the first page? if yes, there is no item before"
						currentPage isHeaderPage ifTrue: [ 
							currentKey := nil.
							currentPageIndex := 0.
							^ nil ].
						currentPage := self previousPage.
						currentKey := nil.
						currentPageIndex := 0 ] ]
			ifFalse: [
				currentPage isEmpty ifTrue: [ ^ nil ].
				^ currentPage lastItem ifNotNil: [ :item2 | 
					currentKey := item2 key. 
					currentPageIndex := currentPage numberOfItems.
					item2 ] ] ].
	Error signal: 'it should not be possible to end up here while trying to find previous association'
]

{ #category : #private }
SoilIndexIterator >> convertValue: anObject [ 
	anObject ifNil: [ ^ nil ].
	^ itemStrategy 
		ifNotNil: [ itemStrategy convertValue: anObject ]
		ifNil: [ anObject ]
]

{ #category : #accessing }
SoilIndexIterator >> currentPage [

	^ currentPage
]

{ #category : #accessing }
SoilIndexIterator >> currentPage: anObject [

	currentPage := anObject
]

{ #category : #accessing }
SoilIndexIterator >> currentPageIndex [

	^ currentPageIndex
]

{ #category : #enumerating }
SoilIndexIterator >> do: aBlock [
	| item |
	"set currentPage to nil to force starting at the first element"
	currentPage := nil.
	"We use basicNextAssociation to avoid the creation of intermediate associations of nextAssociation"
	[ (item := self basicNextAssociation ) notNil ] whileTrue: [ 
 		(self restoreItem: item) ifNotNil: [ :notNil |
			(self convertValue: notNil value)
				ifNotNil: [ :value | aBlock value: value ] ] ]
]

{ #category : #private }
SoilIndexIterator >> find: key [
	^ self find: key ifAbsent: nil
]

{ #category : #private }
SoilIndexIterator >> find: key ifAbsent: aBlock [
	
	^ index hasUniqueKeys 
		ifTrue: [ self findOne: key ifAbsent: aBlock  ]
		ifFalse: [ self findAll: key ifAbsent: aBlock ]
	
]

{ #category : #accessing }
SoilIndexIterator >> findAll: key ifAbsent: aBlock [ 
	| indexKey assoc values |
	indexKey := index indexKey: key.
	self findPageFor: indexKey.
	currentPageIndex := currentPage indexOfKey: indexKey.
	currentKey := (currentPage items at: currentPageIndex ifAbsent: [ ^ aBlock value ]) key. 
	(currentKey = indexKey ) ifFalse: [ ^ aBlock value ].
	"find first occurrence"
	assoc := self basicPreviousAssociation.
	[ assoc notNil and: [ assoc key = indexKey ] ] whileTrue: [ 
		assoc := self basicPreviousAssociation ].
	(assoc notNil and: [assoc key = indexKey]) ifFalse: [ assoc := self basicNextAssociation ] . 
	"now we are on the first item with the key"
	values := OrderedCollection new.
	[ assoc notNil and: [ assoc key = indexKey ] ] whileTrue: [ 
		| toAdd |
		toAdd := self convertValue: (self restoreItem: assoc) value.
		toAdd ifNotNil: [values add: toAdd].
		assoc := self basicNextAssociation
	 ].
	assoc ifNotNil: [self basicPreviousAssociation].
		
	^ values ifEmpty: aBlock 
]

{ #category : #private }
SoilIndexIterator >> findOne: key ifAbsent: aBlock [
	| value item |
	currentKey := index indexKey: key.
	self findPageFor: currentKey.

	currentPageIndex := currentPage indexOfKey: currentKey.
	currentPageIndex == 0 ifTrue: [ ^ aBlock value ].
	value := (currentPage itemAtIndex: currentPageIndex) value.
	item := self restoreItem: currentKey -> value.
	^ item
		ifNotNil: [ 
			(self convertValue: item value) 
				ifNil: [ aBlock value ] ]
		ifNil: [ aBlock value ]
	

]

{ #category : #private }
SoilIndexIterator >> findPageFor: indexKey [ 
	^ self subclassResponsibility
]

{ #category : #private }
SoilIndexIterator >> findPageFor: indexKey value: anObject [
	"Position on the item indexKey -> anObject: answer the page holding it and leave
	currentPageIndex on the item, or 0 when the index does not hold it. Duplicates of
	indexKey can spread over the pages before the one #findPageFor: stops at, so we walk
	back until the item turns up or we reach the header page"
	| page itemIndex |
	page := self findPageFor: indexKey.
	[ (itemIndex := page itemIndexForKey: indexKey value: anObject) > 0 or: [ page isHeaderPage ] ]
		whileFalse: [ page := page previousPageIn: index ].
	currentPageIndex := itemIndex.
	^ currentPage := page
]

{ #category : #accessing }
SoilIndexIterator >> first [
	^ self firstAssociation value
]

{ #category : #accessing }
SoilIndexIterator >> first: anInteger [
	| result |
	result := OrderedCollection new: anInteger.
	anInteger timesRepeat: [
		| next |
		next := self next ifNil: [ ^ result].
		result add: next ].
	^ result
]

{ #category : #accessing }
SoilIndexIterator >> firstAssociation [ 
	"Note: key will be index key"
	| item |
	currentPage := index store headerPage.
	currentKey := nil.
	currentPageIndex := 0.
	item := self nextAssociation.
	currentKey := item ifNotNil: [ item key ].
	^ item
]

{ #category : #accessing }
SoilIndexIterator >> firstPage [
	^ currentPage := index firstPage
]

{ #category : #accessing }
SoilIndexIterator >> goToNextPage [ 
	^ currentPage := self nextPage 
]

{ #category : #accessing }
SoilIndexIterator >> goToPreviousPage [ 
	^ currentPage := self previousPage 

]

{ #category : #accessing }
SoilIndexIterator >> index [
	^index
]

{ #category : #accessing }
SoilIndexIterator >> index: anIndex [ 
	index := anIndex
]

{ #category : #private }
SoilIndexIterator >> isCurrentItemVisible [
	"whether the item the cursor is on is there for this iterator: not removed for its
	transaction and not added after it began -- the question #findOne:ifAbsent: asks"
	| item |
	item := currentPage itemAtIndex: currentPageIndex.
	^ (self restoreItem: currentKey -> item value)
		ifNil: [ false ]
		ifNotNil: [ :restored | restored value notNil ]
]

{ #category : #testing }
SoilIndexIterator >> isEmpty [
 
	^ index isEmpty or: [  
		self currentPage: index firstPage.
		"all items might be removed and not restorable"
 		self index firstPage items allSatisfy: [ :each |
 		  	(self restoreItem: each) isNil ]]
]

{ #category : #accessing }
SoilIndexIterator >> last [
	^ self lastAssociation value
]

{ #category : #accessing }
SoilIndexIterator >> last: anInteger [
	| result |
	result := OrderedCollection new: anInteger.
	result add: self last.
	anInteger - 1 timesRepeat: [
		| prev |
		prev := self previous ifNil: [ ^ result].
		result add: prev ].
	^ result reversed
]

{ #category : #accessing }
SoilIndexIterator >> lastAssociation [
	"Note: key will be index key"
	| lastAssociation restoredItem |
	currentPage := self lastPage.
	"the index could be empty, currentPage (the headerpage) is empty in this case"
	currentPage isEmpty ifTrue: [ ^nil ]. 
	lastAssociation := currentPage lastItem.
	currentKey := lastAssociation key.
	currentPageIndex := currentPage numberOfItems.
	[restoredItem := self restoreItem: lastAssociation] whileNil: [   
			"if the last entry is deleted, we need to take the one before"
			lastAssociation := self basicPreviousAssociation ifNil: [ ^nil ]].
	^ restoredItem key -> (self convertValue: restoredItem value)
]

{ #category : #accessing }
SoilIndexIterator >> lastPage [
	^ self subclassResponsibility
]

{ #category : #accessing }
SoilIndexIterator >> moveKey: oldKey to: newKey [ 
	^ self 
		moveKey: oldKey 
		to: newKey 
		ifAbsent: [ KeyNotFound signalFor: oldKey in: self ]
]

{ #category : #accessing }
SoilIndexIterator >> moveKey: oldKey to: newKey ifAbsent: aBlock [
	"Move the entry at oldKey to newKey and answer the value that moved. Both halves run on
	this iterator - the descent to the two keys has to happen either way, but one iterator
	is enough for both. The value travels as it is, so the object it refers to is never
	resolved.

	An entry already sitting at newKey is overwritten, just like #at:put: does.

	Needs an index with unique keys. With duplicates, #removeKey: takes every entry under
	oldKey while only one can be added back, and the rest would disappear without a word."
	| oldValue |
	index hasUniqueKeys ifFalse: [ 
		SoilError signal: 'moving a key needs an index with unique keys' ].
	oldValue := self removeKey: oldKey ifAbsent: [ ^ aBlock value ].
	self at: newKey add: oldValue asSoilObjectId.
	^ oldValue
]

{ #category : #accessing }
SoilIndexIterator >> next [
	| nextAssociation |
	nextAssociation := self basicNextAssociation ifNil: [ ^nil ].
	^ (self restoreItem: nextAssociation)
		ifNotNil: [ :restoredItem | self convertValue: restoredItem value ]
		ifNil: [ self next ]
	
]

{ #category : #accessing }
SoilIndexIterator >> next: anInteger [
	| result |
	result := OrderedCollection new: anInteger.
	anInteger timesRepeat: [
		| next |
		next := self next ifNil: [ ^ result].
		result add: next ].
	^ result
]

{ #category : #accessing }
SoilIndexIterator >> nextAfter: key [
	^ (self find: key) ifNotNil: [ self next ]
]

{ #category : #accessing }
SoilIndexIterator >> nextAssociation [
	"Note: key will be index key"
	| nextAssociation restoredItem |
	nextAssociation := self basicNextAssociation ifNil: [ ^nil ].
	restoredItem := self restoreItem: nextAssociation.
	^ restoredItem 
		ifNotNil: [ restoredItem key -> (self convertValue: restoredItem value)] 
		ifNil: [ self nextAssociation ] 
]

{ #category : #accessing }
SoilIndexIterator >> nextAssociationAfter: key [
	"Note: key will be index key"
	self find: key.
	(currentPageIndex == 0) ifTrue: [ ^ nil ].
	^ self nextAssociation
]

{ #category : #accessing }
SoilIndexIterator >> nextCloseTo: key [
	"Answer the value of the first entry at or after key, even if key itself is not there.
	nil when the index holds nothing at or after key."
	| nextExisitingKey |
	nextExisitingKey := (self nextKeyCloseTo: key) ifNil: [ ^nil ]. 
	^ self at: nextExisitingKey
]

{ #category : #accessing }
SoilIndexIterator >> nextKeyCloseTo: key [
	"Answer the key of the first entry at or after key and leave the cursor on that entry.
	Answer nil when the index holds nothing at or after key, with the cursor one behind the
	last item, so that reading backwards still answers that item instead of skipping it.
	Note: returned key will be an index key

	An entry is one this iterator sees, the same that #at: finds. A removal leaves a
	tombstone on its page for as long as an older reader may still need the entry, and the
	page lookup answers it like any other key -- whoever then asked #at: for that key got
	KeyNotFound for a key it had just been given. So a key that is not there for my
	transaction is stepped over. An older reader, for which it is not removed, still gets it."
	| found |
	found := self basicNextKeyCloseTo: key.
	[ found notNil and: [ self isCurrentItemVisible not ] ] whileTrue: [
		| page |
		page := currentPage.
		found := self basicNextAssociation ifNotNil: [ :item | item key ].
		found ifNil: [
			"only what this iterator does not see follows, so key sits behind everything
			it does see"
			currentPage := page.
			currentPageIndex := page numberOfItems + 1.
			currentKey := page lastKey ] ].
	^ found
]

{ #category : #accessing }
SoilIndexIterator >> nextPage [ 
	| nextPageIndex |
	nextPageIndex := currentPage next.
	^ (nextPageIndex > 0)
		ifTrue: [ self pageAt: nextPageIndex ]
		ifFalse: [ nil ]
]

{ #category : #accessing }
SoilIndexIterator >> pageAt: anInteger [
	^ index store pageAt: anInteger
]

{ #category : #enumerating }
SoilIndexIterator >> pagesDo: aBlock [ 
	currentPage := index store headerPage.
	[ currentPage isNil ] whileFalse: [ 
		aBlock value: currentPage.
		currentPage := self nextPage ]
]

{ #category : #accessing }
SoilIndexIterator >> previous [
	^ self previousAssociation value
]

{ #category : #accessing }
SoilIndexIterator >> previous: anInteger [
	| result |
	result := OrderedCollection new: anInteger.
	anInteger timesRepeat: [
		| previous |
		previous := self previous ifNil: [ ^ result].
		result add: previous ].
	^ result
]

{ #category : #accessing }
SoilIndexIterator >> previousAssociation [
	"Note: key will be index key"
	| previousAssociation restoredItem |
	previousAssociation := self basicPreviousAssociation ifNil: [ ^nil ].
	restoredItem := self restoreItem: previousAssociation.
	^ restoredItem 
		ifNotNil: [ restoredItem key -> (self convertValue: restoredItem value)] 
		ifNil: [ self previousAssociation ] 
]

{ #category : #accessing }
SoilIndexIterator >> previousKeyCloseTo: key [
	"Answer the key of the last entry at or before key and leave the cursor on that entry. nil when
	the index holds nothing at or before key. Note: returned key will be an index key.

	The counterpart of #nextKeyCloseTo:, with the same idea of an entry: one this iterator sees,
	the same that #at: finds. A key that is not there for my transaction is stepped over, an older
	reader, for which it is not removed, still gets it"
	| found item |
	found := self basicNextKeyCloseTo: key.
	"on the entry of key itself, when there is one and it is seen"
	(found notNil and: [ found = (index indexKey: key) and: [ self isCurrentItemVisible ] ]) ifTrue: [ ^ found ].
	"otherwise the cursor stands on the entry after key, or behind the last one, and the one before
	is the answer. An index without an entry has no key to step back from"
	currentKey ifNil: [ ^ nil ].
	[ (item := self basicPreviousAssociation) notNil ] whileTrue: [
		(self restoreItem: item) ifNotNil: [ ^ item key ] ].
	^ nil
]

{ #category : #accessing }
SoilIndexIterator >> previousPage [ 
	| previousPageIndex |
			
	previousPageIndex := currentPage previous.
	^(previousPageIndex > 0)
				ifTrue: [ self pageAt: previousPageIndex ]
				ifFalse: [ nil ]
]

{ #category : #removing }
SoilIndexIterator >> removeItemsSuchThat: aBlock [ 
	self pagesDo: [ :page | page items removeAllSuchThat: aBlock ].

]

{ #category : #removing }
SoilIndexIterator >> removeKey: key [
	^ self 
		removeKey: key 
		ifAbsent: [ KeyNotFound signalFor: key in: self ]
]

{ #category : #removing }
SoilIndexIterator >> removeKey: key ifAbsent: aBlock [
	| indexKey item oldValue |
	index hasUniqueKeys ifFalse: [ ^ self removeKeyAll: key ifAbsent: aBlock ].
	indexKey := index indexKey: key.
	"We search for the data page for the key to update the value with a removed ID
	and return the prior value just like #at: would do"
	self findPageFor: indexKey.

	self flag: #todo.
	"this is a hack to be able to find the first occurrence but in a 
	very inefficient way"
	currentPageIndex := currentPage indexOfKey: indexKey.
	currentKey := (currentPage items at: currentPageIndex ifAbsent: [ ^ aBlock value ]) key. 
	
	item :=  self restoreItem: (currentPage itemAtIndex: currentPageIndex).
	oldValue := item
		ifNotNil: [ 
			(self convertValue: item value) 
				ifNil: [ aBlock value ] ]
		ifNil: [ aBlock value ].
	"We replace the value with the removed ID. As the key stays, we do not need to do a full insert 
	(e.g no need to update index pages for the BTree"
	currentPage items at: currentPageIndex put: indexKey -> (SoilRemovedObjectId for: oldValue).
	currentPage markForWrite.
	index addDirtyPage: currentPage.

	index decreaseSize.
	^ oldValue
]

{ #category : #removing }
SoilIndexIterator >> removeKey: key value: value [
	^ self 
		removeKey: key 
		value: value
		ifAbsent: [ KeyNotFound signalFor: key in: self ]
]

{ #category : #removing }
SoilIndexIterator >> removeKey: key value: value ifAbsent: aBlock [
	| indexKey item oldValue |
	indexKey := index indexKey: key.
	"We search for the data page for the key to update the value with a removed ID
	and return the prior value just like #at: would do. #findPageFor:value: leaves
	currentPageIndex on the item, or 0 if it is absent"
	self findPageFor: indexKey value: value.
	currentKey := (currentPage items at: currentPageIndex ifAbsent: [ ^ aBlock value ]) key. 
	
	item :=  self restoreItem: (currentPage itemAtIndex: currentPageIndex).
	oldValue := item
		ifNotNil: [ 
			(self convertValue: item value) 
				ifNil: [ aBlock value ] ]
		ifNil: [ aBlock value ].
	"We replace the value with the removed ID. As the key stays, we do not need to do a full insert 
	(e.g no need to update index pages for the BTree"
	currentPage items at: currentPageIndex put: indexKey -> (SoilRemovedObjectId for: oldValue).
	currentPage markForWrite.
	index addDirtyPage: currentPage.

	index decreaseSize.
	^ oldValue
]

{ #category : #removing }
SoilIndexIterator >> removeKeyAll: key ifAbsent: aBlock [
	"we remove all the entries for key"
	| all |
	all := index at: key ifAbsent: [^ aBlock value].
	all do: [ :each | self removeKey: key value: each ].
	^all
]

{ #category : #initialization }
SoilIndexIterator >> resetCurrentKey [ 	
	currentKey := nil.
	currentPageIndex := 0
]

{ #category : #private }
SoilIndexIterator >> restoreItem: anItem [ 
	^ anItem 
]

{ #category : #enumerating }
SoilIndexIterator >> reverseDo: aBlock [ 
	| item |
	self lastAssociation ifNotNil: [ :last |  aBlock value: last value ] ifNil: [ ^self ].
	
	"We use basicNextAssociation to avoid the creation of intermediate associations of nextAssociation"
	[ (item := self basicPreviousAssociation ) notNil ] whileTrue: [ 
 		(self restoreItem: item) ifNotNil: [ :notNil |
			(self convertValue: notNil value)
				ifNotNil: [ :value | aBlock value: value ] ] ]
]

{ #category : #accessing }
SoilIndexIterator >> size [ 
	^ index size
]

{ #category : #accessing }
SoilIndexIterator >> sizeViaIteration [
	"We iterate over all elements to get the size. Slow!"
	| sum |
	sum := 0.
	self do: [ :each | sum := sum + 1 ].
	^ sum
]

{ #category : #enumerating }
SoilIndexIterator >> upToEnd [
	"all values from the current position to the end, in key order. Unlike #do: and #values it
	does not start over"
	| result next |
	result := OrderedCollection new.
	[ (next := self next) notNil ] whileTrue: [ result add: next ].
	^ result
]

{ #category : #transactions }
SoilIndexIterator >> updateCurrentTransaction: anInteger [ 
	currentPage lastTransaction: anInteger
]

{ #category : #enumerating }
SoilIndexIterator >> values [ 
	| values |
	values := OrderedCollection new.
	self do: [ :each |
		values add: each ].
	^ values
]
