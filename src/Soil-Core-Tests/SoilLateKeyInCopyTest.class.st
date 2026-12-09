"
The key of an entry of a derived index that holds the object id of a target that is new in the transaction is a SoilLateKey. It is
in the journal and in the copy of the index the transaction reads its writes from the start, and the index gets the bytes at the
commit. The elements are SoilReferencingItem, the index is on #targetKeys: an entry for each target of an item, keyed by the part
of the target, see SoilTransaction>>#keyPartOf:, and a field, then the primary key of the item. The test of what the transaction
finds before the commit, and of what it writes at the commit.
"
Class {
	#name : #SoilLateKeyInCopyTest,
	#superclass : #TestCase,
	#instVars : [
		'soil'
	],
	#category : #'Soil-Core-Tests-Index'
}

{ #category : #helpers }
SoilLateKeyInCopyTest >> addItem: anItem in: aTransaction [
	SoilReferencingItem current: aTransaction.
	aTransaction root add: anItem.
	^ anItem
]

{ #category : #helpers }
SoilLateKeyInCopyTest >> commitAndIndexEntriesOf: aTransaction [
	"commits the transaction and answers the journal entries it wrote to the derived index, as they are after the commit"
	| id journal |
	id := (aTransaction root indexFor: #targetKeys) id.
	journal := aTransaction journal.
	aTransaction commit.
	^ journal entries select: [ :each |
		(each isKindOf: SoilIndexJournalEntry) and: [ each id = id ] ]
]

{ #category : #helpers }
SoilLateKeyInCopyTest >> committedCollection [
	| tx |
	tx := soil newTransaction.
	tx root: self newCollection.
	tx commit
]

{ #category : #helpers }
SoilLateKeyInCopyTest >> committedCollectionWithEntries: aNumber [
	"a collection with aNumber items that have no target, and aNumber more that refer to one each: aNumber entries"
	| tx |
	tx := soil newTransaction.
	tx root: self newCollection.
	1 to: aNumber do: [ :each |
		self addItem: (SoilReferencingItem id: 'c' , (each printPaddedWith: $0 to: 4)) in: tx ].
	tx commit.
	tx := soil newTransaction.
	1 to: aNumber do: [ :each |
		self
			addItem: (SoilReferencingItem
				id: 'd' , (each printPaddedWith: $0 to: 4)
				targets: { self itemIn: tx id: 'c' , (each printPaddedWith: $0 to: 4) })
			in: tx ].
	tx commit
]

{ #category : #helpers }
SoilLateKeyInCopyTest >> continueWithAHolderThatMovesAndOneThatIsNewIn: aTransaction targets: anArray holder: aHolder [
	"what a transaction does after #commitAndContinue with the entries it wrote under late keys: moves the holder to the
	other target, adds a holder of the first one, asks the index and commits. A new transaction sees the entries as they are"
	| tx |
	aHolder targets: { anArray last }.
	aTransaction root update: aHolder.
	self addItem: (SoilReferencingItem id: 'i' targets: { anArray first }) in: aTransaction.
	self assert: (self holdersOf: anArray first in: aTransaction) equals: #( 'i' ).
	self assert: (self holdersOf: anArray last in: aTransaction) equals: #( 'h' ).
	self assert: (self entriesOf: aTransaction) equals: 2.
	aTransaction commit.
	tx := soil newTransaction.
	self assert: (self entriesOf: tx) equals: 2.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #( 'i' ).
	self assert: (self holdersOf: (self itemIn: tx id: 'b') in: tx) equals: #( 'h' ).
	tx abort
]

{ #category : #helpers }
SoilLateKeyInCopyTest >> derivedIn: aTransaction [
	^ aTransaction root indexFor: #targetKeys
]

{ #category : #helpers }
SoilLateKeyInCopyTest >> entriesOf: aTransaction [
	"the number of entries the index of the collection holds in the transaction"
	^ (self derivedIn: aTransaction) newIterator size
]

{ #category : #helpers }
SoilLateKeyInCopyTest >> holdersOf: aTarget in: aTransaction [
	"the ids of the items that refer to aTarget, by the index"
	| key |
	key := SoilCompositeKey parts: { aTransaction keyPartOf: aTarget. aTarget field }.
	^ (((self derivedIn: aTransaction) find: key) collect: [ :each | each id ]) asArray
]

{ #category : #helpers }
SoilLateKeyInCopyTest >> indexEntriesOf: aTransaction [
	"the journal entries of the transaction that write to the derived index"
	| id |
	id := (self derivedIn: aTransaction) id.
	^ aTransaction journal entries select: [ :each |
		(each isKindOf: SoilIndexJournalEntry) and: [ each id = id ] ]
]

{ #category : #helpers }
SoilLateKeyInCopyTest >> itemIn: aTransaction id: anId [
	^ aTransaction root values detect: [ :each | each id = anId ]
]

{ #category : #helpers }
SoilLateKeyInCopyTest >> keyOf: anItem for: aTarget in: aTransaction [
	"the key of the entry of anItem for aTarget as the collection builds it"
	| collection |
	collection := aTransaction root.
	^ (self derivedIn: aTransaction)
		keyForValue: (SoilCompositeKey parts: { aTransaction keyPartOf: aTarget. aTarget field })
		primaryKey: (collection primaryKeyBytesOf: anItem)
]

{ #category : #helpers }
SoilLateKeyInCopyTest >> newCollection [
	^ SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		addIndex: (SoilDerivedIndex multiKeySelector: #targetKeys keySize: 24);
		yourself
]

{ #category : #helpers }
SoilLateKeyInCopyTest >> newCollectionWithoutIndex [
	^ SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		yourself
]

{ #category : #helpers }
SoilLateKeyInCopyTest >> objectIdOf: anItem in: aTransaction [
	anItem isSoilProxy ifTrue: [ ^ anItem objectId ].
	^ aTransaction objectIndex at: anItem ifPresent: [ :record | record objectId ]
]

{ #category : #helpers }
SoilLateKeyInCopyTest >> rawKeysOf: aTransaction [
	"the keys the copy of the index holds, in the order of its pages"
	| keys |
	keys := OrderedCollection new.
	(self derivedIn: aTransaction) index newIterator associationsDo: [ :each | keys add: each key ].
	^ keys
]

{ #category : #running }
SoilLateKeyInCopyTest >> setUp [
	super setUp.
	soil := Soil path: 'soil-tests'.
	soil
		destroy;
		initializeFilesystem
]

{ #category : #running }
SoilLateKeyInCopyTest >> tearDown [
	SoilReferencingItem current: nil.
	soil ifNotNil: [ soil close ].
	super tearDown
]

{ #category : #tests }
SoilLateKeyInCopyTest >> testACollectionAndItsIndexThatAreNewLoseTheEntryOfAHolderThatLetsGoAfterACommitAndContinue [
	| tx a holder |
	tx := soil newTransaction.
	tx root: self newCollection.
	a := self addItem: (SoilReferencingItem id: 'a') in: tx.
	holder := self addItem: (SoilReferencingItem id: 'h' targets: { a }) in: tx.
	tx commitAndContinue.
	holder targets: #().
	tx root update: holder.
	self assert: (self entriesOf: tx) equals: 0.
	self addItem: (SoilReferencingItem id: 'i' targets: { a }) in: tx.
	self assert: (self holdersOf: a in: tx) equals: #( 'i' ).
	tx commit.
	tx := soil newTransaction.
	self assert: (self entriesOf: tx) equals: 1.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #( 'i' ).
	tx abort
]

{ #category : #tests }
SoilLateKeyInCopyTest >> testACollectionAndItsIndexThatAreNewWithTheirTargetsKeepTheirEntriesAfterACommitAndContinue [
	| tx a b holder |
	tx := soil newTransaction.
	tx root: self newCollection.
	a := self addItem: (SoilReferencingItem id: 'a') in: tx.
	b := self addItem: (SoilReferencingItem id: 'b') in: tx.
	holder := self addItem: (SoilReferencingItem id: 'h' targets: { a }) in: tx.
	self assert: (self entriesOf: tx) equals: 1.
	tx commitAndContinue.
	"the index is new in this transaction: the entries are the ones of the commit, found by the ids now"
	self assert: (self holdersOf: a in: tx) equals: #( 'h' ).
	self continueWithAHolderThatMovesAndOneThatIsNewIn: tx targets: { a. b } holder: holder
]

{ #category : #tests }
SoilLateKeyInCopyTest >> testACommitThatFailsAfterTheLocksAbortsTheTransactionAndLeavesNoEntry [
	| tx target |
	self committedCollection.
	tx := soil newTransaction.
	target := self addItem: (SoilReferencingItem id: 'a') in: tx.
	self addItem: (SoilReferencingItem id: 'h' targets: { target }) in: tx.
	self assert: (self entriesOf: tx) equals: 1.
	"the checks of the commit fail: the ids of the new objects are given by then and the journal holds the late key"
	tx addCommitValidation: SoilFailOnceValidation new.
	self should: [ tx commit ] raise: SoilIndexHasConcurrentChange.
	self assert: tx isAborted.
	"nothing is written, the database opens again and no transaction finds an entry or an item"
	self assert: soil control databaseVersion equals: 1.
	soil close.
	soil := Soil path: 'soil-tests'.
	soil open.
	tx := soil newTransaction.
	self assert: (self entriesOf: tx) equals: 0.
	self assert: tx root values isEmpty.
	tx abort
]

{ #category : #tests }
SoilLateKeyInCopyTest >> testACommitWritesTheEntryWithItsBytesToTheIndexAndTheJournal [
	| tx target holder entries expected id |
	self committedCollection.
	tx := soil newTransaction.
	target := self addItem: (SoilReferencingItem id: 'a') in: tx.
	holder := self addItem: (SoilReferencingItem id: 'h' targets: { target }) in: tx.
	"in the journal as a late key"
	entries := self indexEntriesOf: tx.
	self assert: entries size equals: 1.
	self assert: entries first key class equals: SoilLateKey.
	self deny: entries first key isResolved.
	id := self objectIdOf: target in: tx.
	entries := self commitAndIndexEntriesOf: tx.
	self assert: entries size equals: 1.
	"after it, as the number of the bytes"
	tx := soil newTransaction.
	expected := ((id asByteArray , SoilReferencingItem new field , (tx root primaryKeyBytesForValue: 'h')) asByteArrayOfSize: 24) asInteger.
	self assert: entries first key equals: expected.
	self assert: entries first value isInitialized.
	"on disk"
	self
		assert: ((soil journal transactionJournalAt: tx readVersion) entries
			select: [ :each | (each isKindOf: SoilAddKeyEntry) and: [ each id = (self derivedIn: tx) id ] ]) first key
		equals: expected.
	"and in the index"
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #( 'h' ).
	self assert: ((self derivedIn: tx) index newIterator firstAssociation) key equals: expected.
	self assert: (self entriesOf: tx) equals: 1
]

{ #category : #tests }
SoilLateKeyInCopyTest >> testAHolderOfANewTargetThatLosesItBeforeTheCommitLeavesNothing [
	| tx target holder entries |
	self committedCollection.
	tx := soil newTransaction.
	target := self addItem: (SoilReferencingItem id: 'a') in: tx.
	holder := self addItem: (SoilReferencingItem id: 'h' targets: { target }) in: tx.
	self assert: (self entriesOf: tx) equals: 1.
	tx root remove: holder.
	"nothing is left in the copy"
	self assert: (self entriesOf: tx) equals: 0.
	self assert: (self rawKeysOf: tx) isEmpty.
	"the journal holds the add and the removal until it is normalized"
	self assert: (self indexEntriesOf: tx) size equals: 2.
	entries := self commitAndIndexEntriesOf: tx.
	self assert: entries isEmpty.
	tx := soil newTransaction.
	self assert: (self entriesOf: tx) equals: 0.
	self assert: tx root values size equals: 1
]

{ #category : #tests }
SoilLateKeyInCopyTest >> testAKeyBuiltAgainFindsTheEntryInTheCopy [
	| tx target holder key |
	self committedCollection.
	tx := soil newTransaction.
	target := self addItem: (SoilReferencingItem id: 'a') in: tx.
	holder := self addItem: (SoilReferencingItem id: 'h' targets: { target }) in: tx.
	key := self keyOf: holder for: target in: tx.
	self assert: key class equals: SoilLateKey.
	self assert: ((self derivedIn: tx) includesKey: key).
	self assert: ((self derivedIn: tx) holdsKey: key objectId: (self objectIdOf: holder in: tx)).
	"another holder of the same target is another key, the same holder of another target as well"
	self deny: ((self derivedIn: tx) includesKey: (self keyOf: target for: target in: tx)).
	self deny: ((self derivedIn: tx) holdsKey: key objectId: (self objectIdOf: target in: tx)).
	tx abort
]

{ #category : #tests }
SoilLateKeyInCopyTest >> testAnIndexAddedToAStoredCollectionWithItsNewTargetsKeepsItsEntriesAfterACommitAndContinue [
	| tx a b holder |
	tx := soil newTransaction.
	tx root: self newCollectionWithoutIndex.
	tx commit.
	tx := soil newTransaction.
	a := self addItem: (SoilReferencingItem id: 'a') in: tx.
	b := self addItem: (SoilReferencingItem id: 'b') in: tx.
	holder := self addItem: (SoilReferencingItem id: 'h' targets: { a }) in: tx.
	tx root addIndex: (SoilDerivedIndex multiKeySelector: #targetKeys keySize: 24).
	self assert: (self entriesOf: tx) equals: 1.
	tx commitAndContinue.
	self assert: (self holdersOf: a in: tx) equals: #( 'h' ).
	self continueWithAHolderThatMovesAndOneThatIsNewIn: tx targets: { a. b } holder: holder
]

{ #category : #tests }
SoilLateKeyInCopyTest >> testManyLateKeysSplitThePagesOfTheCopyAndAreAllThereAfterTheCommit [
	| tx raw late numbers holders |
	self committedCollectionWithEntries: 150.
	tx := soil newTransaction.
	holders := (1 to: 400) collect: [ :each | | target |
		target := self addItem: (SoilReferencingItem id: 'n' , (each printPaddedWith: $0 to: 4)) in: tx.
		self addItem: (SoilReferencingItem id: 'g' , (each printPaddedWith: $0 to: 4) targets: { target }) in: tx ].
	self assert: (self entriesOf: tx) equals: 550.
	"the copy has more than one page, the real keys come first, then the late ones in the order their targets were made"
	self assert: (self derivedIn: tx) index store pages size > 2.
	raw := self rawKeysOf: tx.
	self assert: raw size equals: 550.
	numbers := raw first: 150.
	late := raw allButFirst: 150.
	self assert: (numbers allSatisfy: [ :each | each isInteger ]).
	self assert: numbers asArray equals: numbers asSortedCollection asArray.
	self assert: (late allSatisfy: [ :each | each class == SoilLateKey ]).
	self assert: (late collect: [ :each | each numbers first ]) asArray equals: (late collect: [ :each | each numbers first ]) asSortedCollection asArray.
	"each of them is found again"
	holders do: [ :each |
		self assert: ((self derivedIn: tx) includesKey: (self keyOf: each for: (each targets first) in: tx)) ].
	tx commit.
	tx := soil newTransaction.
	self assert: (self entriesOf: tx) equals: 550.
	1 to: 400 do: [ :each |
		self
			assert: (self holdersOf: (self itemIn: tx id: 'n' , (each printPaddedWith: $0 to: 4)) in: tx)
			equals: { 'g' , (each printPaddedWith: $0 to: 4) } ].
	tx abort
]

{ #category : #tests }
SoilLateKeyInCopyTest >> testNewTargetsAfterACommitAndContinueGetTheirNumbersAgainAndAreAllThere [
	| tx a b holders numbers |
	self committedCollection.
	tx := soil newTransaction.
	a := self addItem: (SoilReferencingItem id: 'a') in: tx.
	holders := { self addItem: (SoilReferencingItem id: 'h1' targets: { a }) in: tx }.
	tx commitAndContinue.
	"the first target is stored now: it is found by the key made from its id"
	self assert: (self holdersOf: a in: tx) equals: #( 'h1' ).
	b := self addItem: (SoilReferencingItem id: 'b') in: tx.
	holders := holders , { self addItem: (SoilReferencingItem id: 'h2' targets: { b }) in: tx }.
	holders := holders , { self addItem: (SoilReferencingItem id: 'h3' targets: { b. a }) in: tx }.
	"the count began again: b has the first number of this stretch of the transaction"
	numbers := (self rawKeysOf: tx) select: [ :each | each class == SoilLateKey ] thenCollect: [ :each | each numbers first ].
	self assert: numbers asSet asArray equals: #( 1 ).
	self assert: (self entriesOf: tx) equals: 4.
	self assert: (self holdersOf: a in: tx) equals: #( 'h1' 'h3' ).
	tx commit.
	tx := soil newTransaction.
	self assert: (self entriesOf: tx) equals: 4.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #( 'h1' 'h3' ).
	self assert: (self holdersOf: (self itemIn: tx id: 'b') in: tx) equals: #( 'h2' 'h3' ).
	tx abort
]

{ #category : #tests }
SoilLateKeyInCopyTest >> testTwoNewTargetsAreTwoEntries [
	| tx a b entries |
	self committedCollection.
	tx := soil newTransaction.
	a := self addItem: (SoilReferencingItem id: 'a') in: tx.
	b := self addItem: (SoilReferencingItem id: 'b') in: tx.
	self addItem: (SoilReferencingItem id: 'h' targets: { a. b }) in: tx.
	self assert: (self entriesOf: tx) equals: 2.
	self assert: (self rawKeysOf: tx) asSet size equals: 2.
	entries := self commitAndIndexEntriesOf: tx.
	self assert: entries size equals: 2.
	self assert: (entries collect: [ :each | each key ]) asSet size equals: 2.
	tx := soil newTransaction.
	self assert: (self entriesOf: tx) equals: 2.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #( 'h' ).
	self assert: (self holdersOf: (self itemIn: tx id: 'b') in: tx) equals: #( 'h' ).
	tx abort
]

{ #category : #tests }
SoilLateKeyInCopyTest >> testTwoTransactionsWithNewTargetsEachCommitAndTheirNumbersDoNotMix [
	| first second a b |
	self committedCollection.
	first := soil newTransaction.
	second := soil newTransaction.
	a := self addItem: (SoilReferencingItem id: 'a') in: first.
	self addItem: (SoilReferencingItem id: 'h1' targets: { a }) in: first.
	b := self addItem: (SoilReferencingItem id: 'b') in: second.
	self addItem: (SoilReferencingItem id: 'h2' targets: { b }) in: second.
	"both have a target with the number 1, and their keys are late keys of their own copies"
	self assert: (self rawKeysOf: first) first numbers equals: #( 1 ).
	self assert: (self rawKeysOf: second) first numbers equals: #( 1 ).
	self assert: (self entriesOf: first) equals: 1.
	self assert: (self entriesOf: second) equals: 1.
	first commit.
	second commit.
	first := soil newTransaction.
	self assert: (self entriesOf: first) equals: 2.
	self assert: (self holdersOf: (self itemIn: first id: 'a') in: first) equals: #( 'h1' ).
	self assert: (self holdersOf: (self itemIn: first id: 'b') in: first) equals: #( 'h2' ).
	first abort
]
