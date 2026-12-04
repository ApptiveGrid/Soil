"
Tests for the keys of a derived index that contain the object id of an object that is new in the transaction, see
SoilLateKey. The elements are SoilReferencingItem, the index is on #targetKeys: an entry for every target of an item,
keyed by the id of the target and a field, then the primary key of the item. The id of a new object is set when the
transaction commits, the entry is in the index of the transaction before that under a provisional id, and in the
journal and the index of the database with the final one.
"
Class {
	#name : #SoilIndexedCollectionLateKeyTest,
	#superclass : #TestCase,
	#instVars : [
		'soil'
	],
	#category : #'Soil-Core-Tests-Index'
}

{ #category : #helpers }
SoilIndexedCollectionLateKeyTest >> addItem: anItem in: aTransaction [
	SoilReferencingItem current: aTransaction.
	aTransaction root add: anItem.
	^ anItem
]

{ #category : #helpers }
SoilIndexedCollectionLateKeyTest >> commitAndIndexEntriesOf: aTransaction [
	"commits the transaction and answers the journal entries it wrote to the derived index, as they are after the commit"
	| id journal |
	id := (aTransaction root indexFor: #targetKeys) id.
	journal := aTransaction journal.
	aTransaction commit.
	^ journal entries select: [ :each |
		(each isKindOf: SoilIndexJournalEntry) and: [ each id = id ] ]
]

{ #category : #helpers }
SoilIndexedCollectionLateKeyTest >> committedCollection [
	| tx |
	tx := soil newTransaction.
	tx root: self newCollection.
	tx commit
]

{ #category : #helpers }
SoilIndexedCollectionLateKeyTest >> entriesOf: aTransaction [
	"the number of entries the index of the collection holds in the transaction"
	^ (aTransaction root indexFor: #targetKeys) newIterator size
]

{ #category : #helpers }
SoilIndexedCollectionLateKeyTest >> holdersOf: aTarget in: aTransaction [
	"the ids of the items that refer to aTarget, by the index"
	| key |
	key := SoilCompositeKey parts: { self objectIdOf: aTarget in: aTransaction. aTarget field }.
	^ (((aTransaction root indexFor: #targetKeys) find: key) collect: [ :each | each id ]) asArray
]

{ #category : #helpers }
SoilIndexedCollectionLateKeyTest >> indexEntriesOf: aTransaction [
	"the journal entries of the transaction that write to the derived index"
	| id |
	id := (aTransaction root indexFor: #targetKeys) id.
	^ aTransaction journal entries select: [ :each |
		(each isKindOf: SoilIndexJournalEntry) and: [ each id = id ] ]
]

{ #category : #helpers }
SoilIndexedCollectionLateKeyTest >> itemIn: aTransaction id: anId [
	^ aTransaction root values detect: [ :each | each id = anId ]
]

{ #category : #helpers }
SoilIndexedCollectionLateKeyTest >> newCollection [
	^ SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		addIndex: (SoilDerivedIndex multiKeySelector: #targetKeys keySize: 24);
		yourself
]

{ #category : #helpers }
SoilIndexedCollectionLateKeyTest >> objectIdOf: anItem in: aTransaction [
	anItem isSoilProxy ifTrue: [ ^ anItem objectId ].
	^ aTransaction objectIndex at: anItem ifPresent: [ :record | record objectId ]
]

{ #category : #running }
SoilIndexedCollectionLateKeyTest >> setUp [
	super setUp.
	soil := Soil path: 'soil-tests'.
	soil
		destroy;
		initializeFilesystem
]

{ #category : #running }
SoilIndexedCollectionLateKeyTest >> tearDown [
	SoilReferencingItem current: nil.
	soil ifNotNil: [ soil close ].
	super tearDown
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testAbortedTransactionLeavesNothing [
	| tx target |
	self committedCollection.
	tx := soil newTransaction.
	target := self addItem: (SoilReferencingItem id: 'a') in: tx.
	self addItem: (SoilReferencingItem id: 'h' targets: { target }) in: tx.
	self assert: (self holdersOf: target in: tx) equals: #( 'h' ).
	tx abort.
	tx := soil newTransaction.
	self assert: (self entriesOf: tx) equals: 0.
	self assert: tx root values isEmpty
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testAnIdOfAnObjectThatIsNotCommittedFailsTheCommit [
	| tx |
	self committedCollection.
	tx := soil newTransaction.
	self addItem: (SoilReferencingItem new id: 'h'; targets: #(); rawIds: { tx newObjectId }; yourself) in: tx.
	self should: [ tx commit ] raise: SoilUnsupportedError.
	tx := soil newTransaction.
	self assert: (self entriesOf: tx) equals: 0.
	self assert: tx root values isEmpty
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testAnIdOfAnObjectThatIsNotCommittedFailsTheCommitAgainOnRetry [
	"the first commit fails after the new ids were filled in; committing the same
	transaction again fails the same way and writes nothing"
	| tx |
	self committedCollection.
	tx := soil newTransaction.
	self addItem: (SoilReferencingItem new id: 'h'; targets: #(); rawIds: { tx newObjectId }; yourself) in: tx.
	self should: [ tx commit ] raise: SoilUnsupportedError.
	self should: [ tx commit ] raise: SoilUnsupportedError.
	tx := soil newTransaction.
	self assert: (self entriesOf: tx) equals: 0.
	self assert: tx root values isEmpty
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testBackgroundBuildMeetsAWriterThatPutsANewTarget [
	| tx old new more |
	tx := soil newTransaction.
	tx root: (SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		yourself).
	old := self addItem: (SoilReferencingItem id: 'a') in: tx.
	self addItem: (SoilReferencingItem id: 'h0' targets: { old }) in: tx.
	tx commit.
	tx := soil newTransaction.
	tx root addIndexInBackground: (SoilDerivedIndex multiKeySelector: #targetKeys keySize: 24).
	tx commit.
	"a writer while the index is building: a new target and a holder of it"
	tx := soil newTransaction.
	new := self addItem: (SoilReferencingItem id: 'b') in: tx.
	self addItem: (SoilReferencingItem id: 'h1' targets: { new }) in: tx.
	tx commit.
	more := true.
	[ more ] whileTrue: [
		tx := soil newTransaction.
		more := tx root buildNextPortionOf: (tx root indexFor: #targetKeys) size: 2.
		tx commit ].
	tx := soil newTransaction.
	self deny: (tx root indexFor: #targetKeys) isBuilding.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #( 'h0' ).
	self assert: (self holdersOf: (self itemIn: tx id: 'b') in: tx) equals: #( 'h1' ).
	self assert: (self entriesOf: tx) equals: 2
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testCommitAndContinueThenAddAnotherNewTarget [
	| tx a b |
	self committedCollection.
	tx := soil newTransaction.
	a := self addItem: (SoilReferencingItem id: 'a') in: tx.
	self addItem: (SoilReferencingItem id: 'h1' targets: { a }) in: tx.
	tx commitAndContinue.
	b := self addItem: (SoilReferencingItem id: 'b') in: tx.
	self addItem: (SoilReferencingItem id: 'h2' targets: { a. b }) in: tx.
	tx commit.
	tx := soil newTransaction.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #( 'h1' 'h2' ).
	self assert: (self holdersOf: (self itemIn: tx id: 'b') in: tx) equals: #( 'h2' ).
	self assert: (self entriesOf: tx) equals: 3
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testCommitAndContinueThenUpdateTheHolder [
	| tx a b holder |
	self committedCollection.
	tx := soil newTransaction.
	a := self addItem: (SoilReferencingItem id: 'a') in: tx.
	b := self addItem: (SoilReferencingItem id: 'b') in: tx.
	holder := self addItem: (SoilReferencingItem id: 'h' targets: { a }) in: tx.
	tx commitAndContinue.
	self assert: (self holdersOf: a in: tx) equals: #( 'h' ).
	holder targets: { b }.
	tx root update: holder.
	self assert: (self holdersOf: a in: tx) equals: #().
	self assert: (self holdersOf: b in: tx) equals: #( 'h' ).
	tx commit.
	tx := soil newTransaction.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #().
	self assert: (self holdersOf: (self itemIn: tx id: 'b') in: tx) equals: #( 'h' ).
	self assert: (self entriesOf: tx) equals: 1
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testConcurrentTransactionsWithNewTargetsDoNotConflict [
	| first second a b |
	self committedCollection.
	first := soil newTransaction.
	second := soil newTransaction.
	a := self addItem: (SoilReferencingItem id: 'a') in: first.
	self addItem: (SoilReferencingItem id: 'h1' targets: { a }) in: first.
	b := self addItem: (SoilReferencingItem id: 'b') in: second.
	self addItem: (SoilReferencingItem id: 'h2' targets: { b }) in: second.
	first commit.
	second commit.
	first := soil newTransaction.
	self assert: (self holdersOf: (self itemIn: first id: 'a') in: first) equals: #( 'h1' ).
	self assert: (self holdersOf: (self itemIn: first id: 'b') in: first) equals: #( 'h2' ).
	self assert: (self entriesOf: first) equals: 2
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testHolderMovesFromACommittedTargetToANewOne [
	| tx old new holder |
	tx := soil newTransaction.
	tx root: self newCollection.
	old := self addItem: (SoilReferencingItem id: 'a') in: tx.
	self addItem: (SoilReferencingItem id: 'h' targets: { old }) in: tx.
	tx commit.
	tx := soil newTransaction.
	holder := self itemIn: tx id: 'h'.
	SoilReferencingItem current: tx.
	new := self addItem: (SoilReferencingItem id: 'b') in: tx.
	holder targets: { new }.
	tx root update: holder.
	tx commit.
	tx := soil newTransaction.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #().
	self assert: (self holdersOf: (self itemIn: tx id: 'b') in: tx) equals: #( 'h' ).
	self assert: (self entriesOf: tx) equals: 1
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testHolderMovesFromANewTargetToACommittedOne [
	| tx old new holder |
	tx := soil newTransaction.
	tx root: self newCollection.
	old := self addItem: (SoilReferencingItem id: 'a') in: tx.
	tx commit.
	tx := soil newTransaction.
	old := self itemIn: tx id: 'a'.
	new := self addItem: (SoilReferencingItem id: 'b') in: tx.
	holder := self addItem: (SoilReferencingItem id: 'h' targets: { new }) in: tx.
	holder targets: { old }.
	tx root update: holder.
	tx commit.
	tx := soil newTransaction.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #( 'h' ).
	self assert: (self holdersOf: (self itemIn: tx id: 'b') in: tx) equals: #().
	self assert: (self entriesOf: tx) equals: 1
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testHolderMovesFromANewTargetToAnotherNewOne [
	| tx a b holder entries |
	self committedCollection.
	tx := soil newTransaction.
	a := self addItem: (SoilReferencingItem id: 'a') in: tx.
	b := self addItem: (SoilReferencingItem id: 'b') in: tx.
	holder := self addItem: (SoilReferencingItem id: 'h' targets: { a }) in: tx.
	holder targets: { b }.
	tx root update: holder.
	self assert: (self holdersOf: a in: tx) equals: #().
	self assert: (self holdersOf: b in: tx) equals: #( 'h' ).
	"the key of the first target was added and removed again: nothing of it reaches the journal"
	entries := self commitAndIndexEntriesOf: tx.
	self assert: entries size equals: 1.
	self assert: (entries first isKindOf: SoilAddKeyEntry).
	tx := soil newTransaction.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #().
	self assert: (self holdersOf: (self itemIn: tx id: 'b') in: tx) equals: #( 'h' ).
	self assert: (self entriesOf: tx) equals: 1
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testJournalHoldsNumbersOnlyAfterTheCommit [
	| tx target entries before |
	self committedCollection.
	tx := soil newTransaction.
	target := self addItem: (SoilReferencingItem id: 'a') in: tx.
	self addItem: (SoilReferencingItem id: 'h' targets: { target }) in: tx.
	before := self indexEntriesOf: tx.
	self assert: before size equals: 1.
	self assert: ((before first instVarNamed: 'key') isKindOf: SoilLateKey).
	entries := self commitAndIndexEntriesOf: tx.
	self assert: entries size equals: 1.
	self assert: (entries first instVarNamed: 'key') isInteger
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testJournalOnDiskHasTheFinalKey [
	| tx target holder derived journal entry expected primary id |
	self committedCollection.
	tx := soil newTransaction.
	target := self addItem: (SoilReferencingItem id: 'a') in: tx.
	holder := self addItem: (SoilReferencingItem id: 'h' targets: { target }) in: tx.
	derived := tx root indexFor: #targetKeys.
	primary := tx root primaryKeyBytesOf: holder.
	id := self objectIdOf: target in: tx.
	journal := tx journal.
	tx commit.
	entry := ((soil journal transactionJournalAt: journal index) entries select: [ :each |
		(each isKindOf: SoilAddKeyEntry) and: [ each id = derived id ] ]) first.
	expected := derived indexKey: id asByteArray , target field , primary.
	self assert: entry key equals: expected
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testMixedOldAndNewTargetsOfOneHolder [
	| tx old new |
	tx := soil newTransaction.
	tx root: self newCollection.
	old := self addItem: (SoilReferencingItem id: 'a') in: tx.
	tx commit.
	tx := soil newTransaction.
	old := self itemIn: tx id: 'a'.
	new := self addItem: (SoilReferencingItem id: 'b') in: tx.
	self addItem: (SoilReferencingItem id: 'h' targets: { old. new }) in: tx.
	tx commit.
	tx := soil newTransaction.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #( 'h' ).
	self assert: (self holdersOf: (self itemIn: tx id: 'b') in: tx) equals: #( 'h' ).
	self assert: (self entriesOf: tx) equals: 2
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testNewTargetGivesTheFinalKeyAfterTheCommit [
	| tx target id |
	self committedCollection.
	tx := soil newTransaction.
	target := self addItem: (SoilReferencingItem id: 'a') in: tx.
	self addItem: (SoilReferencingItem id: 'h' targets: { target }) in: tx.
	id := self objectIdOf: target in: tx.
	self deny: id isInitialized.
	"found in the transaction before the commit, by the id that has no index yet"
	self assert: (self holdersOf: target in: tx) equals: #( 'h' ).
	tx commit.
	self assert: id isInitialized.
	tx := soil newTransaction.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #( 'h' ).
	self assert: (self entriesOf: tx) equals: 1
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testRemoveHolderWithANewTargetInOneTransaction [
	| tx target holder |
	self committedCollection.
	tx := soil newTransaction.
	target := self addItem: (SoilReferencingItem id: 'a') in: tx.
	holder := self addItem: (SoilReferencingItem id: 'h' targets: { target }) in: tx.
	tx root remove: holder.
	self assert: (self holdersOf: target in: tx) equals: #().
	self assert: (self commitAndIndexEntriesOf: tx) isEmpty.
	tx := soil newTransaction.
	self assert: (self entriesOf: tx) equals: 0.
	self assert: tx root values size equals: 1
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testSingleValuedIndexOnTheIdOfANewObject [
	| tx target collection |
	tx := soil newTransaction.
	collection := SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		addIndex: (SoilDerivedIndex selector: #firstTargetId keySize: 16);
		yourself.
	tx root: collection.
	SoilReferencingItem current: tx.
	target := SoilReferencingItem id: 'a'.
	tx root add: target.
	tx root add: (SoilReferencingItem id: 'h' targets: { target }).
	tx root add: (SoilReferencingItem id: 'g' targets: { target }).
	tx commit.
	tx := soil newTransaction.
	target := self itemIn: tx id: 'a'.
	self
		assert: (((tx root indexFor: #firstTargetId) find: (self objectIdOf: target in: tx)) collect: [ :each | each id ]) asArray
		equals: #( 'g' 'h' )
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testTwoHoldersOfOneNewTarget [
	| tx target |
	self committedCollection.
	tx := soil newTransaction.
	target := self addItem: (SoilReferencingItem id: 'a') in: tx.
	self addItem: (SoilReferencingItem id: 'h2' targets: { target }) in: tx.
	self addItem: (SoilReferencingItem id: 'h1' targets: { target }) in: tx.
	self assert: (self holdersOf: target in: tx) equals: #( 'h1' 'h2' ).
	tx commit.
	tx := soil newTransaction.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #( 'h1' 'h2' ).
	self assert: (self entriesOf: tx) equals: 2
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testTwoNewTargetsOfOneHolderAreTwoEntries [
	| tx a b |
	self committedCollection.
	tx := soil newTransaction.
	a := self addItem: (SoilReferencingItem id: 'a') in: tx.
	b := self addItem: (SoilReferencingItem id: 'b') in: tx.
	self addItem: (SoilReferencingItem id: 'h' targets: { a. b }) in: tx.
	self assert: (self entriesOf: tx) equals: 2.
	self assert: (self holdersOf: a in: tx) equals: #( 'h' ).
	self assert: (self holdersOf: b in: tx) equals: #( 'h' ).
	tx commit.
	tx := soil newTransaction.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #( 'h' ).
	self assert: (self holdersOf: (self itemIn: tx id: 'b') in: tx) equals: #( 'h' ).
	self assert: (self entriesOf: tx) equals: 2
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testValuesOfAnIndexWithoutNewTargetsStayTheSame [
	| tx target |
	tx := soil newTransaction.
	tx root: self newCollection.
	target := self addItem: (SoilReferencingItem id: 'a') in: tx.
	tx commit.
	tx := soil newTransaction.
	target := self itemIn: tx id: 'a'.
	self addItem: (SoilReferencingItem id: 'h' targets: { target }) in: tx.
	self assert: (self indexEntriesOf: tx) size equals: 1.
	self assert: (self indexEntriesOf: tx) first key isInteger.
	tx commit.
	tx := soil newTransaction.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #( 'h' )
]
