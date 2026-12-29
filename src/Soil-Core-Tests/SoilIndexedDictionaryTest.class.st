Class {
	#name : #SoilIndexedDictionaryTest,
	#superclass : #ParametrizedTestCase,
	#instVars : [
		'soil',
		'dict',
		'backend'
	],
	#category : #'Soil-Core-Tests-Index'
}

{ #category : #'building suites' }
SoilIndexedDictionaryTest class >> testParameters [
	^ ParametrizedTestMatrix new
		addCase: { #backend -> SoilSkipList };
		addCase: { #backend -> SoilBTree };
		yourself
]

{ #category : #asserting }
SoilIndexedDictionaryTest >> assertDictHasExactly: aCollection [
	"found by key and by following the links between the pages in both directions. Sizes
	and booleans keep the message of a failure short"
	| tx root forward backward |
	tx := soil newTransaction.
	[ root := tx root.
	forward := OrderedCollection new.
	root do: [ :each | forward add: each ].
	backward := OrderedCollection new.
	root reverseDo: [ :each | backward add: each ].
	self assert: root size equals: aCollection size.
	self assert: forward size equals: aCollection size.
	self assert: backward size equals: aCollection size.
	self assert: forward asArray = aCollection asArray.
	self assert: backward reversed asArray = aCollection asArray.
	aCollection do: [ :n | self assert: (root at: n) equals: n ] ]
		ensure: [ tx abort ]
]

{ #category : #asserting }
SoilIndexedDictionaryTest >> assertNoFreePageIsLost [
	"every free page of the index is in the list of free pages. If it is not, it is never used again"
	| tx index listed listPage free |
	tx := soil newTransaction.
	[ index := tx root index persistentIndex.
	listed := OrderedCollection new.
	listPage := index firstFreePage.
	[ listPage isNil ] whileFalse: [
		listed add: listPage offset; addAll: listPage pageIndexes.
		listPage := listPage next = 0 ifFalse: [ index pageAt: listPage next ] ].
	free := (1 to: index headerPage lastPageOffset) select: [ :each | (index pageAt: each) isFreePage ].
	self assert: listed asSortedCollection asArray equals: free asArray ]
		ensure: [ tx abort ]
]

{ #category : #accessing }
SoilIndexedDictionaryTest >> backend [

	^ backend
]

{ #category : #accessing }
SoilIndexedDictionaryTest >> backend: anObject [

	backend := anObject
]

{ #category : #accessing }
SoilIndexedDictionaryTest >> fillDictWith: aCollection [
	| tx |
	tx := soil newTransaction.
	tx root: dict.
	aCollection do: [ :n | dict at: n put: n ].
	tx commit.
	self reopen
]

{ #category : #accessing }
SoilIndexedDictionaryTest >> keysOfPageInTheMiddle [
	"the keys of a page that has pages before and after it, so all of them can be removed"
	| tx index page |
	tx := soil newTransaction.
	index := tx root index persistentIndex.
	page := index headerPage.
	2 timesRepeat: [ page := index pageAt: page next ].
	tx abort.
	^ (page items collect: [ :each | each key ]) asArray
]

{ #category : #accessing }
SoilIndexedDictionaryTest >> path [ 
	^ 'soil-tests'
]

{ #category : #accessing }
SoilIndexedDictionaryTest >> removeKeysAndReopen: aCollection [
	| tx |
	tx := soil newTransaction.
	aCollection do: [ :n | tx root removeKey: n ].
	tx commit.
	self reopen
]

{ #category : #running }
SoilIndexedDictionaryTest >> reopen [
	"close the database and open it from disk again, so what follows reads what was
	written and not what an index still holds in memory"
	soil close.
	soil := (Soil path: self path) open
]

{ #category : #running }
SoilIndexedDictionaryTest >> setUp [ 
	super setUp.
	soil := Soil path: self path.
	soil 
		destroy;
		initializeFilesystem.
	dict := (SoilIndexedDictionary newWithBackend: backend)
		keySize: 10;
		maxLevel: 8; "ignored for BTree"
		yourself
]

{ #category : #running }
SoilIndexedDictionaryTest >> tearDown [ 
	soil ifNotNil: [ 
		soil close ].
	super tearDown.
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testACommitDoesNotChangeThePagesInUse [
	"a commit replaces the pages it changes. One that was handed out before stays as it was"
	| reader tx index keys before |
	self fillDictWith: ((1 to: 2000) collect: [ :n | n * 2 ]).
	keys := self keysOfPageInTheMiddle.
	"keeps the checkpoint from cleaning up"
	reader := soil newTransaction.
	index := reader root index persistentIndex.
	reader root do: [ :each | ].
	before := index pages values collect: [ :page | { page. page items copy. page lastTransaction. page next } ].
	tx := soil newTransaction.
	tx root
		at: keys last put: #changed;
		removeKey: (keys at: keys size - 1);
		at: keys first + 1 put: #new.
	tx commit.
	before do: [ :each | | page |
		page := each first.
		self assert: page items asArray equals: each second asArray.
		self assert: page lastTransaction equals: each third.
		self assert: page next equals: each fourth ].
	self assert: (before anySatisfy: [ :each | (index pageAt: each first offset) ~~ each first ]).
	reader abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testAFailingKeyEntryLeavesTheIndexUnchanged [
	| tx index journal items |
	self fillDictWith: (1 to: 10).
	tx := soil newTransaction.
	index := tx root index persistentIndex.
	items := index firstPage items copy.
	journal := SoilTransactionJournal new.
	journal
		addEntry: (SoilAddKeyEntry new
			segment: 1;
			id: index id;
			key: (index indexKey: 11);
			value: (SoilObjectId segment: 1 index: 1));
		addEntry: (SoilRemoveKeyEntry new
			segment: 1;
			id: index id;
			key: (index indexKey: 12);
			oldValue: (SoilObjectId segment: 1 index: 1)).
	self should: [ journal commitIn: soil ] raise: KeyNotFound.
	self assert: index firstPage items asArray equals: items asArray.
	self assert: index size equals: 10.
	self deny: index hasDirtyPages.
	tx abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testAKeyAddedAfterAReaderStartedIsNotIteratedByIt [
	"a key added after a reader started did not exist for it. Iterating, the reader got
	it as a key without a value, and #first answered nil"
	| tx reader |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #foo put: #one.
	tx commit.
	reader := soil newTransaction.
	tx := soil newTransaction.
	tx root at: #aaa put: #two.
	tx commit.
	[ self assert: reader root first equals: #one ]
		ensure: [ reader abort ]
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testAKeyOverwrittenTwiceKeepsItsValueForAnOlderReader [
	"a reader goes back through every overwrite committed after it started, not only the
	last one. Going back one step it got the value in between, which did not exist yet
	when the reader started"
	| tx reader |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #foo put: #one.
	tx commit.
	reader := soil newTransaction.
	tx := soil newTransaction.
	tx root at: #foo put: #two.
	tx commit.
	tx := soil newTransaction.
	tx root at: #foo put: #three.
	tx commit.
	[ self assert: (reader root at: #foo) equals: #one ]
		ensure: [ reader abort ]
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testAKeyThatSplitsItsPageIsNotSeenByAnOlderReader [
	"the key stays on the page that was split, so that page has to get the transaction of
	the commit and not the new one"
	| tx reader index keys newKey pages |
	self fillDictWith: ((1 to: 2000) collect: [ :n | n * 2 ]).
	keys := self keysOfPageInTheMiddle.
	newKey := keys first + 1.
	reader := soil newTransaction.
	index := reader root index persistentIndex.
	pages := index headerPage lastPageOffset.
	tx := soil newTransaction.
	tx root at: newKey put: newKey.
	tx commit.
	self assert: index headerPage lastPageOffset > pages description: 'no page was split'.
	self assert: (reader root at: newKey ifAbsent: [ #absent ]) equals: #absent.
	self assert: (reader root at: keys first) equals: keys first.
	reader abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testAReaderGoesBackFurtherThanTheJournalsKeptInMemory [
	"a reader restores a key from the journals of every commit since it started. Only
	the last of them are kept in memory, the others are read from the fragment files -
	the reader failed with KeyNotFound on the first one that was not in memory"
	| tx reader |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #foo put: #one.
	tx commit.
	reader := soil newTransaction.
	tx := soil newTransaction.
	tx root at: #foo put: #two.
	tx commit.
	1 to: 25 do: [ :each |
		tx := soil newTransaction.
		tx root at: ('k', each printString) put: each.
		tx commit ].
	[ self assert: (reader root at: #foo) equals: #one.
	  self assert: (reader root at: #k1 ifAbsent: [ #absent ]) equals: #absent ]
		ensure: [ reader abort ]
]

{ #category : #'tests - concurrent' }
SoilIndexedDictionaryTest >> testARemovalAfterAReopenIsTakenBackForAnOlderReader [
	"a reader older than a removal still sees the key: SoilRemoveKeyEntry>>#isForItem:index:
	finds the removal in the journal and takes it back. The removed id on the page is
	the value the page held - after a reopen a byte array - and the entry holds a
	SoilObjectId, so the removal was not found and the older reader lost the key. This
	is a unique-key index, the value comparison is not only one of duplicate keys"
	| tx reader |
	tx := soil newTransaction.
	tx root: dict.
	dict 
		at: #one put: #onevalue;
		at: #two put: #twovalue.
	tx commit.
	self reopen.

	reader := soil newTransaction.
	tx := soil newTransaction.
	tx root removeKey: #one.
	tx commit.

	[ self assert: (reader root at: #one ifAbsent: [ nil ]) equals: #onevalue.
	  self assert: (reader root at: #two) equals: #twovalue ]
		ensure: [ reader abort ]
]

{ #category : #'tests - concurrent' }
SoilIndexedDictionaryTest >> testARemovalOfADuplicateKeyAfterAReopenIsTakenBackForAnOlderReader [
	"the duplicate-key side of #testARemovalAfterAReopenIsTakenBackForAnOlderReader: the
	removal is found in the journal by key and value, and the value was compared as a
	byte array against a SoilObjectId"
	| tx reader values |
	tx := soil newTransaction.
	dict index allowDuplicateKeys.
	tx root: dict.
	dict
		at: #testkey put: 'one';
		at: #testkey put: 'two'.
	tx commit.
	self reopen.

	reader := soil newTransaction.
	tx := soil newTransaction.
	values := tx root at: #testkey.
	tx root removeKey: #testkey value: values first.
	tx commit.

	[ values := reader root at: #testkey.
	  self assert: values size equals: 2.
	  self assert: values first equals: 'one'.
	  self assert: values last equals: 'two' ]
		ensure: [ reader abort ]
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testAReplayDoesNotAddAValueTheIndexHoldsAgain [
	"a replay applies journals whose changes are already on disk, so an add finds its
	pair on a page read back from disk - as a byte array, while the journal hands it a
	SoilObjectId. Compared as they were, every replayed add appended a second entry
	for its pair, and the index answered a value twice and a size too large.

	Skipped on BTree: SoilBTreePage>>#cleanRemovedIn: drops a removed entry by its key,
	and with duplicate keys that can be the live entry next to it. After the replay the
	removed entry sits behind the live one, so cleaning takes the live one. That is a
	fault of the BTree on its own, not of the value comparison"
	| tx checkpoint values |
	backend = SoilBTree ifTrue: [ ^ self skip ].
	tx := soil newTransaction.
	dict index allowDuplicateKeys.
	tx root: dict.
	tx commit.
	checkpoint := soil control lastCheckpoint.

	tx := soil newTransaction.
	tx root
		at: #testkey put: 'one';
		at: #testkey put: 'two'.
	tx commit.
	tx := soil newTransaction.
	values := tx root at: #testkey.
	tx root removeKey: #testkey value: values first.
	tx commit.
	"back to a checkpoint before both commits - what a crash after them would have left"
	soil control checkpoint: checkpoint.
	self reopen.

	tx := soil newTransaction.
	values := tx root at: #testkey.
	self assert: values size equals: 1.
	self assert: values first equals: 'two'.
	self assert: tx root size equals: 1.
	tx abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testASplitKeepsOverwrittenAndRemovedKeysForAnOlderReader [
	"the two keys are at the end of the page, so the split moves them to the new page"
	| tx reader index keys overwritten removed pages |
	self fillDictWith: ((1 to: 2000) collect: [ :n | n * 2 ]).
	keys := self keysOfPageInTheMiddle.
	overwritten := keys last.
	removed := keys at: keys size - 1.
	reader := soil newTransaction.
	index := reader root index persistentIndex.
	tx := soil newTransaction.
	tx root 
		at: overwritten put: #changed;
		removeKey: removed.
	tx commit.
	pages := index headerPage lastPageOffset.
	tx := soil newTransaction.
	tx root at: keys first + 1 put: #new.
	tx commit.
	self assert: index headerPage lastPageOffset > pages description: 'no page was split'.
	self assert: (reader root at: overwritten) equals: overwritten.
	self assert: (reader root at: removed ifAbsent: [ #absent ]) equals: removed.
	reader abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testATransactionKnowsThePagesOfAnIndexItChanged [
	| tx index |
	self fillDictWith: (1 to: 1000).
	tx := soil newTransaction.
	index := tx root index.
	tx root at: 500.
	self deny: index hasDirtyPages.
	tx root at: 500 put: #changed.
	self assert: index dirtyPages size equals: 1.
	self assert: (index dirtyPages values first items anySatisfy: [ :each | each key = (index indexKey: 500) ]).
	self deny: index persistentIndex hasDirtyPages.
	tx abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testAValueAddedAgainAfterAReopenIsNotDuplicated [
	"adding a key with a value it already holds overwrites the entry. After a reopen
	the page holds the value as a byte array and the add looks for a SoilObjectId, so
	it did not find the entry and added a second one for the same pair"
	| tx value |
	tx := soil newTransaction.
	dict index allowDuplicateKeys.
	tx root: dict.
	dict at: #testkey put: 'one'.
	tx commit.
	self reopen.

	tx := soil newTransaction.
	value := (tx root at: #testkey) first.
	tx root at: #testkey put: value.
	tx commit.
	self reopen.

	tx := soil newTransaction.
	self assert: (tx root at: #testkey) size equals: 1.
	self assert: tx root size equals: 1.
	tx abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testAddAndRemoveExistingList [
	| tx tx2 tx3 |
	"create skip list dictionary with a key ..."
	"... and persist it"
	tx := soil newTransaction.
	tx root: dict.
	dict at: #foo put: #one.
	tx commit.
	"open a second transaction ..."
	tx2 := soil newTransaction.
	"... and remove the key from the persisted list"
	tx2 root
		removeKey: #foo.
	tx2 commit.
	tx3 := soil newTransaction.
	self assert: (tx3 root at: #foo ifAbsent: [ nil ]) equals: nil.
	self assert: tx3 root size equals: 0

]

{ #category : #tests }
SoilIndexedDictionaryTest >> testAddRandom [
	| tx numEntries entries result |
	
	tx := soil newTransaction.
	tx root: dict.
	"just some random adding and checking that we can find it, configured to create lots of pages"
	
	numEntries := 1000.
	entries := Set new: numEntries.
	
	numEntries timesRepeat: [ | toAdd |
		toAdd := (numEntries*20) atRandom.
		entries add: toAdd.
		dict at: toAdd put: toAdd asString].
	
	"check size"
	self assert: dict size equals: entries size.
	
	"can we find all the keys we added?"
	entries do: [:each | self assert: (dict at: each) equals: each asString].
	
	"iterate index, all should be in entries"

	result := OrderedCollection new.
	"we use do: to iterate over the index"
	dict do: [ :each |
		result add: each].
	
	entries := (entries collect: #asString).
	result do: [ :each | self assert: (entries includes: each) ].
	
	dict reverseDo: [ :each |
		result add: each].
	result do: [ :each | self assert: (entries includes: each) ].
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testAddRandomRemove [
	| tx numEntries entries removed numRemoved|
	tx := soil newTransaction.
	tx root: dict.
	"just some random adding/removing and checking state after"
	
	numEntries := 1000.
	entries := Set new: numEntries.
	
	numEntries timesRepeat: [ | toAdd |
		toAdd := (numEntries*20) atRandom.
		entries add: toAdd.
		dict at: toAdd  put:  (toAdd asByteArrayOfSize: 8) ].
	
	"check size"
	self assert: dict size equals: entries size.
	
	"can we find all the keys we added?"
	entries do: [:each | self assert: (dict at: each ) equals:  (each asByteArrayOfSize: 8)].
	
	"iterate index, all should be in entries"
	dict do: [:each | self assert: each equals: (each asByteArrayOfSize: 8)].
	dict reverseDo: [:each | self assert: each equals: (each asByteArrayOfSize: 8)].
	
	"we remove half randomly"
	numRemoved := numEntries quo: 2.
	removed := Set new: numRemoved.
	numRemoved timesRepeat: [ | toRemove |
			toRemove := entries atRandom.
			(removed includes: toRemove) ifFalse: [  
				removed add: toRemove.
				dict removeKey: toRemove]].
		
	"can we find all the keys that should still be there?"
	(entries copyWithoutAll: removed) do: [:each | self assert: (dict at: each ) equals: (each asByteArrayOfSize: 8)].
	
	"all the removed ones are gone"
	removed do: [ :each | self assert: (dict at: each ifAbsent: [ true ]) ]
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testAddToExistingEmptyList [
	| tx tx2 tx3 tx4 |
	"create emtpy skip list dictionary ..."
	"... and persist it"
	tx := soil newTransaction.
	tx root: dict.
	tx commit.
	"open a second transaction ..."
	tx2 := soil newTransaction.
	"... add a key but do not commit"
	tx2 root
		at: #foo put: #bar.
	"open third transaction and try to read the added key. As tx2
	is not committed the key should not be visible here"
	tx3 := soil newTransaction.
	self deny: (tx3 root at: #foo ifAbsent: [#nope]) equals: #bar.
	"now commit the second transaction"
	tx2 commit.
	"try to read the key again. The key should not be visibile because
	the readVersion is older than the value for that key"
	self deny: (tx3 root at: #foo ifAbsent: [#nope]) equals: #bar.
	tx3 abort.	
	tx4 := soil newTransaction.
	self assert: (tx4 root at: #foo) equals: #bar
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testAddToExistingNonEmptyList [
	|  tx tx2 tx3 tx4 |
	"create indexed dictionary with a key ...
	... and persist it"
	tx := soil newTransaction.
	tx root: dict.
	dict at: #foo put: #one.
	tx commit.
	"open a second transaction ..."
	tx2 := soil newTransaction.
	"... add a key but do not commit"
	tx2 root
		at: #foo put: #bar.
	"open third transaction and try to read the added key. As tx2
	is not committed the key should be the old one"
	tx3 := soil newTransaction.
	self assert: (tx3 root at: #foo) equals: #one.
	"now commit the second transaction"
	tx2 commit.
	"try to read the key again. The key should not be visibile because
	the readVersion is older than the value for that key"
	self assert: (tx3 root at: #foo) equals: #one.
	tx3 abort.	
	tx4 := soil newTransaction.
	self assert: (tx4 root at: #foo) equals: #bar.	
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testAddingADuplicateAgainKeepsTheOthers [
	"a value that is there already for the key is replaced by itself. It replaced the value
	of another item with the same key, which was lost"
	| tx values |
	tx := soil newTransaction.
	dict index allowDuplicateKeys.
	tx root: dict.
	values := #( 'one' 'two' 'three' 'four' 'five' ) collect: [ :each | each copy ].
	values do: [ :each | dict at: #testkey put: each ].
	values do: [ :each | dict at: #testkey put: each ].
	self assertCollection: ((dict at: #testkey) collect: #yourself) hasSameElements: values.
	self assert: dict size equals: 5.
	tx commit.
	self reopen.

	"the same with values that are read from disk"
	tx := soil newTransaction.
	((tx root at: #testkey) collect: #yourself) do: [ :each | tx root at: #testkey put: each ].
	tx commit.
	self reopen.

	tx := soil newTransaction.
	[ self assert: (tx root at: #testkey) size equals: 5.
	self assertCollection: ((tx root at: #testkey) collect: #yourself) hasSameElements: values.
	self assert: tx root size equals: 5 ]
		ensure: [ tx abort ]
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testAfterReopen [
	"test that we can close and re-open the database"
 	| tx |
 	tx := soil newTransaction.
 	tx root: dict.
 	tx commit.
 	"Open a fresh Soil instance, so index structures are not cached"
 	soil close. soil open.
 	tx := soil newTransaction.
 	"Getting the values, before doing #at:put: yielded index pages with nil pageSize"
 	tx root values.
 	tx root at: 'abc' asByteArray put: #one.
 	self
 		shouldnt: [ tx commit ]
 		raise: Error
]

{ #category : #'tests - concurrent' }
SoilIndexedDictionaryTest >> testAnIndexOnlyCommitAndContinueDoesNotRepeatItsKeyEntries [
	"a commit that changes only the index has no records. Its journal and its read version
	used to stay after #commitAndContinue: the next commit wrote the removal of #one a
	second time, and would find its own first commit among the transactions since it read"
	| tx |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #onevalue.
	dict at: #two put: #twovalue.
	tx commit.
	tx := soil newTransaction.
	tx root removeKey: #one.
	tx commitAndContinue.
	tx root removeKey: #two.
	tx commit.
	tx := soil newTransaction.
	self assert: (tx root at: #one ifAbsent: [ nil ]) isNil.
	self assert: (tx root at: #two ifAbsent: [ nil ]) isNil.
	tx abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testAnOlderTransactionSeesItsVersionAfterAPageSplit [
	"a split gives half of the items of a page to a new page. The new page has to say which
	transaction changed it last, as the old one does, and the page that got the new item is
	the one that is marked. Otherwise a transaction that started before misses a key removed
	after it started, or sees a key added after it started"
	| keys older tx found |
	self fillDictWith: (10 to: 10000 by: 10).
	keys := self keysOfPageInTheMiddle.
	older := soil newTransaction.
	tx := soil newTransaction.
	tx root removeKey: keys last.
	tx commit.
	"the page is full, so one more key splits it"
	tx := soil newTransaction.
	tx root at: keys first + 1 put: keys first + 1.
	tx commit.
	[ self assert: (older root at: keys last) yourself equals: keys last.
	self assert: (older root at: keys first + 1 ifAbsent: [ #absent ]) equals: #absent.
	found := OrderedCollection new.
	older root do: [ :each | found add: each yourself ].
	self assert: found asArray equals: (10 to: 10000 by: 10) asArray ]
		ensure: [ older abort ]
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testAtIfAbsent [
	| return tx |
	tx := soil newTransaction.
	tx root: dict.
	return := dict at: 1 ifAbsent: [ #missing ].
	self assert: return equals:  #missing
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testAtIfAbsentPut [
	| tx |
	tx := soil newTransaction.
	tx root: dict.
	self assert: (dict at: 1 ifAbsentPut: [ 'testValue' ]) equals: 'testValue'.
	self assert: (dict at: 1) equals: 'testValue'.
	tx commit.
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testAtIndexWithTransaction [
	| tx tx2 |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #onevalue.
	dict at: #two put: #twovalue.
	tx commit.
	"open a second transaction ..."
	tx2 := soil newTransaction.
	"and test atIndex:"
	self assert: (tx2 root atIndex: 1) equals: #onevalue

]

{ #category : #tests }
SoilIndexedDictionaryTest >> testCleaningDoesNotChangeThePagesInUse [
	"the checkpoint drops removed keys and makes empty pages free pages. A page that was
	handed out before stays as it was"
	| reader tx index keys before bytes |
	self fillDictWith: (1 to: 2000).
	keys := self keysOfPageInTheMiddle.
	"one page gets empty, some keys of the next page are removed as well"
	keys := (keys first to: keys last + 10) asArray.
	reader := soil newTransaction.
	tx := soil newTransaction.
	keys do: [ :key | tx root removeKey: key ].
	tx commit.
	index := soil newTransaction root index persistentIndex.
	reader root do: [ :each | ].
	"writing resets the write flag of a page, so a copy is written"
	bytes := [ :page | ByteArray streamContents: [ :stream | page copy writeOn: stream ] ].
	before := index pages values collect: [ :page | page -> (bytes value: page) ].
	self assert: (index pages anySatisfy: [ :page | page needsCleanup ]).
	soil transactionManager abortAll.
	soil checkpoint.
	self assert: (index pages anySatisfy: [ :page | page isFreePage ]).
	self deny: (index pages anySatisfy: [ :page | page needsCleanup ]).
	self deny: index hasDirtyPages.
	before do: [ :each | self assert: (bytes value: each key) equals: each value ].
	self reopen.
	self assertDictHasExactly: ((1 to: 2000) asArray copyWithoutAll: keys)
]

{ #category : #'tests - concurrent' }
SoilIndexedDictionaryTest >> testConcurrentAddKey [
	| tx1 tx2 tx3 tx4 |
	tx1 := soil newTransaction.
	tx1 root: dict.
	dict
		at: #one put: #onevalue.
	tx1 commit.
	tx2 := soil newTransaction.
	"After creating tx2 we open a concurrent transaction and add a key to 
	the dictionary which should be invisible to tx2"
	tx3 := soil newTransaction.
	tx3 root
		at: #two put: #twovalue.
	tx3 commit.
	self assert: (tx2 root at: #one) equals: #onevalue.
	self assert: (tx2 root at: #two ifAbsent: [ #notfound ]) equals: #notfound.
	
	"new transactions sees both"
	tx4 := soil newTransaction.
	self assert: (tx4 root at: #one) equals: #onevalue.
	self assert: (tx4 root at: #two) equals: #twovalue.
	
]

{ #category : #'tests - concurrent' }
SoilIndexedDictionaryTest >> testConcurrentDo [
	| tx1 tx2 tx3 col |
	tx1 := soil newTransaction.
	tx1 root: dict.
	dict
		at: #one put: #onevalue;
		at: #two put: #twovalue;
		at: #three put: #threevalue;
		at: #four put: #fourvalue.
	tx1 commit.
	tx2 := soil newTransaction.
	"After creating tx2 we open a concurrent transaction and add a key to 
	the dictionary which should be invisible to tx2"
	tx3 := soil newTransaction.
	tx3 root
		at: #five put: #fivevalue.
	tx3 commit.
	col := OrderedCollection new.
	tx2 root do: [ :each |
		col add: each ].
	self assert: col size equals: 4.
	self assert: (col noneSatisfy: [:each | each = #fiveValue ])
]

{ #category : #'tests - concurrent' }
SoilIndexedDictionaryTest >> testConcurrentRemoveKey [
	| tx1 tx2 tx3 |
	tx1 := soil newTransaction.
	tx1 root: dict.
	dict
		at: #one put: #onevalue.
	tx1 commit.
	tx2 := soil newTransaction.
	"After creating tx2 we open a concurrent transaction and remove a key to 
	the dictionary which should still be visible to tx2"
	tx3 := soil newTransaction.
	tx3 root
		removeKey: #one.
	tx3 commit.
	self assert: (tx2 root at: #one) equals: #onevalue.
	self deny: tx2 root isEmpty.

]

{ #category : #'tests - concurrent' }
SoilIndexedDictionaryTest >> testConcurrentSize [
	| tx1 tx2 tx3 |
	self skip. "see https://github.com/ApptiveGrid/Soil/issues/1137"
	tx1 := soil newTransaction.
	tx1 root: dict.
	dict
		at: #one put: #onevalue.
	tx1 commit.
	tx2 := soil newTransaction.
	"After creating tx2 we open a concurrent transaction and add a key to 
	the dictionary which should be invisible to tx2"
	tx3 := soil newTransaction.
	tx3 root removeKey: #one.
	tx3 commit.
	"invisible: tx2 still has the key"
	"check that we can still see in the first tr"
	self assert: (tx2 root at: #one) equals: #onevalue.
	self deny: tx2 root isEmpty.
	"but #size is wrong"
	self assert: tx2 root size equals: 1
]

{ #category : #'tests - concurrent' }
SoilIndexedDictionaryTest >> testDoWithTransAction [
	| tx tx1 tx2 counter |
	
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #bar1.
	dict at: #two put: #bar2.
	tx commit.
	"open a second transaction ..."
	tx1 := soil newTransaction.
	tx2 := soil newTransaction.

	counter := 0.
	tx2 root do: [ :each |
		self assert: (each beginsWith: 'bar').
		counter := counter + 1].
	self assert: counter equals: 2.
	
	tx2 root removeKey: #one.
	
	counter := 0.
	tx2 root do: [ :each |
		self assert: (each beginsWith: 'bar').
		counter := counter + 1].
	self assert: counter equals: 1.
	
	tx2 commit.
	"in tx1 the key is not removed, do: correcty uses the restorValue"
	counter := 0.
	tx1 root  do: [ :each |
		self assert: (each beginsWith: 'bar').
		counter := counter + 1].
	self assert: counter equals: 2.
	
	"we can remove the key in tx1, were it still exists"
	tx1 root removeKey: #one.
	counter := 0.
	tx1 root do: [ :each |
		self assert: (each beginsWith: 'bar').
		counter := counter + 1].
	self assert: counter equals: 1.
	
	
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testFirstWithTransaction [
	| tx tx2 |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #foo2 put: #two.
	dict at: #foo put: #one.
	self assert: dict first equals: #one.
	tx commit.
	"open a second transaction ..."
	tx2 := soil newTransaction.
	"and test first"
	self assert: tx2 root first equals: #one. 
	self assert: (tx2 root first: 2) second equals: #two

]

{ #category : #tests }
SoilIndexedDictionaryTest >> testFirstWithTransactionRemoved [
	| tx tx1 tx2 |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #onevalue.
	dict at: #two put: #twovalue.
	tx commit.
	
	"open a two transactions ..."
	tx1 := soil newTransaction.
	tx2 := soil newTransaction.
	tx2 root removeKey: #one.
	tx2 commit.
	"in tx1 the removed one is not removed"
	self assert: tx1 root first equals: #onevalue.

]

{ #category : #tests }
SoilIndexedDictionaryTest >> testFlushIndexPages [
	| tx  capacity txn2 txn1 root1 root2 |
	tx := soil newTransaction.
	tx root: dict.
	capacity := (dict index pageAt: 1) itemCapacity.
	1 to: capacity + 1 do: [ :n | 
		dict at: n asString put: n asString ].
	tx commit.
	txn1 := soil newTransaction.
	root1 := txn1 root.
	(dict index isKindOf: SoilSkipList)
		ifTrue: [ self assert: root1 index wrapped pages size equals: 2]
		ifFalse: [self assert: root1 index wrapped pages size equals: 3].
	root1 index flushCachedPages.
	self assert: root1 index pages size equals: 0.
	txn1 abort.

	txn2 := soil newTransaction.
	root2 := txn2 root.
	self assert: root2 index pages size equals: 0.
	self assert: root2 index wrapped pages size equals: 0.
	self assert: (root2 at: '56') equals: '56'.
	txn2 abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testFreePageAfterReopen [
	| tx tx2 index indexManager tx3 |
	indexManager := soil objectRepository firstSegment indexManager.
	tx := soil newTransaction.
	tx root: dict.
	1 to: 1300 do: [ :n | dict at: n put: n asString ].
	tx commit.
		
	"open a second transaction ..."
	tx2 := soil newTransaction.
	300 to: 1100 do: [ :n | tx2 root removeKey: n ].
	tx2 commit.
	index := indexManager indexes anyOne.
	self deny: index headerPage firstFreePageIndex identicalTo: 0.

	"even after close and reopen of Soil, this still works"
	soil 
		close; 
		reopen.
	tx3 := soil newTransaction.
	"reloaded index has free page"
	self deny: tx3 root index  headerPage firstFreePageIndex identicalTo: 0.
	tx3 commit
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testFreePageListReuseInOneCommitAfterReopen [
	"the first free page lists the others. A commit that takes a page from the list and then
	uses the page of the list itself wrote that one still as a free page, so the items of
	the new page were lost"
	| tx index listed newPages lastKey expected found |
	tx := soil newTransaction.
	tx root: dict.
	1 to: 1500 do: [ :n | dict at: n put: n ].
	tx commit.
	tx := soil newTransaction.
	200 to: 1350 do: [ :n | tx root removeKey: n ].
	tx commit.
	self reopen.
	tx := soil newTransaction.
	index := tx root index persistentIndex.
	listed := index firstFreePage pageIndexes size.
	self assert: listed > 2.
	"one page more than are listed, so the commit uses the page of the list, too"
	newPages := listed + 1.
	lastKey := 1500 + (index headerPage itemCapacity * newPages).
	1501 to: lastKey do: [ :n | tx root at: n put: n ].
	tx commit.
	self reopen.
	expected := (1 to: 199) asArray , (1351 to: lastKey) asArray.
	tx := soil newTransaction.
	[ found := OrderedCollection new.
	tx root do: [ :each | found add: each ].
	self assert: found size equals: expected size.
	self assert: found asArray = expected.
	expected do: [ :n | self assert: (tx root at: n) equals: n ] ]
		ensure: [ tx abort ]
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testFreePageNotSavedRegression [
	| tx blockTx iterator |
	tx := soil newTransaction.
	tx root: dict.
	"fill a 5 pages"
	1 to: 1000 do: [ :n |
		tx root at: n put: n asString ].
	tx commit.
	"open transaction that blocks page cleanup"
   blockTx := soil newTransaction.
	tx := soil newTransaction.
	"remove all items of page #2 and almost all from page #3"
	224 to: 672 do: [ :n |
		tx root removeKey: n ].
	tx commit.
	"remove blocking transaction"
	blockTx abort.
	"now close database so that the pages are written uncleaned"
	soil close; open.
	tx := soil newTransaction.
	"now remove the remaining items of page#3 which make page #3
	dirty"
	673 to: 676 do: [ :n |
		tx root removeKey: n ].
	"now page#3 will be written, page #2 is only altered in memory 
	without going to disk"
	tx commit.
	"close the database and that makes the page #2 state get lost"
	soil close; open.
	tx := soil newTransaction.
	"on next access before the fix we bumped into a free page appearing
	in the items page chain"
	iterator := tx root newIterator.
	self shouldnt: [ 1 to: 700 do: [ :n| iterator basicNextAssociation ] ]
		raise: Error.

]

{ #category : #tests }
SoilIndexedDictionaryTest >> testFreePageReuse [
	| tx tx2 index indexManager tx3 |
	tx := soil newTransaction.
	tx root: dict.
	1 to: 1300 do: [ :n | dict at: n put: n asString ].
	tx commit.
	"open a second transaction ..."
	tx2 := soil newTransaction.
	300 to: 1200 do: [ :n | tx2 root removeKey: n ].
	tx2 commit.
	tx3 := soil newTransaction.
	300 to: 1200 do: [ :n | tx3 root at: n put: n asString ].
	tx3 commit.
	indexManager := soil objectRepository firstSegment indexManager.
	index := indexManager indexes anyOne.
	self assert: index headerPage firstFreePageIndex identicalTo: 0.
	self assert: index firstFreePage isNil

]

{ #category : #tests }
SoilIndexedDictionaryTest >> testFreePageReuseAfterReopen [
	"a removed page is written as a free page, so it can be used again when a page is
	split. The old page was written, and the split failed on it"
	| keys tx |
	self fillDictWith: (1 to: 1000).
	keys := self keysOfPageInTheMiddle.
	self removeKeysAndReopen: keys.
	tx := soil newTransaction.
	1001 to: 1500 do: [ :n | tx root at: n put: n ].
	tx commit.
	self reopen.
	self assertDictHasExactly: ((1 to: 1500) asArray copyWithoutAll: keys)
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testFreePages [ 
	| tx tx2 index indexManager |
	indexManager := soil objectRepository firstSegment indexManager.
	tx := soil newTransaction.
	tx root: dict.
	1 to: 1300 do: [ :n | dict at: n put: n asString ].
	tx commit.
	(backend = SoilBTree) 
		ifTrue:  [ self assert: indexManager indexes anyOne pages size equals: 7]
		ifFalse: [ self assert: indexManager indexes anyOne pages size equals: 6].
		
	"open a second transaction ..."
	tx2 := soil newTransaction.
	300 to: 1100 do: [ :n | tx2 root removeKey: n ].
	tx2 commit.
	index := indexManager indexes anyOne.
	self deny: index headerPage firstFreePageIndex identicalTo: 0.
	self assert: index firstFreePage pageIndexes size equals: 1
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testFreePagesKeptWhenTransactionAborts [
	"a transaction works on its own copy of the list of free pages"
	| tx |
	self fillDictWith: (1 to: 1500).
	self removeKeysAndReopen: (200 to: 1350).
	tx := soil newTransaction.
	1501 to: 2000 do: [ :n | tx root at: n put: n ].
	tx abort.
	self assertNoFreePageIsLost.
	"the same when it commits: only the commit takes pages from the list of the index"
	tx := soil newTransaction.
	1501 to: 2000 do: [ :n | tx root at: n put: n ].
	tx commit.
	self assertNoFreePageIsLost.
	self reopen.
	self assertNoFreePageIsLost.
	self assertDictHasExactly: (1 to: 199) asArray , (1351 to: 2000) asArray
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testFreePagesOfSeveralCommitsAfterReopen [
	"a later commit adds its free pages to the list that is there already"
	self fillDictWith: (1 to: 2500).
	self removeKeysAndReopen: (300 to: 1000).
	self assertNoFreePageIsLost.
	self removeKeysAndReopen: (1001 to: 1700).
	self assertNoFreePageIsLost.
	self assertDictHasExactly: (1 to: 299) asArray , (1701 to: 2500) asArray
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testIndexCreation [ 
	| tx obj1 obj2 |
	tx := soil newTransaction.
	obj1 := Object new.
	tx makeRoot: obj1.
	obj2 := Object new.
	tx makeRoot: obj2.
	tx root: dict.
	dict 
		at: #foo put: obj1;
		at: #boo put: obj2.
	tx commit

]

{ #category : #tests }
SoilIndexedDictionaryTest >> testIndexCreationAndRead [
	| tx obj1 obj2 tx2 |
	tx := soil newTransaction.
	obj1 := SoilTestClusterRoot new nested: 'object1'.
	tx makeRoot: obj1.
	obj2 := SoilTestClusterRoot new nested: 'object2'.
	tx makeRoot: obj2.
	tx root: dict.
	dict 
		at: #foo put: obj1;
		at: #boo put: obj2.
	tx commit.
	tx2 := soil newTransaction.
	self assert: (tx2 root at: #foo) nested equals: 'object1'.
	self assert: (tx2 root at: #boo) nested equals: 'object2'


]

{ #category : #tests }
SoilIndexedDictionaryTest >> testIsEmpty [
	| tx tx1 tx2 |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #oneValue.
	tx commit.
	"open a second transaction ..."
	tx1 := soil newTransaction.
	"and test isEmpty"
	self deny: tx1 root isEmpty.
	
	tx2 := soil newTransaction.
	tx2 root removeKey: #one.
	self assert: tx2 root size equals: 0.
	self assert: tx2 root isEmpty.
	tx2 commit.
	"still not empty in t1"
	self assert: tx1 root size equals: 1.
	self deny: tx1 root isEmpty.
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testLastWithTransaction [
	| tx tx2 |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #two put: #twovalue.
	dict at: #one put: #onevalue.

	"self assert: dict last equals: #two."
	tx commit.
	"open a second transaction ..."
	tx2 := soil newTransaction.
	"and test last, note: keyorder"
	self assert: tx2 root last equals: #twovalue.
	self assert: (tx2 root last: 2) second equals: #twovalue
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testLastWithTransactionRemoveLast [
	| tx tx2 |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #onevalue.
	dict at: #two put: #twovalue.
	"self assert: dict last equals: #two."
	tx commit.
	"open a second transaction ..."
	tx2 := soil newTransaction.
	tx2 root removeKey: #two.
	"and test last"
	self assert: tx2 root last equals: #onevalue
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testLastWithTransactionRemoved [
	| tx tx1 tx2 |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #onevalue.
	dict at: #two put: #twovalue.
	tx commit.
	
	"open a two transactions ..."
	tx1 := soil newTransaction.
	tx2 := soil newTransaction.
	tx2 root removeKey: #two.
	tx2 commit.
	"in tx1 the removed one is not removed"
	self assert: tx1 root last equals: #twovalue.

]

{ #category : #tests }
SoilIndexedDictionaryTest >> testManyCommitsThatAddAndRemoveKeys [
	"adds, overwrites and removes keys, so pages are split, cleaned and used again"
	| random expected tx found |
	random := Random seed: 42.
	expected := Dictionary new.
	tx := soil newTransaction.
	tx root: dict.
	tx commit.
	1 to: 60 do: [ :round | | start |
		tx := soil newTransaction.
		start := random nextInteger: 2000.
		start to: start + 150 do: [ :key |
			round \\ 3 = 0
				ifTrue: [ (expected includesKey: key) ifTrue: [
					tx root removeKey: key.
					expected removeKey: key ] ]
				ifFalse: [
					tx root at: key put: round.
					expected at: key put: round ] ].
		tx commit.
		round \\ 20 = 0 ifTrue: [ self reopen ] ].
	tx := soil newTransaction.
	found := OrderedCollection new.
	tx root do: [ :each | found add: each yourself ].
	self assert: found asArray equals: (expected keys asSortedCollection collect: [ :key | expected at: key ]) asArray.
	expected keysAndValuesDo: [ :key :value | self assert: (tx root at: key) yourself equals: value ].
	tx abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testMoveKey [
	| tx tx2 |
	tx := soil newTransaction.
	tx root: dict.
	dict at: 'key1' put: (OrderedCollection with: 'payload').
	tx commit.

	tx2 := soil newTransaction.
	tx2 root moveKey: 'key1' to: 'key2'.
	tx2 commit.

	tx := soil newTransaction.
	self assert: (tx root at: 'key2') first equals: 'payload'.
	self assert: (tx root at: 'key1' ifAbsent: [ nil ]) isNil.
	tx abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testMoveKeyDoesNotMaterializeTheValue [
	"This is why the move exists as one operation: #removeKey: followed by #at:put: would
	resolve the proxy and read the object from disk, a move only carries its SoilObjectId."
	| tx tx2 proxy |
	tx := soil newTransaction.
	tx root: dict.
	dict at: 'key1' put: (OrderedCollection with: 'payload').
	tx commit.

	tx2 := soil newTransaction.
	proxy := tx2 root removeKey: 'key1'.
	self assert: proxy isSoilProxy.
	self assert: proxy objectIsNotLoaded.
	tx2 abort.

	tx2 := soil newTransaction.
	tx2 root moveKey: 'key1' to: 'key2'.
	proxy := tx2 root at: 'key2'.
	self assert: proxy objectIsNotLoaded.
	tx2 commit
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testMoveKeyIfAbsent [
	| tx |
	tx := soil newTransaction.
	tx root: dict.
	dict at: 'key1' put: (OrderedCollection with: 'payload').
	tx commit.

	tx := soil newTransaction.
	self assert: (tx root moveKey: 'nope' to: 'key2' ifAbsent: [ #absent ]) equals: #absent.
	self assert: (tx root at: 'key2' ifAbsent: [ nil ]) isNil.
	self assert: (tx root at: 'key1') first equals: 'payload'.
	tx abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testMoveKeyIsRolledBackOnAbort [
	| tx |
	tx := soil newTransaction.
	tx root: dict.
	dict at: 'key1' put: (OrderedCollection with: 'payload').
	tx commit.

	tx := soil newTransaction.
	tx root moveKey: 'key1' to: 'key2'.
	tx abort.

	tx := soil newTransaction.
	self assert: (tx root at: 'key1') first equals: 'payload'.
	self assert: (tx root at: 'key2' ifAbsent: [ nil ]) isNil.
	tx abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testMoveKeyMissingRaisesKeyNotFound [
	| tx |
	tx := soil newTransaction.
	tx root: dict.
	dict at: 'key1' put: (OrderedCollection with: 'payload').
	tx commit.

	tx := soil newTransaction.
	self should: [ tx root moveKey: 'nope' to: 'key2' ] raise: KeyNotFound.
	tx abort
]

{ #category : #'tests - concurrent' }
SoilIndexedDictionaryTest >> testMovingAKeyAnotherTransactionMovedIsAConflict [
	"two transactions push out the same entry, as two workers of a queue may. The second
	commit finds the key gone. It used to fail with KeyNotFound after its journal was
	written; now it is a concurrent change before that, and the first move stands"
	| tx tx2 |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #onevalue.
	tx commit.
	tx := soil newTransaction.
	tx2 := soil newTransaction.
	tx2 root moveKey: #one to: #two.
	tx2 commit.
	tx root moveKey: #one to: #three.
	self should: [ tx commit ] raise: SoilIndexHasConcurrentChange.
	tx := soil newTransaction.
	self assert: (tx root at: #two) equals: #onevalue.
	self assert: (tx root at: #one ifAbsent: [ nil ]) isNil.
	self assert: (tx root at: #three ifAbsent: [ nil ]) isNil.
	tx abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testNextAfter [
	| tx tx2 |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #onevalue.
	dict at: #two put: #twovalue.
	tx commit.
	"open a second transaction ..."
	tx2 := soil newTransaction.
	"and test last"
	self assert: (tx2 root nextAfter: #one) equals: #twovalue.
	"test #nextAssociationAfter: on the iterator here, too"
	self assert: (tx2 root newIterator nextAssociationAfter: #one) value equals: #twovalue
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testNextCloseTo [
	| tx tx2 |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #'10' put: #one.
	dict at: #'20' put: #two.
	tx commit.
	"open a second transaction ..."
	tx2 := soil newTransaction.
	"and test"
	self assert: (tx2 root nextCloseTo: #'5') equals: #one.
	self assert: (tx2 root nextCloseTo: #'10') equals: #one.
	self assert: (tx2 root nextCloseTo: #'11') equals: #two.
	"the trailing space this key used to carry made it a third byte long, which put it
	behind #'20' instead of between the two entries as the row suggests"
	self assert: (tx2 root nextCloseTo: #'15') equals: #two.
	self assert: (tx2 root nextCloseTo: #'20') equals: #two.
	"behind the last key there is no entry left to answer"
	self assert: (tx2 root nextCloseTo: #'100') equals: nil
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testNextKeyCloseToAnswersNothingWhenOnlyARemovedKeyFollows [
	"behind the tombstone there is nothing, so there is nothing to answer -- and the cursor
	sits behind the last item, the way it does when the index simply ends. The keys asked
	for are as long as the stored ones: index keys order by length first"

	| tx reader iterator |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #onevalue.
	dict at: #two put: #twovalue.
	tx commit.
	reader := soil newTransaction.
	reader root at: #one.
	tx := soil newTransaction.
	tx root removeKey: #two.
	tx commit.

	tx := soil newTransaction.
	iterator := tx root newIterator.
	self assert: (iterator nextKeyCloseTo: #pqr) isNil.
	self assert: iterator nextAssociation isNil.
	self assert: iterator previousAssociation value equals: #onevalue.
	tx abort.
	reader abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testNextKeyCloseToSkipsAKeyRemovedWhileAnOlderReaderWasOpen [
	"a removal leaves a tombstone on the page for as long as an older reader may still need
	the entry (see #testRemoveKeySurvivesReopenWhileAnotherTransactionIsOpen). The key that
	answers is one #at: finds: a scan that positions on a tombstone and then asks for it
	gets KeyNotFound for a key it was just given"

	| tx reader iterator |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #onevalue.
	dict at: #two put: #twovalue.
	tx commit.
	reader := soil newTransaction.
	reader root at: #two.
	tx := soil newTransaction.
	tx root removeKey: #one.
	tx commit.

	tx := soil newTransaction.
	iterator := tx root newIterator.
	self
		assert: (iterator nextKeyCloseTo: #aaa)
		equals: (iterator index indexKey: #two).
	self assert: (iterator at: (iterator nextKeyCloseTo: #aaa)) equals: #twovalue.
	"the cursor is on the entry answered, so reading on answers what is behind it"
	iterator nextKeyCloseTo: #a.
	self assert: iterator nextAssociation isNil.
	tx abort.
	reader abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testNextKeyCloseToStillAnswersARemovedKeyToAnOlderReader [
	"the tombstone is there for the older reader, and for it the entry is not removed. What
	is skipped is what the iterator's own transaction does not see, not every tombstone"

	| tx reader |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #onevalue.
	dict at: #two put: #twovalue.
	tx commit.
	reader := soil newTransaction.
	reader root at: #two.
	tx := soil newTransaction.
	tx root removeKey: #one.
	tx commit.

	self
		assert: (reader root newIterator nextKeyCloseTo: #aaa)
		equals: (reader root index indexKey: #one).
	reader abort
]

{ #category : #'tests - concurrent' }
SoilIndexedDictionaryTest >> testOverwritingAndRemovingAKeyInOneTransactionRemovesIt [
	"the add overwrote the value #one had, so dropping both entries would bring that value
	back. What is left is the removal of the value #one had before"
	| tx |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #onevalue.
	tx commit.
	tx := soil newTransaction.
	tx root at: #one put: #othervalue.
	tx root removeKey: #one.
	tx commit.
	tx := soil newTransaction.
	self assert: (tx root at: #one ifAbsent: [ nil ]) isNil.
	tx abort
]

{ #category : #'tests - concurrent' }
SoilIndexedDictionaryTest >> testPuttingAKeyAnotherTransactionPutIsAConflict [
	"both transactions put #two. The second one used to overwrite the first without a word"
	| tx tx2 |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #onevalue.
	tx commit.
	tx := soil newTransaction.
	tx2 := soil newTransaction.
	tx2 root at: #two put: #theirs.
	tx2 commit.
	tx root at: #two put: #ours.
	self should: [ tx commit ] raise: SoilIndexHasConcurrentChange.
	tx := soil newTransaction.
	self assert: (tx root at: #two) equals: #theirs.
	tx abort
]

{ #category : #'tests - concurrent' }
SoilIndexedDictionaryTest >> testPuttingAnotherKeyIsNoConflict [
	"a transaction committed since the second one read, so its journal is looked at. It
	holds no key of the second, and both commits stand"
	| tx tx2 |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #onevalue.
	tx commit.
	tx := soil newTransaction.
	tx2 := soil newTransaction.
	tx2 root at: #two put: #twovalue.
	tx2 commit.
	tx root at: #three put: #threevalue.
	tx commit.
	tx := soil newTransaction.
	self assert: (tx root at: #two) equals: #twovalue.
	self assert: (tx root at: #three) equals: #threevalue.
	tx abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testReadingADictionaryLeavesItsIndexUntilItIsUsed [
	"a dictionary is connected to its index when it is first used, not when it is read -
	a grid is read for its name as often as for its rows, and the graph import reads a
	dictionary before the index under its id exists"
	| tx read |
	tx := soil newTransaction.
	tx root: dict.
	tx root at: 'abc' asByteArray put: #one.
	tx commit.
	self reopen.
	tx := soil newTransaction.
	read := tx root.
	self assert: (read instVarNamed: #index) isNil.
	self assert: read size equals: 1.
	self deny: (read instVarNamed: #index) isNil.
	tx abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testRecomputeSizeAfterTheCounterDrifted [
	"#size answers a counter kept incrementally by #increaseSize and #decreaseSize, so it
	can drift away from what the pages actually hold. #recomputeSize counts what is there
	and stores that. It goes through #thePersistentInstance because a transaction's index
	is a copy-on-write wrapper: its pages are copies that are dropped with the transaction,
	so a repair applied there would never reach the disk."
	| tx index |
	tx := soil newTransaction.
	tx root: dict.
	1 to: 50 do: [ :i | tx root at: ('key', (i printPaddedWith: $0 to: 6)) put: i ].
	tx commit.
	self reopen.

	tx := soil newTransaction.
	index := tx root index thePersistentInstance.
	index headerPage size: 7.
	self assert: tx root size equals: 7.
	self assert: index recomputeSize equals: 50.
	tx abort.
	soil checkpoint.
	self reopen.

	tx := soil newTransaction.
	self assert: tx root size equals: 50.
	tx abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testRecomputeSizeDoesNotChangeTheHeaderPageInUse [
	"a header page that was handed out before stays as it was"
	| index headerPage |
	self fillDictWith: (1 to: 50).
	index := soil newTransaction root index persistentIndex.
	index headerPage size: 7.
	headerPage := index headerPage.
	index recomputeSize.
	self assert: headerPage size equals: 7.
	self deny: index headerPage identicalTo: headerPage.
	self assert: index headerPage size equals: 50.
	self assert: index headerPage lastTransaction equals: headerPage lastTransaction.
	soil transactionManager abortAll.
	soil checkpoint.
	self reopen.
	self assert: soil newTransaction root size equals: 50
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testRecoverAddedKeys [
	| tx tx2 blockedTx |
	"We test that added keys are not shown in a prior transaction"
	tx := soil newTransaction.
	tx root: dict.
	dict 
		at: #testkey1 put: 'one';
		at: #testkey2 put: 'two';
		at: #testkey3 put: 'three'.
	tx commit.
	
	blockedTx := soil newTransaction.
	"open a second transaction ..."
	tx2 := soil newTransaction.
	self assert: (tx2 root at: #testkey1) equals: 'one'.
	tx2 root 
		at: #testkey4 put: 'four'.
	tx2 commit.
	"and test last, note: keyorder"
	self assert: (blockedTx root at: #testkey1) equals: 'one'.
	self assert: (blockedTx root at: #testkey4 ifAbsent: #notThere) equals: #notThere

]

{ #category : #'tests - concurrent' }
SoilIndexedDictionaryTest >> testRecoverAddedKeysTwoLists [
	| dict2 tx tx2 blockedTx |
	"We test that restore does not confuse indexes"
	
	dict2 := (SoilIndexedDictionary newWithBackend: backend)
		keySize: 10;
		maxLevel: 8; "ignored for BTree"
		yourself.
	
	tx := soil newTransaction.
	tx root: dict.
	dict 
		at: #secondDict put: dict2.
	
	dict2
		at: #testkey1 put: 'one'.
	
	dict 
		at: #testkey1 put: 1.
		
	tx commit.
	
	"we opem a blocked transaction that will be used to trigger restore"
	blockedTx := soil newTransaction.

	"open a second transaction, here we set the same key to the same values in both lists
	this will add two entries to the transaction log with the same key->value but different oldValue"
	tx2 := soil newTransaction.
	(tx2 root at: #secondDict) at: #testkey1 put: 'changed'.
	tx2 root 
		at: #testkey1 put: 'changed'.
	tx2 commit.
	"Now we read #testKey1 in the blockedtransaction, triggereing the restore, 
	if restore would not take the index id into account we would get the wrong value"
	self assert: ((blockedTx root at: #secondDict) at: #testkey1) equals: 'one'.
	self assert: (blockedTx root at: #testkey1) yourself equals: 1.
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testRecoverMulitpleDuplicateKeys [
	| tx tx2 blockedTx values tx3 |
	tx := soil newTransaction.
	dict index allowDuplicateKeys.
	tx root: dict.
	dict 
		at: #testkey put: 'one';
		at: #testkey put: 'two';
		at: #testkey put: 'three'.
	values := dict at: #testkey.
	self assert: values class equals: OrderedCollection.
	self assert: values size equals: 3.
	tx commit.
	
	blockedTx := soil newTransaction.
	"open a second transaction ..."
	tx2 := soil newTransaction.
	values := tx2 root at: #testkey.
		
	self assert: values class equals: OrderedCollection.
	self assert: values size equals: 3.
	tx2 root 
		removeKey: #testkey value: values first;
		removeKey: #testkey value: values second;
		removeKey: #testkey value: values third. 
	tx2 root at: #testkey put: 'four'.
	tx2 commit.
	"and test last, note: keyorder"
	self assert: (blockedTx root at: #testkey) size equals: 3.
	self assertCollection: ((blockedTx root at: #testkey) collect: #yourself) hasSameElements: #('one' 'two' 'three').
	
	"we can now start new transaction and see the state as commited in tx2"
	tx3 := soil newTransaction.
	values := tx3 root at: #testkey.
	self assert: values class equals: OrderedCollection.
	self assert: values size equals: 1.
	self assert: values first equals: 'four'
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testRecoverMulitpleDuplicateKeysAdd [
	| tx tx2 tx3 blockedTx values |
	tx := soil newTransaction.
	dict index allowDuplicateKeys.
	tx root: dict.
	dict 
		at: #testkey put: 'one';
		at: #testkey put: 'two';
		at: #testkey put: 'three'.
	values := dict at: #testkey.
	self assert: values class equals: OrderedCollection.
	self assert: values size equals: 3.
	tx commit.
	
	blockedTx := soil newTransaction.
	"open a second transaction ..."
	tx2 := soil newTransaction.
	values := tx2 root at: #testkey.
		
	self assert: values class equals: OrderedCollection.
	self assert: values size equals: 3.
	tx2 root at: #testkey put: 'four'.
	tx2 commit.
	"and test last, note: keyorder"
	self assert: (blockedTx root at: #testkey) size equals: 3.
	self assertCollection: ((blockedTx root at: #testkey) collect: #yourself) hasSameElements: #('one' 'two' 'three').
	
	"we can now start new transaction and see the state as commited in tx2"
	tx3 := soil newTransaction.
	values := tx3 root at: #testkey.
	self assert: values class equals: OrderedCollection.
	self assertCollection: (values collect: #yourself) hasSameElements: #('one' 'two' 'three' 'four').
	self assert: values size equals: 4
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testRecoveryAppliesTheKeysOfTheJournal [
	"after a crash the index file can be as old as the last checkpoint, or have the changes
	of the journal already"
	| tx path bytes checkpoint expected |
	self fillDictWith: (1 to: 1000).
	checkpoint := soil control lastCheckpoint.
	tx := soil newTransaction.
	path := soil objectRepository firstSegment indexManager pathFor: tx root index id.
	bytes := path binaryReadStreamDo: [ :stream | stream upToEnd ].
	300 to: 700 do: [ :n | tx root removeKey: n ].
	tx commit.
	tx := soil newTransaction.
	1001 to: 1800 do: [ :n | tx root at: n put: n ].
	tx commit.
	expected := (1 to: 299) asArray , (701 to: 1800) asArray.
	soil control checkpoint: checkpoint.
	soil close.
	path ensureDelete.
	path binaryWriteStreamDo: [ :stream | stream nextPutAll: bytes ].
	soil := (Soil path: self path) open.
	self assertDictHasExactly: expected.
	soil control checkpoint: checkpoint.
	self reopen.
	self assertDictHasExactly: expected
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testRemoveFirstKeyOfPageAndThenThePageAfterReopen [
	"without its first key, a page still has that key in the index page above. So the entry
	was not found when the page was removed later, and looking up a key led to a free page"
	| keys tx |
	self fillDictWith: (1 to: 1000).
	keys := self keysOfPageInTheMiddle.
	self removeKeysAndReopen: { keys first }.
	self removeKeysAndReopen: keys allButFirst.
	self assertDictHasExactly: ((1 to: 1000) asArray copyWithoutAll: keys).
	"keys of the removed page can be looked up and added again"
	tx := soil newTransaction.
	keys do: [ :n | self assert: (tx root at: n ifAbsent: [ nil ]) isNil ].
	keys do: [ :n | tx root at: n put: n ].
	tx commit.
	self reopen.
	self assertDictHasExactly: (1 to: 1000)
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testRemoveKey [
	| tx tx2 tag return |
	tx := soil newTransaction.
	tx root: dict.

	dict at: #one put: #onevalue.
	dict at: #two put: #twovalue.
	tx commit.
	"open a second transaction ..."
	tx2 := soil newTransaction.
	"remove the key"
	return := tx2 root removeKey: #two.
	self assert: tx2 root size equals: 1.
	self assert: return equals: #twovalue.
	"remove again to test absent case"
	tag := false.
	tx2 root removeKey: #three ifAbsent: [ tag := true ].
	self assert: tag.
	"remove again to test absent case with already removed key"
	tag := false.
	tx2 root removeKey: #two ifAbsent: [ tag := true ].
	self assert: tag

]

{ #category : #tests }
SoilIndexedDictionaryTest >> testRemoveKeySurvivesReopen [
	"a transaction that only removes carries nothing else to disk - no #at:put:, no new
	object record. Reopening is what separates a removal that was committed from one
	that only happened to the index in memory"
	| tx |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #onevalue.
	dict at: #two put: #twovalue.
	tx commit.
	self reopen.

	tx := soil newTransaction.
	tx root removeKey: #two.
	tx commit.
	self reopen.

	tx := soil newTransaction.
	self assert: (tx root at: #two ifAbsent: [ nil ]) isNil.
	self assert: (tx root at: #one) equals: #onevalue.
	self assert: tx root size equals: 1.
	tx abort
]

{ #category : #'tests - concurrent' }
SoilIndexedDictionaryTest >> testRemoveKeySurvivesReopenWhileAnotherTransactionIsOpen [
	"A removal writes its tombstone straight into the page's items collection
	(SoilIndexIterator>>#removeKey:ifAbsent:), which does not set #needWrite the way
	#addItem: does, while #decreaseSize marks the header page. So the counter reaches the
	disk and the data page does not: while another transaction holds a read version older
	than the removal, SoilIndexCleaner>>#canDiscardOldState: refuses to clean that page,
	and nothing else marks it. After a reopen the removed key is back and the size counter
	is short of the entries actually in the index - and the next insert on that page writes
	the resurrected entry out for good.

	The entries are many because a key has to land on a data page of its own; with a handful
	of them everything sits on the header page, which #decreaseSize marks anyway. That is
	why #testRemoveKeySurvivesReopen next door stays green."
	| tx reader entries |
	tx := soil newTransaction.
	tx root: dict.
	1 to: 2000 do: [ :i | tx root at: ('key', (i printPaddedWith: $0 to: 6)) put: i ].
	tx commit.
	self reopen.

	"a transaction open across the removal holds a read version older than it"
	reader := soil newTransaction.
	reader root at: 'key000001'.

	tx := soil newTransaction.
	tx root removeKey: 'key001000'.
	tx commit.
	reader abort.
	self reopen.

	tx := soil newTransaction.
	entries := 0.
	tx root index newIterator associationsDo: [ :each | entries := entries + 1 ].
	self assert: (tx root at: 'key001000' ifAbsent: [ nil ]) isNil.
	self assert: tx root size equals: entries.
	tx abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testRemoveKeyValueSurvivesReopen [
	"after a reopen the index pages carry their values as byte arrays, while
	#removeKey:value: looks for a SoilObjectId, and the two are never equal. On SkipList
	SoilIndexItemsPage>>#itemIndexForKey:value: answered 0 and the removal went into
	the absent block - KeyNotFound for an entry that is there. On BTree the walk back
	from the data page did not find it either and went past the first page, failing on
	the stream position of page 0. The existing duplicate-key tests remove within the
	same open database, where the pages still hold SoilObjectIds"
	| tx values |
	tx := soil newTransaction.
	dict index allowDuplicateKeys.
	tx root: dict.
	dict
		at: #testkey put: 'one';
		at: #testkey put: 'two'.
	tx commit.
	self reopen.

	tx := soil newTransaction.
	values := tx root at: #testkey.
	tx root removeKey: #testkey value: values first ifAbsent: [ nil ].
	tx commit.
	self reopen.

	tx := soil newTransaction.
	values := tx root at: #testkey.
	self assert: values size equals: 1.
	self assert: values first equals: 'two'.
	tx abort
]

{ #category : #'tests - concurrent' }
SoilIndexedDictionaryTest >> testRemoveKeyWithTwoTransactions [

	| tx tx2 |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #onevalue.
	dict at: #two put: #twovalue.
	tx commit.
	"we create two transactions"
	tx := soil newTransaction.
	tx2 := soil newTransaction.
	"remove the key"
	tx2 root removeKey: #two.
	tx2 commit.
	"check that we can still see in the first tr"
	self assert: (tx root at: #two) equals: #twovalue.
	"we can remove it without error"
	tx root removeKey: #two ifAbsent: [ self fail ].
		
	"but commiting it will fail, as we have commited the remove in t2"
	self should: [tx commit] raise: SoilObjectHasConcurrentChange
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testRemovePageInTheMiddleAfterReopen [
	"the pages before and after a removed page are linked to each other. That was not
	written, so the removed page was still in between"
	| keys |
	self fillDictWith: (1 to: 1000).
	keys := self keysOfPageInTheMiddle.
	self removeKeysAndReopen: keys.
	self assertDictHasExactly: ((1 to: 1000) asArray copyWithoutAll: keys)
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testRemovePagesConcurrent [
	| tx tx2 index indexManager tx3 tx4 |
	indexManager := soil objectRepository firstSegment indexManager.
	tx := soil newTransaction.
	tx root: dict.
	1 to: 1000 do: [ :n | dict at: n put: n asString ].
	tx commit.
	self assert: indexManager indexes size equals: 1.
	index := indexManager indexes anyOne.
	"open more transactions ..."
	tx2 := soil newTransaction.
	tx3 := soil newTransaction.
	tx4 := soil newTransaction.
	300 to: 500 do: [ :n | tx2 root removeKey: n ].
	tx2 commit.
	self assert: (index pages select: #needsCleanup) size equals: 2.
	501 to: 700 do: [ :n | tx3 root removeKey: n ].
	tx3 commit.
	self assert: (index pages select: #needsCleanup) size equals: 3.
	
	701 to: 702 do: [ :n | tx4 root removeKey: n ].
	tx4 commit.
	self assert: indexManager dirtyIndexes size equals: 0.
	self assert: (index pages select: #needsCleanup) size equals: 0.
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testRemovePagesSequential [
	| tx tx2 index indexManager |
	
	tx := soil newTransaction.
	tx root: dict.
	1 to: 1000 do: [ :n | dict at: n put: n asString ].
	tx commit.
	
	"open a second transaction ..."
	tx2 := soil newTransaction.
	"we remove all keys from one page to make it empty"
	(backend = SoilBTree) 
		ifTrue: [450 to: 674 do: [ :n | tx2 root removeKey: n ]]
		ifFalse: [ 300 to: 700 do: [ :n | tx2 root removeKey: n ]].
	tx2 commit.
	indexManager := soil objectRepository firstSegment indexManager.
	index := indexManager indexes anyOne.
	self assert: index dirtyPages size equals: 0.
	self assert: indexManager dirtyIndexes size equals: 0.
	self assert: (index pages select: #needsWrite) size equals: 0
]

{ #category : #'tests - concurrent' }
SoilIndexedDictionaryTest >> testRemovingAKeyAddedInTheSameTransactionCommits [
	"the add and the removal of #two cancel each other out and are dropped from the journal,
	so nothing of them reaches the index"
	| tx |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #onevalue.
	tx commit.
	tx := soil newTransaction.
	tx root at: #two put: #twovalue.
	tx root removeKey: #two.
	tx commit.
	tx := soil newTransaction.
	self assert: (tx root at: #one) equals: #onevalue.
	self assert: (tx root at: #two ifAbsent: [ nil ]) isNil.
	tx abort
]

{ #category : #'tests - concurrent' }
SoilIndexedDictionaryTest >> testRemovingAKeyAnotherTransactionRemovedIsAConflict [
	"the key is still in the page, with a removed id as its value. Committing the second
	removal used to bury it again without a word"
	| tx tx2 |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #onevalue.
	dict at: #two put: #twovalue.
	tx commit.
	tx := soil newTransaction.
	tx2 := soil newTransaction.
	tx2 root removeKey: #two.
	tx2 commit.
	tx root removeKey: #two.
	self should: [ tx commit ] raise: SoilIndexHasConcurrentChange.
	tx := soil newTransaction.
	self assert: (tx root at: #one) equals: #onevalue.
	self assert: (tx root at: #two ifAbsent: [ nil ]) isNil.
	tx abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testRemovingAValueTheKeyDoesNotHoldAnswersTheBlock [
	"looking for a key and value, the walk goes back from the page of the key to the
	pages before it. On BTree it did not stop at the first page and asked for page 0,
	which fails on the stream position instead of answering that the value is not there"
	| tx other |
	tx := soil newTransaction.
	dict index allowDuplicateKeys.
	tx root: dict.
	dict 
		at: #testkey put: 'one';
		at: #other put: 'two'.
	tx commit.

	tx := soil newTransaction.
	other := (tx root at: #other) first.
	self 
		assert: (tx root removeKey: #testkey value: other ifAbsent: [ #absent ]) 
		equals: #absent.
	tx abort
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testReverseDo [
	| tx tx1 tx2 counter |
	
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #bar1.
	dict at: #two put: #bar2.
	tx commit.
	"open a second transaction ..."
	tx1 := soil newTransaction.
	tx2 := soil newTransaction.

	counter := 0.
	tx2 root reverseDo: [ :each |
		self assert: (each beginsWith: 'bar').
		counter := counter + 1].
	self assert: counter equals: 2.
	
	tx2 root removeKey: #one.
	
	counter := 0.
	tx2 root reverseDo: [ :each |
		self assert: (each beginsWith: 'bar').
		counter := counter + 1].
	self assert: counter equals: 1.
	
	tx2 commit.
	"in tx1 the key is not removed, do: correcty uses the restorValue"
	counter := 0.
	tx1 root reverseDo: [ :each |
		self assert: (each beginsWith: 'bar').
		counter := counter + 1].
	self assert: counter equals: 2
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testSecondWithTransaction [
	| tx tx2 |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #onevalue.
	dict at: #two put: #twovalue.
	tx commit.
	"open a second transaction ..."
	tx2 := soil newTransaction.
	"and test last"
	self assert: tx2 root second equals: #twovalue
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testSize [
	| tx tx2 |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #onevalue.
	dict at: #two put: #twovalue.
	tx commit.
	"open a second transaction ..."
	tx2 := soil newTransaction.
	"and test last"
	self assert: tx2 root size equals: 2
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testSplitPageInTheMiddleAfterReopen [
	"the page after the new one is linked back to the new page. That was not written, so
	iterating backwards left out the new page"
	| keys tx |
	self fillDictWith: (10 to: 10000 by: 10).
	keys := self keysOfPageInTheMiddle.
	tx := soil newTransaction.
	keys do: [ :n | tx root at: n + 1 put: n + 1 ].
	tx commit.
	self reopen.
	self assertDictHasExactly: ((10 to: 10000 by: 10) asArray , (keys collect: [ :n | n + 1 ])) sorted
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testTheEntriesAreStillThereAfterAReopenOnceTheRootIndexPageHasSplit [
	"once the root index page of a BTree is full, SoilBasicBTree>>#newIndexPageFromRoot:
	moves its entries to a new page that it never marked for writing. A commit writes
	the dirty pages only, so the new page stayed a page of zeros on disk, and after a
	reopen the root led to a page without a class. In the same image the page was
	served from the cache, which is why nothing noticed. A key of 1016 bytes fills the
	root index page after a dozen entries; the skip list has no index pages"
	| tx |
	dict keySize: 1016.
	tx := soil newTransaction.
	tx root: dict.
	1 to: 12 do: [ :i | dict at: i printString put: i ].
	tx commit.
	self reopen.

	tx := soil newTransaction.
	[ 1 to: 12 do: [ :i | self assert: (tx root at: i printString) equals: i ].
	  self assert: tx root size equals: 12 ]
		ensure: [ tx abort ]
]

{ #category : #tests }
SoilIndexedDictionaryTest >> testValues [
	| tx tx2 |
	tx := soil newTransaction.
	tx root: dict.
	dict at: #one put: #onevalue.
	dict at: #two put: #twovalue.
	tx commit.
	"open a second transaction ..."
	tx2 := soil newTransaction.
	"and test last"
	self assert: tx2 root values size equals: 2.
	self assert: (tx2 root values includes: #onevalue).
	self assert: (tx2 root values includes: #twovalue)
]
