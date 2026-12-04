"
Tests for the keys of a derived index that contain the object id of an object that is new in the transaction, see
SoilDeferredKey. The elements are SoilReferencingItem, the index is on #targetKeys: an entry for every target of an item,
keyed by the id of the target and a field, then the primary key of the item. The id of a new object is set when the
transaction commits: the entry of such a key is held back by the transaction until then, written to the index and the
journal when the journal is built, and taken back by a later removal of the same entry. The transaction does not find a
reference to a new object before that.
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
SoilIndexedCollectionLateKeyTest >> failedCommitAfterTheEntriesWereWritten [
	"a transaction with a new target and a holder of it whose commit fails when its checks run, which is after the
	entries that were held back are written: another transaction added an index to the collection since this one
	read it. Answers the transaction, the collection, the holder and the target; the commit has failed"
	| a b target holder collection |
	self committedCollection.
	a := soil newTransaction.
	b := soil newTransaction.
	SoilReferencingItem current: a.
	collection := a root.
	b root addIndex: (SoilDerivedIndex selector: #firstTargetId keySize: 16).
	b commit.
	target := SoilReferencingItem id: 'a'.
	holder := SoilReferencingItem id: 'h' targets: { target }.
	collection add: target.
	collection add: holder.
	self should: [ a commit ] raise: SoilObjectHasConcurrentChange.
	^ { a. collection. holder. target }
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
SoilIndexedCollectionLateKeyTest >> millisecondsToHoldBackAndTakeBack: aNumber [
	"holds back the entries of aNumber deferred keys in the derived index, asks for each, and takes them all back.
	Answers the milliseconds that took, the making of the keys not counted"
	| tx derived keys holders |
	self committedCollection.
	tx := soil newTransaction.
	derived := tx root indexFor: #targetKeys.
	keys := (1 to: aNumber) collect: [ :each |
		derived
			keyForValue: (SoilCompositeKey parts: { tx newObjectId. #[0 0 0 0 0 0 0 7] })
			primaryKey: #[1 2 3 4 5 6 7 8] ].
	holders := (1 to: aNumber) collect: [ :each | tx newObjectId ].
	^ [
		keys with: holders do: [ :key :holder | derived addKey: key objectId: holder ].
		keys with: holders do: [ :key :holder |
			self assert: (derived includesKey: key).
			self assert: (derived holdsKey: key objectId: holder) ].
		keys do: [ :key | derived removeKey: key ].
		self deny: (derived includesKey: keys first) ] timeToRun asMilliSeconds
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
SoilIndexedCollectionLateKeyTest >> testACommitAndContinueThenUpdateTheHolderToAnotherNewTarget [
	| tx a b holder |
	self committedCollection.
	tx := soil newTransaction.
	a := self addItem: (SoilReferencingItem id: 'a') in: tx.
	holder := self addItem: (SoilReferencingItem id: 'h' targets: { a }) in: tx.
	tx commitAndContinue.
	b := self addItem: (SoilReferencingItem id: 'b') in: tx.
	holder targets: { b }.
	tx root update: holder.
	tx commit.
	tx := soil newTransaction.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #().
	self assert: (self holdersOf: (self itemIn: tx id: 'b') in: tx) equals: #( 'h' ).
	self assert: (self entriesOf: tx) equals: 1
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testACommitThatFailsAfterTheEntriesWereWrittenConsumesTheTransaction [
	| failed tx collection holder target |
	failed := self failedCommitAfterTheEntriesWereWritten.
	tx := failed first.
	collection := failed second.
	holder := failed third.
	target := failed fourth.
	self assert: tx isConsumed.
	self should: [ collection add: (SoilReferencingItem id: 'x') ] raise: SoilTransactionConsumed.
	self should: [ collection remove: holder ] raise: SoilTransactionConsumed.
	holder targets: #().
	self should: [ collection update: holder ] raise: SoilTransactionConsumed.
	self should: [ tx commit ] raise: SoilTransactionConsumed.
	self should: [ tx commitAndContinue ] raise: SoilTransactionConsumed.
	self should: [ tx root ] raise: SoilTransactionConsumed.
	self should: [ collection values ] raise: SoilTransactionConsumed.
	self should: [ (collection indexFor: #targetKeys) newIterator size ] raise: SoilTransactionConsumed.
	"the transaction can still be aborted, as every transaction can"
	tx abort.
	self assert: tx isAborted.
	self deny: tx isConsumed
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testACommitThatFailsBeforeTheEntriesWereWrittenLeavesTheTransactionUsable [
	| a b collection |
	"another transaction added an index, but there is no new target: no entry is held back"
	self committedCollection.
	a := soil newTransaction.
	b := soil newTransaction.
	collection := a root.
	b root addIndex: (SoilDerivedIndex selector: #firstTargetId keySize: 16).
	b commit.
	SoilReferencingItem current: a.
	collection add: (SoilReferencingItem id: 'x').
	self should: [ a commit ] raise: SoilObjectHasConcurrentChange.
	self deny: a isConsumed.
	self assert: collection values size equals: 1.
	self should: [ a commit ] raise: SoilObjectHasConcurrentChange.
	a abort.
	"an id that is never set fails before an entry is written, the transaction is as it was"
	self committedCollection.
	a := soil newTransaction.
	self addItem: (SoilReferencingItem new id: 'h'; targets: #(); rawIds: { a newObjectId }; yourself) in: a.
	self should: [ a commit ] raise: SoilUnsupportedError.
	self deny: a isConsumed.
	self should: [ a commit ] raise: SoilUnsupportedError
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testAHolderMovesFromANewTargetToAnotherNewOneAndOnToACommittedOne [
	| tx a b old holder entries |
	tx := soil newTransaction.
	tx root: self newCollection.
	self addItem: (SoilReferencingItem id: 'c') in: tx.
	tx commit.
	tx := soil newTransaction.
	old := self itemIn: tx id: 'c'.
	a := self addItem: (SoilReferencingItem id: 'a') in: tx.
	b := self addItem: (SoilReferencingItem id: 'b') in: tx.
	holder := self addItem: (SoilReferencingItem id: 'h' targets: { a }) in: tx.
	holder targets: { b }.
	tx root update: holder.
	holder targets: { old }.
	tx root update: holder.
	"nothing of the two new targets was written, and the written keys hold the key of the committed one only"
	self assert: (self indexEntriesOf: tx) size equals: 1.
	entries := self commitAndIndexEntriesOf: tx.
	self assert: entries size equals: 1.
	self assert: (entries first isKindOf: SoilAddKeyEntry).
	tx := soil newTransaction.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #().
	self assert: (self holdersOf: (self itemIn: tx id: 'b') in: tx) equals: #().
	self assert: (self holdersOf: (self itemIn: tx id: 'c') in: tx) equals: #( 'h' ).
	self assert: (self entriesOf: tx) equals: 1
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testAHolderOfANewTargetThatLosesItBeforeTheCommitLeavesNothing [
	| tx target holder |
	self committedCollection.
	tx := soil newTransaction.
	target := self addItem: (SoilReferencingItem id: 'a') in: tx.
	holder := self addItem: (SoilReferencingItem id: 'h' targets: { target }) in: tx.
	holder targets: #().
	tx root update: holder.
	self assert: (self commitAndIndexEntriesOf: tx) isEmpty.
	tx := soil newTransaction.
	self assert: (self entriesOf: tx) equals: 0
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testAbortedTransactionLeavesNothing [
	| tx target |
	self committedCollection.
	tx := soil newTransaction.
	target := self addItem: (SoilReferencingItem id: 'a') in: tx.
	self addItem: (SoilReferencingItem id: 'h' targets: { target }) in: tx.
	tx abort.
	tx := soil newTransaction.
	self assert: (self entriesOf: tx) equals: 0.
	self assert: tx root values isEmpty
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testAddIndexWithEntriesThatAreHeldBack [
	| tx target |
	tx := soil newTransaction.
	tx root: (SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		yourself).
	target := self addItem: (SoilReferencingItem id: 'a') in: tx.
	self addItem: (SoilReferencingItem id: 'h' targets: { target }) in: tx.
	tx root addIndex: (SoilDerivedIndex multiKeySelector: #targetKeys keySize: 24).
	tx commit.
	tx := soil newTransaction.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #( 'h' ).
	self assert: (self entriesOf: tx) equals: 1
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
SoilIndexedCollectionLateKeyTest >> testAnIndexHoldsBackTheEntryOfADeferredKey [
	| tx derived key holder |
	self committedCollection.
	tx := soil newTransaction.
	derived := tx root indexFor: #targetKeys.
	key := derived
		keyForValue: (SoilCompositeKey parts: { tx newObjectId. #[0 0 0 0 0 0 0 7] })
		primaryKey: #[1 2 3 4 5 6 7 8].
	self assert: (key isKindOf: SoilDeferredKey).
	holder := tx newObjectId.
	derived addKey: key objectId: holder.
	self assert: (derived includesKey: key).
	self assert: (derived holdsKey: key objectId: holder).
	self deny: (derived holdsKey: key objectId: tx newObjectId).
	self assert: (self indexEntriesOf: tx) isEmpty.
	self assert: (derived removeKey: key) equals: holder.
	self deny: (derived includesKey: key).
	self should: [ derived removeKey: key ] raise: SoilUnsupportedError.
	self assert: (self indexEntriesOf: tx) isEmpty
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
SoilIndexedCollectionLateKeyTest >> testHeldBackEntriesAreHandledInLinearTime [
	"holding back, asking for and taking back the entries of many deferred keys takes as much longer as there are more
	of them: four times the entries take about four times as long, quadratic would be sixteen times"
	| small large |
	self millisecondsToHoldBackAndTakeBack: 500.
	small := (self millisecondsToHoldBackAndTakeBack: 5000) max: 1.
	large := self millisecondsToHoldBackAndTakeBack: 20000.
	self assert: large < (small * 10)
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testHeldBackEntriesAreWrittenAllOrNone [
	| tx target journal id |
	self committedCollection.
	tx := soil newTransaction.
	target := self addItem: (SoilReferencingItem id: 'a') in: tx.
	self addItem: (SoilReferencingItem id: 'h1' targets: { target }) in: tx.
	self addItem: (SoilReferencingItem new id: 'h2'; targets: #(); rawIds: { tx newObjectId }; yourself) in: tx.
	id := (tx root indexFor: #targetKeys) id.
	journal := tx journal.
	self should: [ tx commit ] raise: SoilUnsupportedError.
	"the entry of the first holder is not written either"
	self assert: (journal entries select: [ :each |
		(each isKindOf: SoilIndexJournalEntry) and: [ each id = id ] ]) isEmpty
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
	"the entry of the first target was taken back: nothing of it reaches the journal"
	entries := self commitAndIndexEntriesOf: tx.
	self assert: entries size equals: 1.
	self assert: (entries first isKindOf: SoilAddKeyEntry).
	tx := soil newTransaction.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #().
	self assert: (self holdersOf: (self itemIn: tx id: 'b') in: tx) equals: #( 'h' ).
	self assert: (self entriesOf: tx) equals: 1
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testJournalHoldsNothingOfAHeldBackEntryBeforeTheCommit [
	| tx target entries |
	self committedCollection.
	tx := soil newTransaction.
	target := self addItem: (SoilReferencingItem id: 'a') in: tx.
	self addItem: (SoilReferencingItem id: 'h' targets: { target }) in: tx.
	self assert: (self indexEntriesOf: tx) isEmpty.
	entries := self commitAndIndexEntriesOf: tx.
	self assert: entries size equals: 1.
	self assert: (entries first isKindOf: SoilAddKeyEntry).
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
SoilIndexedCollectionLateKeyTest >> testManyNewTargetsAndHoldersInOneTransaction [
	| tx count targets |
	count := 10000.
	tx := soil newTransaction.
	tx root: self newCollection.
	targets := (1 to: count) collect: [ :each |
		self addItem: (SoilReferencingItem id: 't' , each printString) in: tx ].
	targets withIndexDo: [ :target :each |
		self addItem: (SoilReferencingItem id: 'h' , each printString targets: { target }) in: tx ].
	tx commit.
	tx := soil newTransaction.
	self assert: (self entriesOf: tx) equals: count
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
	tx commit.
	self assert: id isInitialized.
	tx := soil newTransaction.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #( 'h' ).
	self assert: (self entriesOf: tx) equals: 1
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testNothingOfAFailedCommitIsLeftForAFreshReader [
	| failed tx version |
	failed := self failedCommitAfterTheEntriesWereWritten.
	failed first abort.
	tx := soil newTransaction.
	version := tx readVersion.
	self assert: tx root values isEmpty.
	self assert: (self entriesOf: tx) equals: 0.
	self assert: (tx root indexFor: #firstTargetId) newIterator size equals: 0.
	"no journal of it was written: the last one is that of the transaction that added the index"
	self assert: (soil journal transactionJournalAt: version) entries size > 0.
	self assert: (soil journal transactionJournalAt: version + 1 ifAbsent: [ nil ]) isNil
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testRemoveHolderWithANewTargetInOneTransaction [
	| tx target holder |
	self committedCollection.
	tx := soil newTransaction.
	target := self addItem: (SoilReferencingItem id: 'a') in: tx.
	holder := self addItem: (SoilReferencingItem id: 'h' targets: { target }) in: tx.
	tx root remove: holder.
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
SoilIndexedCollectionLateKeyTest >> testTheEntryOfANewTargetIsFoundOnlyAfterTheCommit [
	| tx target |
	self committedCollection.
	tx := soil newTransaction.
	target := self addItem: (SoilReferencingItem id: 'a') in: tx.
	self addItem: (SoilReferencingItem id: 'h' targets: { target }) in: tx.
	"a read with the id of a new object fails, it has no bytes yet"
	self should: [ self holdersOf: target in: tx ] raise: SoilUnsupportedError.
	self assert: (self entriesOf: tx) equals: 0.
	tx commitAndContinue.
	self assert: (self holdersOf: target in: tx) equals: #( 'h' ).
	self assert: (self entriesOf: tx) equals: 1
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testTwoHoldersOfOneNewTarget [
	| tx target |
	self committedCollection.
	tx := soil newTransaction.
	target := self addItem: (SoilReferencingItem id: 'a') in: tx.
	self addItem: (SoilReferencingItem id: 'h2' targets: { target }) in: tx.
	self addItem: (SoilReferencingItem id: 'h1' targets: { target }) in: tx.
	tx commit.
	tx := soil newTransaction.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #( 'h1' 'h2' ).
	self assert: (self entriesOf: tx) equals: 2
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testTwoHoldersOfOneNewTargetInAUniqueIndex [
	| tx target |
	tx := soil newTransaction.
	tx root: (SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		addIndex: (SoilDerivedIndex uniqueSelector: #firstTargetId keySize: 16);
		yourself).
	SoilReferencingItem current: tx.
	target := SoilReferencingItem id: 'a'.
	tx root add: target.
	tx root add: (SoilReferencingItem id: 'h' targets: { target }).
	self
		should: [ tx root add: (SoilReferencingItem id: 'g' targets: { target }) ]
		raise: SoilKeyAlreadyPresent.
	self assert: tx root values size equals: 2.
	tx commit.
	tx := soil newTransaction.
	target := self itemIn: tx id: 'a'.
	self
		assert: (((tx root indexFor: #firstTargetId) find: (self objectIdOf: target in: tx)) collect: [ :each | each id ]) asArray
		equals: #( 'h' )
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testTwoNewTargetsAreTwoDeferredKeys [
	| tx derived a b |
	self committedCollection.
	tx := soil newTransaction.
	derived := tx root indexFor: #targetKeys.
	a := tx newObjectId.
	b := tx newObjectId.
	self
		assert: (derived keyForValue: (SoilCompositeKey parts: { a. #[7] }) primaryKey: #[1])
		equals: (derived keyForValue: (SoilCompositeKey parts: { a. #[7] }) primaryKey: #[1]).
	self
		deny: (derived keyForValue: (SoilCompositeKey parts: { a. #[7] }) primaryKey: #[1])
		= (derived keyForValue: (SoilCompositeKey parts: { b. #[7] }) primaryKey: #[1]).
	self
		deny: (derived keyForValue: (SoilCompositeKey parts: { a. #[7] }) primaryKey: #[1])
		= (derived keyForValue: (SoilCompositeKey parts: { a. #[7] }) primaryKey: #[2])
]

{ #category : #tests }
SoilIndexedCollectionLateKeyTest >> testTwoNewTargetsOfOneHolderAreTwoEntries [
	| tx a b |
	self committedCollection.
	tx := soil newTransaction.
	a := self addItem: (SoilReferencingItem id: 'a') in: tx.
	b := self addItem: (SoilReferencingItem id: 'b') in: tx.
	self addItem: (SoilReferencingItem id: 'h' targets: { a. b }) in: tx.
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
