"
Tests for a SoilDerivedIndex that is multi key: its selector answers a collection of values and the element has an
entry for each of them, see SoilIndexedCollection. The elements are SoilTaggedItem, the index is on #tags.
"
Class {
	#name : #SoilIndexedCollectionMultiKeyTest,
	#superclass : #TestCase,
	#instVars : [
		'soil',
		'targetSoil'
	],
	#category : #'Soil-Core-Tests-Index'
}

{ #category : #helpers }
SoilIndexedCollectionMultiKeyTest >> committedItems: someRows [
	"the rows are { id. tags }"
	| tx |
	tx := soil newTransaction.
	tx root: self newCollection.
	someRows do: [ :each | tx root add: (self item: each) ].
	tx commit
]

{ #category : #helpers }
SoilIndexedCollectionMultiKeyTest >> entriesOf: aTransaction for: anIndex [
	"the entries the transaction wrote to the index: #added and #removed, with their key"
	^ aTransaction journal entries select: [ :each |
		(each isKindOf: SoilIndexJournalEntry) and: [ each id = anIndex id ] ]
]

{ #category : #helpers }
SoilIndexedCollectionMultiKeyTest >> exportedBytesOf: aTransaction [
	^ ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: aTransaction;
			addObject: aTransaction root;
			stream: stream;
			yourself) export ]
]

{ #category : #helpers }
SoilIndexedCollectionMultiKeyTest >> hitsOf: aQuery [
	"the id and the value of the property of every hit, in the order of the query"
	| iterator hits |
	iterator := aQuery iterator.
	hits := OrderedCollection new.
	[ iterator atEnd ] whileFalse: [ | item |
		item := iterator next.
		hits add: item id -> iterator position attribute ].
	^ hits asArray
]

{ #category : #helpers }
SoilIndexedCollectionMultiKeyTest >> idsFound: aValue in: aTransaction [
	^ (((aTransaction root indexFor: #tags) find: aValue) collect: [ :each | each id ]) asArray
]

{ #category : #helpers }
SoilIndexedCollectionMultiKeyTest >> item: aRow [
	^ SoilTaggedItem id: aRow first tags: aRow second
]

{ #category : #helpers }
SoilIndexedCollectionMultiKeyTest >> itemIn: aTransaction id: anId [
	^ aTransaction root values detect: [ :each | each id = anId ]
]

{ #category : #helpers }
SoilIndexedCollectionMultiKeyTest >> newCollection [
	^ SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		addIndex: (SoilDerivedIndex multiKeySelector: #tags keySize: 24);
		yourself
]

{ #category : #helpers }
SoilIndexedCollectionMultiKeyTest >> queryOn: aCollection [
	"a query on the tags, declared as a property with several values, so that it reads the same with and without index"
	^ aCollection query
		property: #tags;
		beMultiKey;
		yourself
]

{ #category : #running }
SoilIndexedCollectionMultiKeyTest >> setUp [
	super setUp.
	(Soil path: 'soil-tests-target') destroy.
	soil := Soil path: 'soil-tests'.
	soil
		destroy;
		initializeFilesystem
]

{ #category : #running }
SoilIndexedCollectionMultiKeyTest >> tearDown [
	soil ifNotNil: [ soil close ].
	targetSoil ifNotNil: [
		targetSoil
			close;
			destroy ].
	super tearDown
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testACollectionAndItsIndexThatAreNewInTheTransactionTakeUpdatesAfterACommitAndContinue [
	| tx tx2 item |
	tx := soil newTransaction.
	tx root: self newCollection.
	item := self item: { 'p1'. #( 'a' 'b' ) }.
	tx root add: item.
	tx root add: (self item: { 'p2'. #( 'b' ) }).
	tx commitAndContinue.
	"the index was new in this transaction and is the one the commit wrote: the next changes go on it"
	item tags: #( 'b' 'c' ).
	tx root update: item.
	tx root add: (self item: { 'p3'. #( 'a' ) }).
	self assert: (self idsFound: 'a' in: tx) equals: #( 'p3' ).
	self assert: (self idsFound: 'b' in: tx) equals: #( 'p1' 'p2' ).
	self assert: (self idsFound: 'c' in: tx) equals: #( 'p1' ).
	tx commit.

	tx2 := soil newTransaction.
	self assert: (tx2 root indexFor: #tags) query count equals: 4.
	self assert: (self idsFound: 'a' in: tx2) equals: #( 'p3' ).
	self assert: (self idsFound: 'b' in: tx2) equals: #( 'p1' 'p2' ).
	self assert: (self idsFound: 'c' in: tx2) equals: #( 'p1' ).
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testAnElementIsFoundTwiceInARangeWithItsKey [
	| tx query iterator second |
	self committedItems: {
		{ 'p1'. #( 'a' 'b' ) }.
		{ 'p2'. #( 'b' ) }.
		{ 'p3'. #( 'z' ) } }.
	tx := soil newTransaction.
	query := self queryOn: tx root.
	query from: 'a' to: 'b'.
	self assert: query plan class equals: SoilIndexQuery.
	self
		assert: (self hitsOf: query)
		equals: { 'p1' -> 'a'. 'p1' -> 'b'. 'p2' -> 'b' }.
	self assert: query count equals: 3.
	"limit, offset and the position count entries"
	query limit: 2.
	self assert: (self hitsOf: query) equals: { 'p1' -> 'a'. 'p1' -> 'b' }.
	iterator := query iterator.
	iterator next: 1.
	second := (query copy after: iterator position; yourself) iterator.
	self assert: (second next: 5) size equals: 2.
	self assert: second position attribute equals: 'b'.
	query limit: nil; offset: 1.
	self assert: (self hitsOf: query) equals: { 'p1' -> 'b'. 'p2' -> 'b' }.
	query offset: nil; backwards.
	self assert: (self hitsOf: query) equals: { 'p2' -> 'b'. 'p1' -> 'b'. 'p1' -> 'a' }.
	"the derived index counts entries, the collection counts elements"
	self assert: (tx root indexFor: #tags) query count equals: 4.
	self assert: tx root values size equals: 3.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testAnElementWithThreeValuesHasThreeEntries [
	| tx |
	tx := soil newTransaction.
	tx root: self newCollection.
	tx root add: (self item: { 'p1'. #( 'a' 'b' 'c' ) }).
	self assert: (self idsFound: 'a' in: tx) equals: #( 'p1' ).
	self assert: (self idsFound: 'b' in: tx) equals: #( 'p1' ).
	self assert: (self idsFound: 'c' in: tx) equals: #( 'p1' ).
	self assert: (tx root indexFor: #tags) query count equals: 3.
	tx commit.
	soil reopen.

	tx := soil newTransaction.
	self assert: (self idsFound: 'b' in: tx) equals: #( 'p1' ).
	self assert: (tx root indexFor: #tags) query count equals: 3.
	self assert: tx root values size equals: 1.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testAnIndexAddedInTheTransactionTakesUpdatesAfterACommitAndContinue [
	| tx tx2 item |
	tx := soil newTransaction.
	tx root: (SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		yourself).
	tx commit.
	tx := soil newTransaction.
	item := self item: { 'p1'. #( 'a' 'b' ) }.
	tx root add: item.
	tx root add: (self item: { 'p2'. #( 'b' ) }).
	tx root addIndex: (SoilDerivedIndex multiKeySelector: #tags keySize: 24).
	tx commitAndContinue.
	item tags: #( 'b' 'c' ).
	tx root update: item.
	tx root add: (self item: { 'p3'. #( 'a' ) }).
	self assert: (self idsFound: 'a' in: tx) equals: #( 'p3' ).
	self assert: (self idsFound: 'b' in: tx) equals: #( 'p1' 'p2' ).
	self assert: (self idsFound: 'c' in: tx) equals: #( 'p1' ).
	tx commit.

	tx2 := soil newTransaction.
	self assert: (tx2 root indexFor: #tags) query count equals: 4.
	self assert: (self idsFound: 'a' in: tx2) equals: #( 'p3' ).
	self assert: (self idsFound: 'b' in: tx2) equals: #( 'p1' 'p2' ).
	self assert: (self idsFound: 'c' in: tx2) equals: #( 'p1' ).
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testAnIndexOnAPopulatedCollectionHoldsAnEntryForEveryValue [
	| tx |
	tx := soil newTransaction.
	tx root: (SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		yourself).
	tx root add: (self item: { 'p1'. #( 'a' 'b' ) }); add: (self item: { 'p2'. #( 'b' ) }); add: (self item: { 'p3'. #() }).
	tx commit.

	tx := soil newTransaction.
	tx root addIndex: (SoilDerivedIndex multiKeySelector: #tags keySize: 24).
	tx commit.

	tx := soil newTransaction.
	self assert: (tx root indexFor: #tags) query count equals: 3.
	self assert: (self idsFound: 'b' in: tx) equals: #( 'p1' 'p2' ).
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testAnUnindexableValueFailsBeforeAnythingIsWritten [
	| tx |
	tx := soil newTransaction.
	tx root: self newCollection.
	self should: [ tx root add: (self item: { 'p1'. #( 'a' nil ) }) ] raise: SoilUnsupportedError.
	self should: [ tx root add: (self item: { 'p1'. nil }) ] raise: SoilUnsupportedError.
	self should: [ tx root add: (self item: { 'p1'. 'abc' }) ] raise: SoilUnsupportedError.
	self assert: tx root values isEmpty.
	self assert: (tx root indexFor: #tags) query count equals: 0.
	self assert: (self entriesOf: tx for: (tx root indexFor: #tags)) isEmpty.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testChangedPrimaryKeyMovesEveryEntry [
	| tx tx2 item |
	self committedItems: { { 'p1'. #( 'a' 'b' ) } }.
	tx := soil newTransaction.
	item := self itemIn: tx id: 'p1'.
	item id: 'p9'.
	tx root update: item.
	self assert: (self idsFound: 'a' in: tx) equals: #( 'p9' ).
	self assert: (self idsFound: 'b' in: tx) equals: #( 'p9' ).
	self assert: (tx root indexFor: #tags) query count equals: 2.
	tx commit.

	tx2 := soil newTransaction.
	self assert: (self idsFound: 'a' in: tx2) equals: #( 'p9' ).
	self assert: (tx2 root indexFor: #tags) query count equals: 2.
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testDerivedIndexesThatAreNotMultiKeyAreNotChanged [
	| index |
	index := SoilDerivedIndex selector: #lastName.
	self deny: index isMultiKey.
	self assert: (index keysFor: (SoilPerson new lastName: 'Doe'; yourself) primaryKey: (ByteArray new: 8)) size equals: 1
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testEmptySetIsNoEntry [
	| tx |
	tx := soil newTransaction.
	tx root: self newCollection.
	tx root add: (self item: { 'p1'. #() }).
	tx root add: (self item: { 'p2'. Set new }).
	self assert: (self entriesOf: tx for: (tx root indexFor: #tags)) isEmpty.
	self assert: (tx root indexFor: #tags) query count equals: 0.
	self assert: tx root values size equals: 2.
	tx commit.

	tx := soil newTransaction.
	self assert: (tx root indexFor: #tags) query count equals: 0.
	self assert: tx root values size equals: 2.
	"and it can be removed again, there is nothing to take out of the index"
	tx root remove: (self itemIn: tx id: 'p1').
	self assert: tx root values size equals: 1.
	tx commit
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testEqualValuesAreOneEntry [
	| tx |
	tx := soil newTransaction.
	tx root: self newCollection.
	tx root add: (self item: { 'p1'. #( 'a' 'a' 'b' 'a' ) }).
	self assert: (tx root indexFor: #tags) query count equals: 2.
	self assert: (self idsFound: 'a' in: tx) equals: #( 'p1' ).
	tx commit.

	tx := soil newTransaction.
	self assert: (self itemIn: tx id: 'p1') tags size equals: 4.
	tx root update: (self itemIn: tx id: 'p1').
	self assert: (self entriesOf: tx for: (tx root indexFor: #tags)) isEmpty.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testExportAndImportCarryTheMultiKeyIndex [
	| tx importTx importer copy |
	self committedItems: {
		{ 'p1'. #( 'a' 'b' ) }.
		{ 'p2'. #( 'b' ) }.
		{ 'p3'. #() } }.
	tx := soil newTransaction.
	targetSoil := Soil createOnPath: 'soil-tests-target'.
	importTx := targetSoil newTransaction.
	importTx root: SoilPersistentDictionary new.
	importTx commit.
	importTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: importTx;
		stream: (self exportedBytesOf: tx) readStream;
		yourself.
	importer import.
	importTx root at: #copy put: importer importedObjects first.
	importTx commit.
	tx abort.

	importTx := targetSoil newTransaction.
	copy := importTx root at: #copy.
	self assert: (copy indexFor: #tags) isMultiKey.
	self assert: copy values size equals: 3.
	"the entries are built again from the elements"
	self assert: (copy indexFor: #tags) query count equals: 3.
	self
		assert: (((copy indexFor: #tags) find: 'b') collect: [ :each | each id ]) asArray
		equals: #( 'p1' 'p2' ).
	importTx abort
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testIteratorGivesTheValueTheHitCameBy [
	| tx query |
	self committedItems: { { 'p1'. #( 'c' 'a' ) }. { 'p2'. #( 'b' ) } }.
	tx := soil newTransaction.
	query := self queryOn: tx root.
	self assert: (self hitsOf: query) equals: { 'p1' -> 'a'. 'p2' -> 'b'. 'p1' -> 'c' }.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testMoreUpdatesInOneTransactionAndAfterCommitAndContinue [
	| tx tx2 item |
	self committedItems: { { 'p1'. #( 'a' 'b' ) }. { 'p2'. #( 'b' ) } }.
	tx := soil newTransaction.
	item := self itemIn: tx id: 'p1'.
	item tags: #( 'b' 'c' ).
	tx root update: item.
	item tags: #( 'c' 'd' 'e' ).
	tx root update: item.
	item tags: #( 'a' 'e' ).
	tx root update: item.
	self assert: (self idsFound: 'a' in: tx) equals: #( 'p1' ).
	self assert: (self idsFound: 'b' in: tx) equals: #( 'p2' ).
	self assert: (self idsFound: 'c' in: tx) isEmpty.
	self assert: (self idsFound: 'd' in: tx) isEmpty.
	self assert: (self idsFound: 'e' in: tx) equals: #( 'p1' ).
	"the memory of the written keys is made again from the journal, which holds the differences only"
	tx root instVarNamed: #writtenKeys put: nil.
	item tags: #( 'e' 'f' ).
	tx root update: item.
	self assert: (self idsFound: 'a' in: tx) isEmpty.
	self assert: (self idsFound: 'f' in: tx) equals: #( 'p1' ).
	tx commitAndContinue.
	"another journal, the committed version is what the index holds now"
	item tags: #( 'f' 'g' ).
	tx root update: item.
	item tags: #( 'g' ).
	tx root update: item.
	tx commit.

	tx2 := soil newTransaction.
	self assert: (tx2 root indexFor: #tags) query count equals: 2.
	self assert: (self idsFound: 'g' in: tx2) equals: #( 'p1' ).
	self assert: (self idsFound: 'b' in: tx2) equals: #( 'p2' ).
	self assert: (self idsFound: 'f' in: tx2) isEmpty.
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testRemoveTakesAllEntriesOut [
	| tx tx2 |
	self committedItems: { { 'p1'. #( 'a' 'b' 'c' ) }. { 'p2'. #( 'b' ) } }.
	tx := soil newTransaction.
	tx root remove: (self itemIn: tx id: 'p1').
	self assert: (self idsFound: 'a' in: tx) isEmpty.
	self assert: (self idsFound: 'b' in: tx) equals: #( 'p2' ).
	self assert: (tx root indexFor: #tags) query count equals: 1.
	tx commit.

	tx2 := soil newTransaction.
	self assert: (tx2 root indexFor: #tags) query count equals: 1.
	self assert: tx2 root values size equals: 1.
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testRemoveWithAnEntryMissingRemovesNothing [
	| tx item |
	self committedItems: { { 'p1'. #( 'a' 'b' ) } }.
	tx := soil newTransaction.
	item := self itemIn: tx id: 'p1'.
	"a value changed without #update:, so its entry is not there"
	item tags: #( 'a' 'z' ).
	self should: [ tx root remove: item ] raise: SoilKeyNotPresent.
	self assert: (self idsFound: 'a' in: tx) equals: #( 'p1' ).
	self assert: (self idsFound: 'b' in: tx) equals: #( 'p1' ).
	self assert: tx root values size equals: 1.
	self assert: (self entriesOf: tx for: (tx root indexFor: #tags)) isEmpty.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testSameSetIsNotWritten [
	| tx item |
	self committedItems: { { 'p1'. #( 'a' 'b' ) } }.
	tx := soil newTransaction.
	item := self itemIn: tx id: 'p1'.
	tx root update: item.
	item tags: #( 'b' 'a' 'b' ).
	tx root update: item.
	item tags: (OrderedCollection withAll: #( 'a' 'b' )).
	tx root update: item.
	self assert: (self entriesOf: tx for: (tx root indexFor: #tags)) isEmpty.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testScanReadsTheSameHitsAsTheIndex [
	| tx collection queries scanned indexed |
	tx := soil newTransaction.
	tx root: (SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		yourself).
	collection := tx root.
	{ { 'p1'. #( 'a' 'b' 'a' ) }. { 'p2'. #( 'b' 'c' ) }. { 'p3'. #() }. { 'p4'. #( 'c' 'a' 'b' ) } }
		do: [ :each | collection add: (self item: each) ].
	queries := OrderedCollection new.
	queries
		add: [ :q | q equalTo: 'b' ];
		add: [ :q | q equalTo: 'x' ];
		add: [ :q | q from: 'a' to: 'b' ];
		add: [ :q | q from: 'a' to: 'c' includeFirst: false includeLast: true ];
		add: [ :q | q from: 'b' to: nil ];
		add: [ :q | q startingWith: 'b' ];
		add: [ :q | q from: 'a' to: 'c'; limit: 3 ];
		add: [ :q | q from: 'a' to: 'c'; offset: 2; limit: 3 ];
		add: [ :q | q from: 'a' to: 'c'; backwards ];
		add: [ :q | q from: 'a' to: 'c'; backwards; offset: 1; limit: 4 ];
		add: [ :q | q from: 'a' to: 'c'; predicate: [ :each | each id ~= 'p4' ] ];
		add: [ :q | q equalTo: 'b'; after: (SoilQueryPosition attribute: 'b' primary: 'p1') ];
		add: [ :q | q from: 'a' to: 'c'; after: (SoilQueryPosition attribute: 'b' primary: 'p2') ];
		add: [ :q | q from: 'a' to: 'c'; before: (SoilQueryPosition attribute: 'b' primary: 'p2') ].
	scanned := queries collect: [ :each |
		| query |
		query := self queryOn: collection.
		each value: query.
		self assert: query plan class equals: SoilFullScanQuery.
		{ self hitsOf: query. query count } ].
	collection addIndex: (SoilDerivedIndex multiKeySelector: #tags keySize: 24).
	indexed := queries collect: [ :each |
		| query |
		query := self queryOn: collection.
		each value: query.
		self assert: query plan class equals: SoilIndexQuery.
		{ self hitsOf: query. query count } ].
	self assert: indexed equals: scanned.
	self assert: scanned first first equals: { 'p1' -> 'b'. 'p2' -> 'b'. 'p4' -> 'b' }.
	"the scan finds an element twice as well"
	self assert: (scanned at: 3) first size equals: 5.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testScanWithoutTheDeclarationReadsOneValue [
	| tx query |
	self committedItems: { { 'p1'. #( 'a' ) } }.
	tx := soil newTransaction.
	query := tx root query.
	query property: #tags; equalTo: 'a'.
	"without the declaration an index on the property decides, and a read of the primary takes the value as it is"
	self assert: query plan class equals: SoilIndexQuery.
	tx root removeIndex: (tx root indexFor: #tags).
	self should: [ query plan iterator upToEnd ] raise: SoilUnsupportedError.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testTheQueryOfASetWithAnIndexThatHoldsOneKeyIsRefused [
	| tx collection |
	tx := soil newTransaction.
	tx root: (SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		addIndex: (SoilDerivedIndex selector: #tags);
		yourself).
	collection := tx root.
	self should: [ (self queryOn: collection) equalTo: 'a'; plan ] raise: SoilUnsupportedError.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testUniqueIndexWithSeveralKeysIsRefused [
	| index |
	index := SoilDerivedIndex uniqueSelector: #tags keySize: 16.
	self should: [ index beMultiKey ] raise: SoilUnsupportedError.
	self deny: index isMultiKey.
	index := SoilDerivedIndex multiKeySelector: #tags keySize: 24.
	self assert: index isMultiKey.
	self should: [ index beUnique ] raise: SoilUnsupportedError.
	self deny: index isUnique
]

{ #category : #tests }
SoilIndexedCollectionMultiKeyTest >> testUpdateWritesTheDifferencesOnly [
	| tx tx2 item entries |
	self committedItems: { { 'p1'. #( 'a' 'b' ) }. { 'p2'. #( 'b' ) } }.
	tx := soil newTransaction.
	item := self itemIn: tx id: 'p1'.
	"b stays, a goes, c comes"
	item tags: #( 'b' 'c' ).
	tx root update: item.
	entries := self entriesOf: tx for: (tx root indexFor: #tags).
	self assert: entries size equals: 2.
	self assert: (entries select: [ :each | each isKindOf: SoilRemoveKeyEntry ]) size equals: 1.
	self assert: (entries select: [ :each | each isKindOf: SoilAddKeyEntry ]) size equals: 1.
	self assert: (self idsFound: 'a' in: tx) isEmpty.
	self assert: (self idsFound: 'b' in: tx) equals: #( 'p1' 'p2' ).
	self assert: (self idsFound: 'c' in: tx) equals: #( 'p1' ).
	tx commit.

	tx2 := soil newTransaction.
	self assert: (self idsFound: 'a' in: tx2) isEmpty.
	self assert: (self idsFound: 'b' in: tx2) equals: #( 'p1' 'p2' ).
	self assert: (self idsFound: 'c' in: tx2) equals: #( 'p1' ).
	self assert: (tx2 root indexFor: #tags) query count equals: 3.
	tx2 abort
]
