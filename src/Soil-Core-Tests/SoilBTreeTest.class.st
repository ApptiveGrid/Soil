Class {
	#name : #SoilBTreeTest,
	#superclass : #ParametrizedTestCase,
	#instVars : [
		'index',
		'uniqueKeys'
	],
	#category : #'Soil-Core-Tests-Index'
}

{ #category : #'building suites' }
SoilBTreeTest class >> testParameters [

	^ ParametrizedTestMatrix new
		  addCase: { (#uniqueKeys -> true) };
		  addCase: { (#uniqueKeys -> false) };
		  yourself
]

{ #category : #running }
SoilBTreeTest >> assertSoilDuplicate: actual equals: expected [

	uniqueKeys
		ifTrue: [ self assert: actual equals: expected ]
		ifFalse: [ self assertCollection: actual hasSameElements: { expected } ]
]

{ #category : #running }
SoilBTreeTest >> setUp [ 
	super setUp.
	index := SoilBTree new 
		path: 'sunit-btree';
		destroy;
		initializeFilesystem;
		initializeHeaderPage;
		keySize: 8;
		valueSize: 8;
		uniqueKeys: uniqueKeys
]

{ #category : #running }
SoilBTreeTest >> tearDown [ 
	index ifNotNil: [ 
		index close ].
	super tearDown
]

{ #category : #tests }
SoilBTreeTest >> testAdd2 [

	index keySize: 1016.

	index at: 6 add: (6 asByteArrayOfSize: 8).
	self assertSoilDuplicate: (index at: 6) equals: (6 asByteArrayOfSize: 8).

	index at: 16 add: (16 asByteArrayOfSize: 8).
	self assertSoilDuplicate: (index at: 6) equals: (6 asByteArrayOfSize: 8).
	self assertSoilDuplicate: (index at: 16) equals: (16 asByteArrayOfSize: 8).

	"We have two pages"
	self assert: index pages size equals: 2.
	"one index, one data"
	self assert: index indexPages size equals: 1.
	self assert: index dataPages size equals: 1.
	"index page has just the default entry for the smalles possible key"
	self assert: (index rootPage items collect: #key) size equals: 1.
	self assert: (index rootPage items collect: #key) first equals: 0.

	"with adding 26, we have to split the data page. As 26 is appended, it
	moves alone to the new page"
	index at: 26 add: (26 asByteArrayOfSize: 8).
	self assert: index pages size equals: 3.
	self assert: index indexPages size equals: 1.
	self assert: index dataPages size equals: 2.

	self assertSoilDuplicate: (index at: 6) equals: (6 asByteArrayOfSize: 8).
	self assertSoilDuplicate: (index at: 16) equals: (16 asByteArrayOfSize: 8).
	self assertSoilDuplicate: (index at: 26) equals: (26 asByteArrayOfSize: 8).

	"index page has two entries: 0 and 26"
	self assert: (index rootPage items collect: #key as: Array) equals: #( 0 26 ).

	"36 fits into the page of 26"
	index at: 36 add: (36 asByteArrayOfSize: 8).
	self assert: index pages size equals: 3.
	self assert: index dataPages size equals: 2.

	"adding 46 causes overflow in data node, have to add the new page to index"
	index at: 46 add: (46 asByteArrayOfSize: 8).

	self assert: index pages size equals: 4.
	self assert: index indexPages size equals: 1.
	self assert: index dataPages size equals: 3.

	self assertSoilDuplicate: (index at: 6) equals: (6 asByteArrayOfSize: 8).
	self assertSoilDuplicate: (index at: 16) equals: (16 asByteArrayOfSize: 8).
	self assertSoilDuplicate: (index at: 26) equals: (26 asByteArrayOfSize: 8).
	self assertSoilDuplicate: (index at: 36) equals: (36 asByteArrayOfSize: 8).
	self assertSoilDuplicate: (index at: 46) equals: (46 asByteArrayOfSize: 8).

	"index page has three entries: 0 and 26 and 46"
	self assert: (index rootPage items collect: #key as: Array) equals: #( 0 26 46 ).

	"56 fits into the page of 46, adding 66 causes overflow in data node and the index node"
	index at: 56 add: (56 asByteArrayOfSize: 8).
	index at: 66 add: (66 asByteArrayOfSize: 8).

	self assert: index pages size equals: 7.
	self assert: index indexPages size equals: 3.
	self assert: index dataPages size equals: 4.

	#( 6 16 26 36 46 56 66 ) do: [ :key |
		self assertSoilDuplicate: (index at: key) equals: (key asByteArrayOfSize: 8) ].

	"the root now points to two index pages"
	self assert: (index rootPage items collect: #key as: Array) equals: #( 0 46 ).
	self assert: ((index pageAt: 6) items collect: #key as: Array) equals: #( 0 26 ).
	self assert: ((index pageAt: 7) items collect: #key as: Array) equals: #( 46 66 )
]

{ #category : #tests }
SoilBTreeTest >> testAddFirstOverflow [

	| page capacity |
	capacity := index headerPage itemCapacity.
	1 to: capacity do: [ :n | index at: n add: (n asByteArrayOfSize: 8) ].
	self assert: index pages size equals: 3.
	"keys are appended, so the full page keeps its items and only the last key moves to the new page"
	self assert: (index pageAt: 1) numberOfItems equals: 252.
	index at: capacity + 1 add: (capacity + 1 asByteArrayOfSize: 8).
	self assert: index pages size equals: 3.
	page := index pageAt: 3.
	self assert: page numberOfItems equals: 2.
	self assert: page items first key equals: 253.
	self assert: page items last key asByteArray equals: #[ 254 ].
	"check that the next pointer is correct after split"
	self
		assert: (index pageAt: index headerPage next)
		identicalTo: (index pageAt: 3)
]

{ #category : #tests }
SoilBTreeTest >> testAddRandom [

	| numEntries entries result |
	"just some random adding and checking that we can find it. tree is configured to create lots of pages"
	index
		keySize: 512;
		valueSize: 512.

	numEntries := 20.
	entries := OrderedCollection new: numEntries.


	numEntries timesRepeat: [
		| toAdd |
		toAdd := (numEntries * 20) atRandom.
		entries add: toAdd.
		index at: toAdd add: toAdd asDummySoilObjectId ].

	"check size"
	self assert: index size equals: entries asSet size.

	"can we find all the keys we added?"
	entries do: [ :each |
		self assertSoilDuplicate: (index at: each) equals: each asDummySoilObjectId ].

	"iterate index, all should be in entries"
	
	result := OrderedCollection new.
	"we use do: to iterate over the index"
	index do: [ :each |
		result add: each].
	
	entries := (entries collect: #asDummySoilObjectId).
	result do: [ :each | self assert: (entries includes: each) ].
	
	index reverseDo: [ :each |
		result add: each].
	result do: [ :each | self assert: (entries includes: each) ].
]

{ #category : #tests }
SoilBTreeTest >> testAddSecondOverflow [

	| page capacity |
	capacity := index headerPage itemCapacity.
	1 to: capacity do: [ :n | index at: n add: (n asByteArrayOfSize: 8) ].
	self assert: index pages size equals: 3.
	"keys are appended, so the full page keeps its items and only the last key moves to the new page"
	self assert: (index pageAt: 1) numberOfItems equals: 252.
	1 to: capacity do: [ :n |
		index at: capacity + n add: (capacity + n asByteArrayOfSize: 8) ].
	self assert: index pages size equals: 4.
	page := index pageAt: 4.
	self assert: page numberOfItems equals: 1.
	self assert: page items first key equals: 506.
	"check that the next pointer is correct after split"
	self
		assert: ((index headerPage nextPageIn: index) nextPageIn: index)
		identicalTo: (index pageAt: 4).
	index writePages
]

{ #category : #tests }
SoilBTreeTest >> testAddSecondOverflowReload [

	| page capacity |
	capacity := index headerPage itemCapacity.
	1 to: capacity do: [ :n | index at: n add: (n asByteArrayOfSize: 8) ].
	self assert: index pages size equals: 3.
	"keys are appended, so the full page keeps its items and only the last key moves to the new page"
	self assert: (index pageAt: 1) numberOfItems equals: 252.
	1 to: capacity do: [ :n |
		index at: capacity + n add: (capacity + n asByteArrayOfSize: 8) ].
	self assert: index pages size equals: 4.
	page := index pageAt: 4.
	self assert: page numberOfItems equals: 1.
	self assert: page items first key equals: 506.
	"check that the next pointer is correct after split"
	self
		assert: ((index headerPage nextPageIn: index) nextPageIn: index)
		identicalTo: (index pageAt: 4).

	index writePages.
	index close.
	index := SoilBTree new
		         path: 'sunit-btree';
		         initializeFilesystem.
	self
		assertSoilDuplicate: (index at: capacity)
		equals: (capacity asByteArrayOfSize: 8)
]

{ #category : #'tests - duplicate' }
SoilBTreeTest >> testAddingDuplicateKeyAcrossPages [

	| elements ids |
	index allowDuplicateKeys.
	1 to: 250 do: [ :n | index at: n add: n asDummySoilObjectId ].
	ids := OrderedCollection new.
	1 to: 6 do: [ :n |
		ids add: n asDummySoilObjectId.
		index at: 251 add: n asDummySoilObjectId ].
	self assert: index size equals: 256.
	elements := index at: 251.
	self assertCollection: elements hasSameElements: ids
]

{ #category : #'tests - duplicate' }
SoilBTreeTest >> testAddingDuplicateKeyAcrossPagesRemove [
		"we add so many douplicate keys that we spill over to another page.
                  Then we delete one key-value from the first and last page. Tests that iterator delete can cross to the next page"

	| capacity iterator page |
	capacity := index headerPage itemCapacity.
	index allowDuplicateKeys.
	iterator := index newIterator.
	
	1 to: capacity do: [ :n |
		iterator at: 1 add: n asDummySoilObjectId ].
	page := iterator currentPage.
	1 to: capacity do: [ :n |
		iterator at: 1 add: (capacity + n) asDummySoilObjectId ].
	
	"we really added to a second page"
	self deny: page identicalTo: iterator currentPage.
	self assert: index size equals: capacity*2.
	
	"we should be able to delete from the first page"
	self assertCollection:  (index at: 1) includesAll: {1 asDummySoilObjectId}.
	iterator := index newIterator.
	"removing the first"
	iterator removeKey: 1 value: 1 asDummySoilObjectId.
	self assert: index size equals: capacity*2-1.
]

{ #category : #tests }
SoilBTreeTest >> testAt [

	| capacity |
	capacity := index headerPage itemCapacity.
	1 to: capacity do: [ :n | index at: n add: (n asByteArrayOfSize: 8) ].
	self assert: index pages size equals: 3.
	"keys are appended, so the full page keeps its items and only the last key moves to the new page"
	self assert: (index pageAt: 1) numberOfItems equals: 252.
	index at: capacity + 1 add: (capacity + 1 asByteArrayOfSize: 8).
	self assert: index pages size equals: 3.

	self assertSoilDuplicate: (index at: 1) equals: (1 asByteArrayOfSize: 8).
	self
		assertSoilDuplicate: (index at: capacity)
		equals: (capacity asByteArrayOfSize: 8).
	self
		assertSoilDuplicate: (index at: capacity + 1)
		equals: (capacity + 1 asByteArrayOfSize: 8).
	self should: [ index at: capacity + 2 ] raise: KeyNotFound
]

{ #category : #tests }
SoilBTreeTest >> testAtSecondOverflow [

	| capacity |
	capacity := index headerPage itemCapacity.
	1 to: capacity * 2 do: [ :n |
	index at: n add: (n asByteArrayOfSize: 8) ].
	self assert: index pages size equals: 4.
	"keys are appended, so the full page keeps its items and only the last key moves to the new page"
	self assert: (index pageAt: 1) numberOfItems equals: 252.
	1 to: capacity do: [ :n |
		index at: capacity + n add: (capacity + n asByteArrayOfSize: 8) ].
	self assert: index pages size equals: 4.

	self assertSoilDuplicate: (index at: 1) equals: (1 asByteArrayOfSize: 8).
	self
		assertSoilDuplicate: (index at: capacity)
		equals: (capacity asByteArrayOfSize: 8).
	self
		assertSoilDuplicate: (index at: capacity + 1)
		equals: (capacity + 1 asByteArrayOfSize: 8).
	self
		assertSoilDuplicate: (index at: capacity + capacity)
		equals: (capacity + capacity asByteArrayOfSize: 8).
	self should: [ index at: capacity * 2 + 1 ] raise: KeyNotFound
]

{ #category : #tests }
SoilBTreeTest >> testCopyOnWritePageAllocation [
	"A copy-on-write btree allocates data and index pages in its own copy:
	from one counter, so they never share an offset, and without touching
	the wrapped index, whose pages the commit allocates again"

	| copyOnWrite lastPageOffset dataPage indexPage |
	lastPageOffset := index headerPage lastPageOffset.
	copyOnWrite := index asCopyOnWrite.
	dataPage := copyOnWrite allocatePage.
	indexPage := copyOnWrite newIndexPage.
	self deny: indexPage offset equals: dataPage offset.
	self assert: copyOnWrite headerPage lastPageOffset equals: lastPageOffset + 2.
	self assert: index headerPage lastPageOffset equals: lastPageOffset
]

{ #category : #tests }
SoilBTreeTest >> testCreation [
	"we alwaus create one data page and the root index"
	self assert: index pages size equals: 2.
	"both pages start as dirty"
	self assert: (index pages at: 1) needsWrite.
	self assert: (index pages at: 2) needsWrite
]

{ #category : #'tests - duplicate' }
SoilBTreeTest >> testDuplicateKeysRoundtripAndCompact [

	index allowDuplicateKeys.
	self assert: index headerPage uniqueKeys equals: false.

	index writePages.
	index
		reopen;
		compact.
	self assert: index headerPage uniqueKeys equals: false.
]

{ #category : #tests }
SoilBTreeTest >> testFirst [

	| capacity |
	capacity := index headerPage itemCapacity * 2.

	1 to: capacity do: [ :n | index at: n add: (n asByteArrayOfSize: 8) ].
	self assert: index pages size equals: 4.
	self assert: index first equals: (1 asByteArrayOfSize: 8).
	self assert: (index first: 2) second equals: (2 asByteArrayOfSize: 8)
]

{ #category : #tests }
SoilBTreeTest >> testFreePageAdd [
	"This tests free page reuse after iterator based remove and cleanup"
	| iterator |
	iterator := index newIterator.
	1 to: 2500 do: [ :n | iterator at: n add: (n asByteArrayOfSize: 8) ].
	self assert: index headerPage lastPageOffset equals: 11.
	self assert: index headerPage firstFreePageIndex equals: 0.
	500 to: 1500 do: [ :n | iterator removeKey: n value: (n asByteArrayOfSize: 8)].
	self assert: index headerPage lastPageOffset equals: 11.
	self assert: index headerPage firstFreePageIndex equals: 0.
	index cleanUpToVersion: nil.
	self assert: index headerPage lastPageOffset equals: 11.
	"the first page that gets empty is reused as free list page"
	self assert: index headerPage firstFreePageIndex equals: 4.
	"subsequent removed pages are added to the first page"
	self
		assertCollection: (index store pageAt: 4) pageIndexes
		hasSameElements: #( 5 6 )
]

{ #category : #tests }
SoilBTreeTest >> testFreePageAddAndDelete [
	"This tests free page reuse after iterator based remove and cleanup"
	| iterator |
	uniqueKeys ifFalse: [ ^self ]. "test foruniqueKeys only"
	iterator := index newIterator.
	1 to: 280 do: [ :n | iterator at: n add: n asDummySoilObjectId ].
	self assert: index headerPage lastPageOffset equals: 3.
	self assert: index headerPage firstFreePageIndex equals: 0.
	1 to: 2000 do: [ :n |
		iterator at: 280 + n add: (200 + n) asDummySoilObjectId.
		iterator removeKey: n.
		index cleanUpToVersion: nil ].
	"pages emptied at the front are reused for the pages appended at the end,
	so the file does not grow and no free page is left"
	self assert: index headerPage lastPageOffset equals: 5.
	self assert: index headerPage firstFreePageIndex equals: 0
]

{ #category : #tests }
SoilBTreeTest >> testFreePageAddNested [
	"This tests free page reuse after iterator based remove and cleanup"
	
	| iterator nestedFreeIndexes |
	index
		maxLevel: 8;
		valueSize: 512.
	iterator := index newIterator.
	"create enough pages to test"
	1 to: 9000 do: [ :n | iterator at: n add: (n asByteArrayOfSize: 8) ].
	self assert: index headerPage lastPageOffset equals: 1509.
	self assert: index headerPage firstFreePageIndex equals: 0.
	"now we free more pages than a free page list has capacity"
	10 to: 8990 do: [ :n | iterator removeKey: n value: (n asByteArrayOfSize: 8)].
	index cleanUpToVersion: nil.
	self assert: index headerPage firstFreePageIndex equals: 4.
	self assert: (index store pageAt: 4) pageIndexes size equals: 1022.
	"as there were more than free list capacity there is a next free list page"
	self assert: (index store pageAt: 4) next equals: 1028.
	nestedFreeIndexes := (index store pageAt: 1028) pageIndexes copy
		                     copyWith: 1028.
	"we fill the index with enough elements to use all free pages including the nested 
	ones"
	1 to: 15 * 1018 do: [ :n |
	iterator at: n add: (n asByteArrayOfSize: 8) ].
	"there should be no more free page"
	self assert: index headerPage firstFreePageIndex equals: 0.
	"and all pageIndexes of the next free page should be included"
	self assert:
		((index store pages collect: #offset) includesAll: nestedFreeIndexes)
]

{ #category : #tests }
SoilBTreeTest >> testFreePageReuse [
	"This tests free page reuse after iterator based remove and cleanup"
	
	| iterator |
	iterator := index newIterator.
	1 to: 2500 do: [ :n | iterator at: n add: (n asByteArrayOfSize: 8) ].
	self assert: index headerPage lastPageOffset equals: 11.
	self assert: index headerPage firstFreePageIndex equals: 0.
	500 to: 1500 do: [ :n | iterator removeKey: n value: (n asByteArrayOfSize: 8)].
	index cleanUpToVersion: nil.
	self assert: index headerPage lastPageOffset equals: 11.
	2501 to: 2750 + 250 do: [ :n |
	iterator at: n add: (n asByteArrayOfSize: 8) ].
	index cleanUpToVersion: nil.
	"first free page is #4 with content #( 5 6 ). 
	Adding 500 entries should remove both pages for reuse"
	self assertEmpty: (index store pageAt: 4) pageIndexes.
	self assert: index headerPage lastPageOffset equals: 11
]

{ #category : #tests }
SoilBTreeTest >> testFreePageReuseAtEndAppend [
	"This tests free page reuse after iterator based remove and cleanup"
	| iterator |
	iterator := index newIterator.
	1 to: 2500 do: [ :n | iterator at: n add: (n asByteArrayOfSize: 8) ].
	self assert: index headerPage lastPageOffset equals: 11.
	self assert: index headerPage firstFreePageIndex equals: 0.
	500 to: 1500 do: [ :n | iterator removeKey: n value: (n asByteArrayOfSize: 8)].
	index cleanUpToVersion: nil.
	self assert: index headerPage lastPageOffset equals: 11.
	self
		assertCollection: (index store pageAt: 4) pageIndexes
		hasSameElements: #( 5 6 ).
	iterator := index newIterator.
	2501 to: 3500 do: [ :n |
	iterator at: n add: (n asByteArrayOfSize: 8) ].
	index cleanUpToVersion: nil.
	"readding the same amount of entries but at the end should reuse all 
	free pages making first free 0."
	self assert: index headerPage firstFreePageIndex equals: 0.
	"as the new entries did not fit exactly we have one more page at the 
	end which should have update the header page"
	self assert: index headerPage lastPageOffset equals: 12
]

{ #category : #tests }
SoilBTreeTest >> testIndexRewriting [

	| capacity fileSizeBefore |
	capacity := index firstPage itemCapacity.
	1 to: capacity + 1 do: [ :n |
	index at: n add: (n asByteArrayOfSize: 8) ].
	index flush.
	self assert: index headerPage lastPageOffset equals: 3.
	self assert: (index pageAt: 3) items size equals: 2.
	self assert: (index pageAt: 1) items size equals: 252.
	fileSizeBefore := index path size.
	index newPluggableRewriter rewrite.
	self assert: index headerPage lastPageOffset equals: 3.
	self assert: (index pageAt: 3) items size equals: 2.
	self assert: (index pageAt: 1) items size equals: 252.

	self assert: index path size equals: fileSizeBefore
]

{ #category : #tests }
SoilBTreeTest >> testIndexRewritingWithCleaning [

	| capacity |
	"we are testing cleanup for iterator level remove
	This test makes only sense for uniqueKeys as only here we can override a value with a removed ID using at:add:"
	index uniqueKeys ifFalse: [ ^self ]. 
	capacity := index firstPage itemCapacity.
	1 to: capacity + 1 do: [ :n |
	index at: n add: (n asByteArrayOfSize: 8) ].
	index flush.
	1 to: capacity do: [ :n | index at: n add: (SoilRemovedObjectId for:  (n asByteArrayOfSize: 8))  ].

	index newPluggableRewriter cleanRemoved run.
	self assert: index headerPage lastPageOffset equals: 2.
	self assert: (index pageAt: 1) items size equals: 1.
	self
		assertSoilDuplicate: (index at: capacity + 1)
		equals: (capacity + 1 asByteArrayOfSize: 8)
]

{ #category : #tests }
SoilBTreeTest >> testInsertAnswersReplacedValue [
	"adding answers the value that was replaced, and only a new item changes the size"
	| one two |
	one := 1 asByteArrayOfSize: 8.
	two := 2 asByteArrayOfSize: 8.
	self assert: (index basicAt: 5 add: one) isNil.
	self assert: index size equals: 1.
	"the same value again"
	self assert: (index basicAt: 5 add: one) equals: one.
	self assert: index size equals: 1.
	"another value replaces the first one, or is added to it when keys can be duplicate"
	self assert: (index basicAt: 5 add: two) equals: (uniqueKeys ifTrue: [ one ] ifFalse: [ nil ]).
	self assert: index size equals: (uniqueKeys ifTrue: [ 1 ] ifFalse: [ 2 ]).
	self assertCollection: (uniqueKeys ifTrue: [ { index at: 5 } ] ifFalse: [ index at: 5 ])
		hasSameElements: (uniqueKeys ifTrue: [ { two } ] ifFalse: [ { one. two } ])
]

{ #category : #tests }
SoilBTreeTest >> testIsEmpty [

	self assert: index isEmpty.
	index at: 1 add: #[ 1 2 ].
	self deny: index isEmpty
]

{ #category : #tests }
SoilBTreeTest >> testIsOpen [
 	self assert: index isOpen.
 	index close.
 	self deny: index isOpen
]

{ #category : #tests }
SoilBTreeTest >> testLast [

	| capacity |
	capacity := index headerPage itemCapacity * 2.

	1 to: capacity do: [ :n | index at: n add: (n asByteArrayOfSize: 8) ].
	self assert: index pages size equals: 4.
	self assert: index last equals: (capacity asByteArrayOfSize: 8)
]

{ #category : #tests }
SoilBTreeTest >> testLastPage [

	| capacity lastItem |
	index maxLevel: 8.
	capacity := index firstPage itemCapacity * 100.

	1 to: capacity do: [ :n | index at: n add: (n asByteArrayOfSize: 8) ].
	self assert: index pages size equals: 102.
	self assert: index lastPage offset equals: 102.
	self assert: index lastPage isLastPage.
	lastItem := index lastPage itemAt: capacity ifAbsent: [ nil ].
	self assert: lastItem value equals: (capacity asByteArrayOfSize: 8)
]

{ #category : #tests }
SoilBTreeTest >> testOverflowCopyOnWriteSplitting [

	| page capacity copyOnWrite |
	copyOnWrite := index asCopyOnWrite.
	capacity := copyOnWrite headerPage itemCapacity.
	1 to: capacity * 2 by: 2 do: [ :n |
	copyOnWrite at: n add: (n asByteArrayOfSize: 8) ].
	"the page split off is allocated in the copy, not in the wrapped index"
	self assert: copyOnWrite pages size equals: 3.
	self assert: index headerPage lastPageOffset equals: 2.

	"keys are appended, so only the last one moves to the new page"
	page := copyOnWrite pageAt: 3.
	self assert: page numberOfItems equals: 1.
	self assert: page items first key equals: 505.
	self assert: page items last key asByteArray equals: #[ 1 249 ]
]

{ #category : #tests }
SoilBTreeTest >> testPageAddFirst [

	| page indexPage |
	index at: 1 add: (1 asByteArrayOfSize: 8).
	index writePages.
	self assert: index pages size equals: 2.
	page := index headerPage.
	self assert: page numberOfItems equals: 1.
	self assert: page items first key equals: (index indexKey: 1).
	"the index page was updated"
	indexPage := index rootPage.
	"Index has been updated"
	self assert: indexPage items size equals: 1
]

{ #category : #tests }
SoilBTreeTest >> testPageAddFirstAndLoad [

	| page indexPage |
	index at: 1 add: (1 asByteArrayOfSize: 8).
	index writePages.
	self assert: index pages size equals: 2.
	page := index headerPage.
	self assert: page numberOfItems equals: 1.
	self assert: page items first key equals: (index indexKey: 1).
	"the index page was updated"
	indexPage := index rootPage.
	"Index has been updated"
	self assert: indexPage items size equals: 1.

	"load back"

	index close.
	index := SoilBTree new
		         path: 'sunit-btree';
		         initializeFilesystem.

	self assert: page items first key equals: (index indexKey: 1).
	"load succeeds"
	self assertSoilDuplicate: (index at: 1) equals: (1 asByteArrayOfSize: 8)
]

{ #category : #tests }
SoilBTreeTest >> testRecyclePage [

	| capacityFirst offset capacity iterator counter |
	capacityFirst := index firstPage itemCapacity.
	1 to: capacityFirst do: [ :n |
	index at: n add: (n asByteArrayOfSize: 8) ].
	self assert: index pages size equals: 3.
	offset := capacityFirst.
	iterator := index newIterator.
	2 to: 6 do: [ :p |
		index at: offset + 1 add: (offset + 1 asByteArrayOfSize: 8).
		capacity := index lastPage itemCapacity.
		offset + 2 to: offset + capacity do: [ :n |
		index at: n add: (n asByteArrayOfSize: 8) ].
		offset := offset + capacity ].
	self assert: index pages size equals: 8.
	index recyclePage: (index pages at: 3).
	self assert: index pages size equals: 8.
	"page 3 is the recycled page"
	self assert: index firstFreePage offset equals: 3.
	"the page is a free page"
	self assert: index firstFreePage class equals: SoilFreePage.
	"after, index 3 should not be a value in any index page item"
	index indexPages do: [ :indexPage |
		self assert:
			(indexPage items noneSatisfy: [ :item | item value == 3 ]) ].
	"if we follow the next pointer, we find only the non-recyled data pages"
	iterator := index newIterator.
	counter := 0.
	iterator pagesDo: [ :page | counter := counter + 1 ].
	"8 - 1 indexPage - 1 recycled page"
	self assert: counter equals: 6
]

{ #category : #tests }
SoilBTreeTest >> testRemoveAllFromPage [
	| entries return |
	"We test that after removing all entries from one page, #nextAssociation will continue to the next page"
	
	index keySize: 1016. "huge keySize forces multiple pages"
	entries := #( 104 247 56 281 61 286 66 337 308 1 400 272 347 335 45
	              62 207 7 123 140 ).


	entries do: [ :toAdd | index at: toAdd add: #[ 1 2 3 4 5 6 7 8 ] ].

	"can we find all the keys we added?"
	entries do: [ :each |
		self assertSoilDuplicate: (index at: each) equals: #[ 1 2 3 4 5 6 7 8 ] ].
	"#values iterates using #basicNextAssociation"
	self assert: index values size equals: entries size.

	index removeKey: 247.
	index removeKey: 272.
	self assert: (index pageAt: 11) isFreePage.
	self assert: index values size equals: entries size - 2.

	"We can search for a key that is in a page after the empty page"
	return := index newIterator find: 281.
	self assertSoilDuplicate: return equals: #[ 1 2 3 4 5 6 7 8 ]
]

{ #category : #tests }
SoilBTreeTest >> testRemoveFromIndex [

	| entries |
	"We test that removing an entry will update the index"
	index keySize: 1016.
					
	entries := #( 104 247 56 281 61 286 66 337 308 1 400 272 347 335 45
	              62 207 7 123 140 ).


	entries do: [ :toAdd |
		index at: toAdd add: (toAdd asByteArrayOfSize: 8) ].

	"can we find all the keys we added?"
	entries do: [ :each |
		self assertSoilDuplicate: (index at: each) equals: (each asByteArrayOfSize: 8) ].
	"page 13 is the data page that has 335 as its last key"
	self assert: (index pageAt: 13) items last key equals: 335.
	"now we remove 335"
	index removeKey: 335.
	"it is removed"
	self assert: (index at: 335 ifAbsent: [ true ]).
	"and the page does not hold it anymore"
	self deny: (index pageAt: 13) items last key equals: 335.
	"we can add it back"
	index at: 335 add: (335 asByteArrayOfSize: 8).
	self assert: (index pageAt: 13) items last key equals: 335.
	self
		assert: (index pageAt: 13) items last value
		equals: (335 asByteArrayOfSize: 8)
]

{ #category : #tests }
SoilBTreeTest >> testRemoveFromIndexAll [

	| entries remainingEntries |
	"We test that removing an entry will update the index"
	index 
		keySize: 512;
		valueSize: 512.

	entries := #( 104 247 56 281 61 286 66 337 308 1 400 272 347 335 45
	              62 207 7 123 140 ).
	remainingEntries := entries asOrderedCollection.

	entries do: [ :toAdd |
		index at: toAdd add: (toAdd asByteArrayOfSize: 8) ].
	"can we find all the keys we added?"
	entries do: [ :each |
		self assertSoilDuplicate: (index at: each) equals: (each asByteArrayOfSize: 8) ].


	entries do: [ :entry |
		| removed |
		removed := index removeKey: entry.
		self assertSoilDuplicate: removed equals: (entry asByteArrayOfSize: 8).
		remainingEntries remove: entry.
		"check that all remaining entries can be found"
		remainingEntries do: [ :each |
			self assertSoilDuplicate: (index at: each) equals: (each asByteArrayOfSize: 8) ].
		"check size, this makes sure we can iterate over all remaining entries"
		self assert: index values size equals: remainingEntries size ].
	self assert: index isEmpty.

	"just headerPage remains"	
	self assert: index dataPages size equals: 1.
	self assert: index dataPages first isHeaderPage.

	"and add back"
	entries do: [ :toAdd |
		index at: toAdd add: (toAdd asByteArrayOfSize: 8) ].
	entries do: [ :each |
		self assertSoilDuplicate: (index at: each) equals: (each asByteArrayOfSize: 8) ]
]

{ #category : #tests }
SoilBTreeTest >> testRemoveKey [

	| capacity removed |
	capacity := index headerPage itemCapacity.
	1 to: capacity do: [ :n | index at: n add: (n asByteArrayOfSize: 8) ].

	removed := index removeKey: 20.
	self assertSoilDuplicate: removed equals: (20 asByteArrayOfSize: 8).

	self assertSoilDuplicate: (index at: 1) equals: (1 asByteArrayOfSize: 8).
	self
		assertSoilDuplicate: (index at: capacity)
		equals: (capacity asByteArrayOfSize: 8).
	self should: [ index at: 20 ] raise: KeyNotFound.
	self should: [ index removeKey: 20 ] raise: KeyNotFound
]

{ #category : #tests }
SoilBTreeTest >> testRemoveKeyValue [

	| capacity removed |
	capacity := index headerPage itemCapacity.
	1 to: capacity do: [ :n | index at: n add: (n asByteArrayOfSize: 8) ].

	removed := index removeKey: 20 value: (20 asByteArrayOfSize: 8).
	self assert: removed equals: (20 asByteArrayOfSize: 8).

	self assertSoilDuplicate: (index at: 1) equals: (1 asByteArrayOfSize: 8).
	self
		assertSoilDuplicate: (index at: capacity)
		equals: (capacity asByteArrayOfSize: 8).
	self should: [ index at: 20 ] raise: KeyNotFound.
	self should: [ index removeKey: 20 ] raise: KeyNotFound
]

{ #category : #tests }
SoilBTreeTest >> testSize [

	| capacity |
	capacity := index headerPage itemCapacity.
	1 to: capacity do: [ :n | index at: n add: (n asByteArrayOfSize: 8) ].
	index at: capacity + 1 add: (capacity + 1 asByteArrayOfSize: 8).
	self assert: index pages size equals: 3.
	self assert: index size equals: capacity + 1
]

{ #category : #tests }
SoilBTreeTest >> testSplitInHalfWhenNotAppending [

	| capacity |
	capacity := index headerPage itemCapacity.
	"fill the first page with even keys, one short of a split"
	2 to: capacity - 1 * 2 by: 2 do: [ :n | index at: n add: (n asByteArrayOfSize: 8) ].
	self assert: index pages size equals: 2.
	self assert: (index pageAt: 1) numberOfItems equals: 252.
	"a key that is not appended at the end splits the full page in half"
	index at: 1 add: (1 asByteArrayOfSize: 8).
	self assert: index pages size equals: 3.
	self assert: (index pageAt: 1) numberOfItems equals: 126.
	self assert: (index pageAt: 1) items first key equals: 1.
	self assert: (index pageAt: 3) numberOfItems equals: 127.
	self assert: (index pageAt: 3) items first key equals: 252
]

{ #category : #tests }
SoilBTreeTest >> testSplitIndexPage [

	| entries |
	"this test leads to a split of a non-root index page"
	index
		keySize: 512;
		valueSize: 512.

	entries := #( 104 247 56 281 61 286 66 337 308 1 400 272 347 335 45
	              62 207 7 123 140 ).


	entries do: [ :toAdd |
		index at: toAdd add: (toAdd asByteArrayOfSize: 8) ].

	"can we find all the keys we added?"
	entries do: [ :each |
		self assertSoilDuplicate: (index at: each) equals: (each asByteArrayOfSize: 8) ].

	"check size, this makes sure we can iterate over all remaining entries"
	self assert: index values size equals: entries size
]

{ #category : #tests }
SoilBTreeTest >> testSplitIndexPageReleoad [

	| entries |
	"this test leads to a split of a non-root index page"
	index keySize: 512;
		   valueSize: 512.

	entries := #( 104 247 56 281 61 286 66 337 308 1 400 272 347 335 45
	              62 207 7 123 140 ).


	entries do: [ :toAdd |
		index at: toAdd add: (toAdd asByteArrayOfSize: 512) ].

	"can we find all the keys we added?"
	entries do: [ :each |
		self assertSoilDuplicate: (index at: each) equals: (each asByteArrayOfSize: 512) ].

	"write and reload"
	index writePages.
	index close.
	index := SoilBTree new
		         path: 'sunit-btree';
		         initializeFilesystem.

	"can we find all the keys we added?"
	entries do: [ :each |
		self assertSoilDuplicate: (index at: each) equals: (each asByteArrayOfSize: 512) ].

	"check size, this makes sure we can iterate over all remaining entries"
	self assert: index values size equals: entries size
]

{ #category : #accessing }
SoilBTreeTest >> uniqueKeys [

	^ uniqueKeys
]

{ #category : #accessing }
SoilBTreeTest >> uniqueKeys: anObject [

	uniqueKeys := anObject
]
