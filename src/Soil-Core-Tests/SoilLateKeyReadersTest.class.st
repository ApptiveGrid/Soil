"
Who reads a late key, as a number or as bytes, before the ids are set. Each test is one reader of the copy of the index or of
the journal of the transaction and states what it does when it meets a late key: the readers that go through the page by
comparison work, the ones that want the bytes of the key fail loudly.
"
Class {
	#name : #SoilLateKeyReadersTest,
	#superclass : #SoilLateKeyInCopyTest,
	#category : #'Soil-Core-Tests-Index'
}

{ #category : #helpers }
SoilLateKeyReadersTest >> collectionWithALateEntryAndOldOnesIn: aTransaction [
	"adds an item that refers to a new target, and one that refers to the committed item c0001. Answers the two"
	| target |
	target := self addItem: (SoilReferencingItem id: 'n1') in: aTransaction.
	^ {
		self addItem: (SoilReferencingItem id: 'g1' targets: { target }) in: aTransaction.
		self addItem: (SoilReferencingItem id: 'g2' targets: { self itemIn: aTransaction id: 'c0001' }) in: aTransaction }
]

{ #category : #tests }
SoilLateKeyReadersTest >> testAPortionOfTheBuildInTheTransactionOfTheNewTargetsKeepsEveryEntry [
	| tx old new more |
	tx := soil newTransaction.
	tx root: (SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		yourself).
	old := self addItem: (SoilReferencingItem id: 'a') in: tx.
	1 to: 4 do: [ :each |
		self addItem: (SoilReferencingItem id: 'h' , each printString targets: { old }) in: tx ].
	tx commit.
	tx := soil newTransaction.
	tx root addIndexInBackground: (SoilDerivedIndex multiKeySelector: #targetKeys keySize: 24).
	tx commit.
	"one transaction with a new target and a holder of it, which builds the next portion as well"
	tx := soil newTransaction.
	new := self addItem: (SoilReferencingItem id: 'b') in: tx.
	self addItem: (SoilReferencingItem id: 'g1' targets: { new }) in: tx.
	more := tx root buildNextPortionOf: (tx root indexFor: #targetKeys) size: 2.
	self assert: more.
	self assert: (self rawKeysOf: tx) last class equals: SoilLateKey.
	tx commit.
	[ more ] whileTrue: [
		tx := soil newTransaction.
		more := tx root buildNextPortionOf: (tx root indexFor: #targetKeys) size: 2.
		tx commit ].
	tx := soil newTransaction.
	self deny: (tx root indexFor: #targetKeys) isBuilding.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #( 'h1' 'h2' 'h3' 'h4' ).
	self assert: (self holdersOf: (self itemIn: tx id: 'b') in: tx) equals: #( 'g1' ).
	self assert: (self entriesOf: tx) equals: 5.
	tx abort
]

{ #category : #tests }
SoilLateKeyReadersTest >> testAQueryForTheValueOfANewTargetIsNotSupportedButTheOrderWouldAllowIt [
	| tx derived a b numbers |
	self committedCollection.
	tx := soil newTransaction.
	derived := self derivedIn: tx.
	a := self addItem: (SoilReferencingItem id: 'a') in: tx.
	b := self addItem: (SoilReferencingItem id: 'b') in: tx.
	"the holders are added alternately"
	self addItem: (SoilReferencingItem id: 'h1' targets: { a }) in: tx.
	self addItem: (SoilReferencingItem id: 'h2' targets: { b }) in: tx.
	self addItem: (SoilReferencingItem id: 'h3' targets: { a }) in: tx.
	self addItem: (SoilReferencingItem id: 'h4' targets: { b }) in: tx.
	"the range of a value is made from its bytes, which a new target has not got"
	self
		should: [ derived queryFor: (SoilCompositeKey parts: { tx keyPartOf: a. a field }) ]
		raise: SoilUnsupportedError.
	"but the keys of one target stand together"
	numbers := (self rawKeysOf: tx) collect: [ :each | each numbers first ].
	self assert: numbers size equals: 4.
	self assert: numbers asArray equals: numbers asSortedCollection asArray.
	self assert: (numbers copyFrom: 1 to: 2) asSet size equals: 1.
	self assert: (numbers copyFrom: 3 to: 4) asSet size equals: 1.
	self assert: numbers first ~= numbers last.
	tx abort
]

{ #category : #tests }
SoilLateKeyReadersTest >> testAReaderDoesNotSeeWhatAnotherWriterCommittedAndSeesItsOwnLateEntries [
	| reader writer |
	self committedCollectionWithEntries: 3.
	reader := soil newTransaction.
	writer := soil newTransaction.
	self addItem: (SoilReferencingItem id: 'x1' targets: { self itemIn: writer id: 'c0002' }) in: writer.
	writer commit.
	self collectionWithALateEntryAndOldOnesIn: reader.
	"the page the reader copies is newer than its read version: the entries of the writer are taken back through
	the journal, the late entries are not in it and stay"
	self assert: ((self derivedIn: reader) values collect: [ :each | each id ]) asArray equals: #( 'g2' 'd0001' 'd0002' 'd0003' 'g1' ).
	self assert: ((self derivedIn: reader) query backwards iterator upToEnd collect: [ :each | each id ]) asArray
		equals: #( 'g1' 'd0003' 'd0002' 'd0001' 'g2' ).
	reader commit.
	reader := soil newTransaction.
	self assert: ((self derivedIn: reader) values collect: [ :each | each id ]) asArray equals: #( 'g2' 'd0001' 'x1' 'd0002' 'd0003' 'g1' ).
	reader abort
]

{ #category : #tests }
SoilLateKeyReadersTest >> testAWalkThroughTheCopyMeetsTheLateEntriesBehindTheRealOnes [
	| tx derived query |
	self committedCollectionWithEntries: 3.
	tx := soil newTransaction.
	derived := self derivedIn: tx.
	self collectionWithALateEntryAndOldOnesIn: tx.
	"g2 is behind c0001 as well, so before d0001: its primary key is shorter. g1 is late, so it is last"
	self assert: derived newIterator size equals: 5.
	self assert: (derived values collect: [ :each | each id ]) asArray equals: #( 'g2' 'd0001' 'd0002' 'd0003' 'g1' ).
	query := derived query.
	self assert: (query iterator upToEnd collect: [ :each | each id ]) asArray equals: #( 'g2' 'd0001' 'd0002' 'd0003' 'g1' ).
	self assert: (query backwards iterator upToEnd collect: [ :each | each id ]) asArray equals: #( 'g1' 'd0003' 'd0002' 'd0001' 'g2' ).
	self assert: derived query count equals: 5.
	"a query for the value of a committed target meets none of them"
	self
		assert: ((derived queryFor: (SoilCompositeKey parts: { (self itemIn: tx id: 'c0001') objectId. SoilReferencingItem new field }))
			iterator upToEnd collect: [ :each | each id ]) asArray
		equals: #( 'g2' 'd0001' ).
	tx abort
]

{ #category : #tests }
SoilLateKeyReadersTest >> testAnIndexThatIsAddedInTheTransactionOfTheNewTargetsIsBuiltWithLateKeys [
	| tx target entries |
	tx := soil newTransaction.
	tx root: (SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		yourself).
	target := self addItem: (SoilReferencingItem id: 'a') in: tx.
	self addItem: (SoilReferencingItem id: 'h' targets: { target }) in: tx.
	tx root addIndex: (SoilDerivedIndex multiKeySelector: #targetKeys keySize: 24).
	self assert: (self entriesOf: tx) equals: 1.
	self assert: (self rawKeysOf: tx) first class equals: SoilLateKey.
	entries := self indexEntriesOf: tx.
	self assert: entries size equals: 1.
	tx commit.
	tx := soil newTransaction.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #( 'h' ).
	tx abort
]

{ #category : #tests }
SoilLateKeyReadersTest >> testAnUpdateOfAHolderBeforeTheCommitMovesTheLateEntry [
	| tx a b old holder |
	self committedCollectionWithEntries: 1.
	tx := soil newTransaction.
	a := self addItem: (SoilReferencingItem id: 'a') in: tx.
	b := self addItem: (SoilReferencingItem id: 'b') in: tx.
	old := self itemIn: tx id: 'c0001'.
	holder := self addItem: (SoilReferencingItem id: 'h' targets: { a }) in: tx.
	"from a new target to another new one"
	holder targets: { b }.
	tx root update: holder.
	self assert: (self entriesOf: tx) equals: 2.
	"and on to a committed one"
	holder targets: { old }.
	tx root update: holder.
	self assert: (self entriesOf: tx) equals: 2.
	self assert: (self indexEntriesOf: tx) size equals: 5.
	tx commit.
	tx := soil newTransaction.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #().
	self assert: (self holdersOf: (self itemIn: tx id: 'b') in: tx) equals: #().
	self assert: (self holdersOf: (self itemIn: tx id: 'c0001') in: tx) equals: #( 'h' 'd0001' ).
	self assert: (self entriesOf: tx) equals: 2.
	tx abort
]

{ #category : #tests }
SoilLateKeyReadersTest >> testBackgroundBuildMeetsAWriterThatPutsANewTarget [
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
	self assert: (self entriesOf: tx) equals: 2.
	tx abort
]

{ #category : #tests }
SoilLateKeyReadersTest >> testBetweenTheCommitAndTheContinueTheCopyStillHoldsTheLateKey [
	| tx a holder |
	self committedCollection.
	tx := soil newTransaction.
	a := self addItem: (SoilReferencingItem id: 'a') in: tx.
	holder := self addItem: (SoilReferencingItem id: 'h' targets: { a }) in: tx.
	"what #commitAndContinue does, in its parts"
	tx basicCommit.
	soil checkpoint.
	self assert: (self rawKeysOf: tx) first class equals: SoilLateKey.
	self assert: (self rawKeysOf: tx) first isResolved.
	"the key has its bytes now, and the copy does not find it by them, nor by anything else of the number"
	self should: [ self holdersOf: a in: tx ] raise: KeyNotFound.
	tx continue.
	self assert: (self rawKeysOf: tx) first isInteger.
	self assert: (self holdersOf: a in: tx) equals: #( 'h' ).
	holder targets: #().
	tx root update: holder.
	self assert: (self entriesOf: tx) equals: 0.
	tx commit
]

{ #category : #tests }
SoilLateKeyReadersTest >> testCommitAndContinueThenUpdateAndAddWorksBecauseTheCopyIsMadeAgain [
	| tx a b holder |
	self committedCollection.
	tx := soil newTransaction.
	a := self addItem: (SoilReferencingItem id: 'a') in: tx.
	b := self addItem: (SoilReferencingItem id: 'b') in: tx.
	holder := self addItem: (SoilReferencingItem id: 'h' targets: { a }) in: tx.
	tx commitAndContinue.
	holder targets: { b }.
	tx root update: holder.
	self addItem: (SoilReferencingItem id: 'i' targets: { a }) in: tx.
	self assert: (self rawKeysOf: tx) size equals: 2.
	self assert: ((self rawKeysOf: tx) allSatisfy: [ :each | each isInteger ]).
	tx commit.
	tx := soil newTransaction.
	self assert: (self holdersOf: (self itemIn: tx id: 'a') in: tx) equals: #( 'i' ).
	self assert: (self holdersOf: (self itemIn: tx id: 'b') in: tx) equals: #( 'h' ).
	tx abort
]

{ #category : #tests }
SoilLateKeyReadersTest >> testTheJournalEntryOfALateKeyAnswersItsKeyButNotItsAddressOrItsBytesBeforeTheCommit [
	| tx entry |
	self committedCollection.
	tx := soil newTransaction.
	self addItem: (SoilReferencingItem id: 'h' targets: { self addItem: (SoilReferencingItem id: 'a') in: tx }) in: tx.
	entry := (self indexEntriesOf: tx) first.
	self assert: entry key class equals: SoilLateKey.
	self assert: entry printString isNotEmpty.
	"the inspector of a journal shows #address, the journal file is written from #asByteArray of the key"
	self should: [ entry address ] raise: SoilUnsupportedError.
	self should: [ entry key asByteArray ] raise: SoilUnsupportedError.
	tx abort
]

{ #category : #tests }
SoilLateKeyReadersTest >> testThePositionOfAHitOnALateEntryIsAnErrorUntilTheIdsAreSet [
	| tx derived holders iterator |
	self committedCollectionWithEntries: 3.
	tx := soil newTransaction.
	derived := self derivedIn: tx.
	holders := self collectionWithALateEntryAndOldOnesIn: tx.
	iterator := derived query iterator.
	4 timesRepeat: [ iterator next ].
	self assert: iterator position size equals: 24.
	self assert: iterator next id equals: 'g1'.
	"a position and the attribute of a hit need the bytes of its whole key"
	self should: [ iterator position ] raise: SoilUnsupportedError.
	self should: [ iterator attributeOf: holders first ] raise: SoilUnsupportedError.
	tx abort
]
