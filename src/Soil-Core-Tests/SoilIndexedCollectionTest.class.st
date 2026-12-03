Class {
	#name : #SoilIndexedCollectionTest,
	#superclass : #TestCase,
	#instVars : [
		'soil',
		'counter'
	],
	#category : #'Soil-Core-Tests-Index'
}

{ #category : #helpers }
SoilIndexedCollectionTest >> committedCollectionWith: aCollectionOfPersons [
	"the persons added and committed, answers nothing"
	| tx |
	tx := soil newTransaction.
	tx root: self newCollection.
	aCollectionOfPersons do: [ :each | tx root add: each ].
	tx commit
]

{ #category : #helpers }
SoilIndexedCollectionTest >> idsFound: aValue in: aTransaction by: aSelector [
	^ ((aTransaction root indexFor: aSelector) find: aValue) collect: [ :each | each id ]
]

{ #category : #helpers }
SoilIndexedCollectionTest >> keyTakenIn: aBlock [
	"the SoilKeyAlreadyPresent aBlock signals, fails when it signals none"
	^ [ aBlock value.
		self fail: 'the key should have been refused'.
		nil ]
		on: SoilKeyAlreadyPresent
		do: [ :error | error ]
]

{ #category : #helpers }
SoilIndexedCollectionTest >> newCollection [
	^ SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		addIndex: (SoilDerivedIndex selector: #lastName);
		addIndex: (SoilDerivedIndex selector: #firstName);
		yourself
]

{ #category : #helpers }
SoilIndexedCollectionTest >> newPersonNamed: firstName surname: lastName [
	"the primary key is made up, ascending in the order the persons are made"
	counter := (counter ifNil: [ 0 ]) + 1.
	^ (self newPersonNamed: firstName surname: lastName id: 'p' , counter printString)
]

{ #category : #helpers }
SoilIndexedCollectionTest >> newPersonNamed: firstName surname: lastName id: anId [
	^ SoilPerson new
		firstName: firstName;
		lastName: lastName;
		id: anId;
		yourself
]

{ #category : #accessing }
SoilIndexedCollectionTest >> path [
	^ 'soil-tests'
]

{ #category : #helpers }
SoilIndexedCollectionTest >> personIn: aTransaction id: anId [
	^ aTransaction root values detect: [ :each | each id = anId ]
]

{ #category : #running }
SoilIndexedCollectionTest >> setUp [
	super setUp.
	soil := Soil path: self path.
	soil
		destroy;
		initializeFilesystem
]

{ #category : #running }
SoilIndexedCollectionTest >> tearDown [
	soil ifNotNil: [
		soil close ].
	super tearDown
]

{ #category : #tests }
SoilIndexedCollectionTest >> testAddedObjectIsFoundInAllIndexes [
	| tx tx2 |
	tx := soil newTransaction.
	tx root: self newCollection.
	tx root add: (self newPersonNamed: 'John' surname: 'Doe').
	tx commit.

	tx2 := soil newTransaction.
	self
		assert: ((tx2 root indexFor: #lastName) values collect: [ :each | each lastName ]) asArray
		equals: #( 'Doe' ).
	self
		assert: ((tx2 root indexFor: #firstName) values collect: [ :each | each firstName ]) asArray
		equals: #( 'John' ).
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testAddingAnUnindexableValueIsAnErrorThatNamesIndexAndValue [
	| tx message |
	tx := soil newTransaction.
	tx root: self newCollection.
	message := [ tx root add: (self newPersonNamed: 'John' surname: nil). nil ]
		on: SoilUnsupportedError
		do: [ :error | error messageText ].
	self assert: message equals: 'derived index on #lastName: nil cannot be indexed, let the getter answer a substitute value'.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testAnotherElementUnderThePrimaryKeyIsNotTheElement [
	| tx |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.
	tx := soil newTransaction.
	self
		should: [ tx root remove: (self newPersonNamed: 'Jane' surname: 'Roe' id: 'p1') ]
		raise: SoilKeyNotPresent.
	self assert: tx root values size equals: 1.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testChangedKeyAttributeWithoutUpdateIsRefusedAndRemovesNothing [
	| tx person error |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	person lastName: 'Changed'.
	error := [ tx root remove: person. nil ] on: SoilKeyNotPresent do: [ :e | e ].
	self assert: error notNil.
	self assert: error indexSelector equals: #lastName.
	self assert: error elementId equals: 'p1'.
	"nothing removed, the primary and the first name index still hold the element"
	self assert: tx root values size equals: 1.
	self assert: ((tx root indexFor: #firstName) find: 'John') size equals: 1.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testChangedPrimaryKeyMovesTheElementInEveryIndex [
	| tx tx2 first |
	self committedCollectionWith: {
		self newPersonNamed: 'John' surname: 'Doe' id: 'p1'.
		self newPersonNamed: 'Jane' surname: 'Doe' id: 'p5'.
		self newPersonNamed: 'Jim' surname: 'Doe' id: 'p9' }.

	tx := soil newTransaction.
	first := self personIn: tx id: 'p1'.
	first id: 'p7'.
	tx root update: first.
	tx commit.

	tx2 := soil newTransaction.
	self
		assert: ((tx2 root values collect: [ :each | each id ]) asSortedCollection asArray)
		equals: #( 'p5' 'p7' 'p9' ).
	"same attribute: the order of the new primary keys"
	self assert: (self idsFound: 'Doe' in: tx2 by: #lastName) asArray equals: #( 'p5' 'p7' 'p9' ).
	self assert: (self idsFound: 'John' in: tx2 by: #firstName) asArray equals: #( 'p7' ).
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testDerivedIndexNeedsRoomBesideThePrimaryKey [
	| collection |
	collection := SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 12; maxLevel: 16; yourself) selector: #id;
		yourself.
	self
		should: [ collection addIndex: (SoilDerivedIndex selector: #lastName keySize: 12) ]
		raise: SoilUnsupportedError.
	self shouldnt: [ collection addIndex: (SoilDerivedIndex selector: #lastName keySize: 13) ] raise: Error
]

{ #category : #tests }
SoilIndexedCollectionTest >> testEachIndexIsKeyedByItsOwnSelector [
	"looked up by value, not by position: the order the values come back in says
	nothing about which key they were stored under"
	| tx tx2 |
	tx := soil newTransaction.
	tx root: self newCollection.
	tx root
		add: (self newPersonNamed: 'Zoe' surname: 'Adams');
		add: (self newPersonNamed: 'Alice' surname: 'Zimmer').
	tx commit.

	tx2 := soil newTransaction.
	self
		assert: ((tx2 root indexFor: #lastName) find: 'Adams')
			asArray first firstName
		equals: 'Zoe'.
	self
		assert: ((tx2 root indexFor: #firstName) find: 'Alice')
			asArray first lastName
		equals: 'Zimmer'.
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testElementAddedAndRemovedInOneTransactionIsNowhere [
	| tx tx2 person |
	tx := soil newTransaction.
	tx root: self newCollection.
	person := self newPersonNamed: 'John' surname: 'Doe' id: 'p1'.
	tx root add: person.
	tx root remove: person.
	self assert: tx root values isEmpty.
	tx commit.

	tx2 := soil newTransaction.
	self assert: tx2 root values isEmpty.
	self assert: ((tx2 root indexFor: #lastName) find: 'Doe') isEmpty.
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testEqualAttributesAnswerInPrimaryKeyOrder [
	| tx tx2 |
	tx := soil newTransaction.
	tx root: self newCollection.
	#( 'p3' 'p1' 'p2' ) do: [ :id |
		tx root add: (self newPersonNamed: 'N' , id surname: 'Doe' id: id) ].
	tx commit.

	tx2 := soil newTransaction.
	self
		assert: (((tx2 root indexFor: #lastName) find: 'Doe') collect: [ :each | each id ]) asArray
		equals: #( 'p1' 'p2' 'p3' ).
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testFindAnswersEveryObjectWithTheSameValue [
	| tx tx2 |
	tx := soil newTransaction.
	tx root: self newCollection.
	tx root
		add: (self newPersonNamed: 'John' surname: 'Doe');
		add: (self newPersonNamed: 'Jane' surname: 'Doe');
		add: (self newPersonNamed: 'Jim' surname: 'Doer').
	tx commit.

	tx2 := soil newTransaction.
	self
		assert: ((tx2 root indexFor: #lastName) find: 'Doe') size
		equals: 2.
	self
		assert: (((tx2 root indexFor: #lastName) find: 'Doe') collect: [ :each | each firstName ]) asSortedCollection asArray
		equals: #( 'Jane' 'John' ).
	self assert: ((tx2 root indexFor: #lastName) find: 'Do') isEmpty.
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testFindStaysWithinTheValueAfterReopen [
	| tx tx2 |
	tx := soil newTransaction.
	tx root: self newCollection.
	tx root
		add: (self newPersonNamed: 'A' surname: 'aa');
		add: (self newPersonNamed: 'B' surname: 'b').
	tx commit.
	soil reopen.

	tx2 := soil newTransaction.
	self assert: ((tx2 root indexFor: #lastName) find: 'aa') size equals: 1.
	self assert: ((tx2 root indexFor: #lastName) find: 'b') size equals: 1.
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testIdCanBeSetUntilConnected [
	| tx tx2 derived |
	tx := soil newTransaction.
	tx root: self newCollection.
	tx commit.
	soil reopen.

	tx2 := soil newTransaction.
	derived := tx2 root indexFor: #lastName.
	derived id: 'imported-id'.
	self assert: derived id equals: 'imported-id'.
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testIndexIsConnectedOnFirstUse [
	| tx tx2 derived |
	tx := soil newTransaction.
	tx root: self newCollection.
	tx root add: (self newPersonNamed: 'John' surname: 'Doe').
	tx commit.
	soil reopen.

	tx2 := soil newTransaction.
	derived := tx2 root indexFor: #lastName.
	self assert: (derived instVarNamed: 'index') isNil.
	self assert: derived values size equals: 1.
	self assert: (derived instVarNamed: 'index') isNotNil.
	"connected, the id is fixed"
	self should: [ derived id: 'other' ] raise: SoilUnsupportedError.
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testKeySizeIsSetPerIndex [
	| narrow wide |
	narrow := SoilDerivedIndex selector: #lastName keySize: 10.
	wide := SoilDerivedIndex selector: #firstName keySize: 24.
	self assert: narrow index keySize equals: 10.
	self assert: wide index keySize equals: 24.
	self assert: (SoilDerivedIndex selector: #id) index keySize equals: 16.
	self assert: (SoilDerivedIndex selector: #id) layout keySize equals: 16.
	self assert: narrow layout attributeSize equals: 2.
	self assert: (SoilDerivedIndex uniqueSelector: #id keySize: 10) layout attributeSize equals: 10.
	self assert: wide index valueSize equals: 8
]

{ #category : #tests }
SoilIndexedCollectionTest >> testNoDerivedIndexBeforeThePrimary [
	self
		should: [ SoilIndexedCollection new addIndex: (SoilDerivedIndex selector: #lastName) ]
		raise: SoilUnsupportedError
]

{ #category : #tests }
SoilIndexedCollectionTest >> testNoDerivedIndexOnThePrimaryKey [
	| collection |
	collection := self newCollection.
	self
		should: [ collection addIndex: (SoilDerivedIndex selector: #id) ]
		raise: SoilUnsupportedError
]

{ #category : #tests }
SoilIndexedCollectionTest >> testPrimaryKeyCanBeAddedAgainAfterRemoval [
	| tx tx2 |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx := soil newTransaction.
	tx root remove: (self personIn: tx id: 'p1').
	tx root add: (self newPersonNamed: 'Jim' surname: 'Poe' id: 'p1').
	self assert: ((tx root indexFor: #lastName) find: 'Poe') size equals: 1.
	tx commit.

	tx2 := soil newTransaction.
	tx2 root remove: (self personIn: tx2 id: 'p1').
	tx2 commit.
	tx := soil newTransaction.
	tx root add: (self newPersonNamed: 'Joe' surname: 'Moe' id: 'p1').
	tx commit.

	tx2 := soil newTransaction.
	self assert: (tx2 root values collect: [ :each | each lastName ]) asArray equals: #( 'Moe' ).
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testReaderWithAnOlderVersionStillFindsTheOldValue [
	| reader tx person |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	reader := soil newTransaction.
	reader root values.
	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	person lastName: 'Roe'.
	tx root update: person.
	tx commit.

	self assert: (self idsFound: 'Doe' in: reader by: #lastName) asArray equals: #( 'p1' ).
	self assert: (self idsFound: 'Roe' in: reader by: #lastName) isEmpty.
	reader abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testReaderWithAnOlderVersionStillSeesARemovedElement [
	| reader tx |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	reader := soil newTransaction.
	reader root values.
	tx := soil newTransaction.
	tx root remove: (self personIn: tx id: 'p1').
	tx commit.

	self assert: reader root values size equals: 1.
	self assert: ((reader root indexFor: #lastName) find: 'Doe') size equals: 1.
	reader abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testRemovedElementIsInNoIndexInTheTransactionAfterCommitAndAfterReopen [
	| tx tx2 tx3 |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1'. self newPersonNamed: 'Jane' surname: 'Roe' id: 'p2' }.

	tx := soil newTransaction.
	tx root remove: (self personIn: tx id: 'p1').
	self assert: (tx root values collect: [ :each | each id ]) asArray equals: #( 'p2' ).
	self assert: ((tx root indexFor: #lastName) find: 'Doe') isEmpty.
	self assert: ((tx root indexFor: #firstName) find: 'John') isEmpty.
	tx commit.

	tx2 := soil newTransaction.
	self assert: (tx2 root values collect: [ :each | each id ]) asArray equals: #( 'p2' ).
	self assert: ((tx2 root indexFor: #lastName) find: 'Doe') isEmpty.
	self assert: ((tx2 root indexFor: #firstName) find: 'John') isEmpty.
	tx2 abort.
	soil reopen.

	tx3 := soil newTransaction.
	self assert: tx3 root values size equals: 1.
	self assert: ((tx3 root indexFor: #lastName) find: 'Doe') isEmpty.
	self assert: ((tx3 root indexFor: #lastName) find: 'Roe') size equals: 1.
	tx3 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testRemovingAnElementThatWasNeverAddedIsRefused [
	| tx error |
	tx := soil newTransaction.
	tx root: self newCollection.
	error := [ tx root remove: (self newPersonNamed: 'John' surname: 'Doe' id: 'p9'). nil ]
		on: SoilKeyNotPresent
		do: [ :e | e ].
	self assert: error notNil.
	self assert: error indexSelector equals: #id.
	self assert: error elementId equals: 'p9'.
	self assert: error key equals: #[0 0 0 0 0 0 112 57].
	self assert: error messageText equals: 'derived index on #id holds no entry #[0 0 0 0 0 0 112 57] for the element ''p9'''.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testRemovingOneOfTwoElementsWithTheSameAttributeKeepsTheOther [
	| tx tx2 |
	self committedCollectionWith: {
		self newPersonNamed: 'John' surname: 'Doe' id: 'p1'.
		self newPersonNamed: 'Jane' surname: 'Doe' id: 'p2' }.

	tx := soil newTransaction.
	tx root remove: (self personIn: tx id: 'p1').
	tx commit.

	tx2 := soil newTransaction.
	self
		assert: (((tx2 root indexFor: #lastName) find: 'Doe') collect: [ :each | each id ]) asArray
		equals: #( 'p2' ).
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testSamePrimaryKeyAsACommittedElementIsRefused [
	| tx tx2 error |
	tx := soil newTransaction.
	tx root: self newCollection.
	tx root add: (self newPersonNamed: 'John' surname: 'Doe' id: 'p1').
	tx commit.

	tx2 := soil newTransaction.
	error := self keyTakenIn: [ tx2 root add: (self newPersonNamed: 'Jane' surname: 'Roe' id: 'p1') ].
	self assert: error indexSelector equals: #id.
	self assert: error value equals: 'p1'.
	self assert: ((tx2 root indexFor: #lastName) find: 'Roe') isEmpty.
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testSamePrimaryKeyInTwoTransactionsFailsTheSecondCommit [
	| tx1 tx2 |
	tx1 := soil newTransaction.
	tx1 root: self newCollection.
	tx1 commit.

	tx1 := soil newTransaction.
	tx2 := soil newTransaction.
	tx1 root add: (self newPersonNamed: 'John' surname: 'Doe' id: 'p1').
	tx2 root add: (self newPersonNamed: 'Jane' surname: 'Roe' id: 'p1').
	tx1 commit.
	self should: [ tx2 commit ] raise: SoilIndexHasConcurrentChange
]

{ #category : #tests }
SoilIndexedCollectionTest >> testSamePrimaryKeyTwiceInATransactionIsRefusedAndWritesNothing [
	| tx tx2 error |
	tx := soil newTransaction.
	tx root: self newCollection.
	tx root add: (self newPersonNamed: 'John' surname: 'Doe' id: 'p1').
	error := self keyTakenIn: [ tx root add: (self newPersonNamed: 'Jane' surname: 'Roe' id: 'p1') ].
	self assert: error indexSelector equals: #id.
	self assert: error value equals: 'p1'.
	tx commit.

	tx2 := soil newTransaction.
	self assert: tx2 root values size equals: 1.
	self assert: ((tx2 root indexFor: #lastName) find: 'Roe') isEmpty.
	self assert: ((tx2 root indexFor: #firstName) find: 'Jane') isEmpty.
	self assert: ((tx2 root indexFor: #lastName) find: 'Doe') size equals: 1.
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testSecondUpdateInOneTransactionAndChangingBack [
	| tx tx2 person |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	person lastName: 'Roe'.
	tx root update: person.
	person lastName: 'Poe'.
	tx root update: person.
	self assert: (self idsFound: 'Roe' in: tx by: #lastName) isEmpty.
	self assert: (self idsFound: 'Poe' in: tx by: #lastName) asArray equals: #( 'p1' ).
	person lastName: 'Doe'.
	tx root update: person.
	self assert: (self idsFound: 'Poe' in: tx by: #lastName) isEmpty.
	self assert: (self idsFound: 'Doe' in: tx by: #lastName) asArray equals: #( 'p1' ).
	tx commit.

	tx2 := soil newTransaction.
	self assert: (self idsFound: 'Doe' in: tx2 by: #lastName) asArray equals: #( 'p1' ).
	self assert: (self idsFound: 'Roe' in: tx2 by: #lastName) isEmpty.
	self assert: (self idsFound: 'Poe' in: tx2 by: #lastName) isEmpty.
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testSurvivesReopeningTheDatabase [
	| tx tx2 |
	tx := soil newTransaction.
	tx root: self newCollection.
	tx root add: (self newPersonNamed: 'John' surname: 'Doe').
	tx commit.
	"open the database again so nothing is served from cached index structures"
	soil reopen.

	tx2 := soil newTransaction.
	self assert: tx2 root values size equals: 1.
	self assert: tx2 root values first lastName equals: 'Doe'.
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testTheIndexIsKeptApartFromTheDerivedIndexes [
	| collection tx tx2 |
	collection := self newCollection.
	self assert: collection indexSelector equals: #id.
	self assert: (collection derivedIndexes collect: #selector) asArray equals: #( lastName firstName ).
	tx := soil newTransaction.
	tx root: collection.
	tx root
		add: (self newPersonNamed: 'John' surname: 'Doe');
		add: (self newPersonNamed: 'Jane' surname: 'Roe').
	tx commit.

	tx2 := soil newTransaction.
	self assert: tx2 root values size equals: 2.
	self assert: (tx2 root indexFor: #id) isNil.
	self assert: tx2 root indexSelector equals: #id.
	self assert: (tx2 root derivedIndexes collect: #selector) asArray equals: #( lastName firstName ).
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testTwoNewObjectsWithTheSameAttributeAreBothSeenInTheTransactionAfterCommitAndAfterReopen [
	| tx tx2 tx3 |
	tx := soil newTransaction.
	tx root: self newCollection.
	tx root
		add: (self newPersonNamed: 'John' surname: 'Doe');
		add: (self newPersonNamed: 'Jane' surname: 'Doe').
	self assert: ((tx root indexFor: #lastName) find: 'Doe') size equals: 2.
	tx commit.

	tx2 := soil newTransaction.
	self assert: ((tx2 root indexFor: #lastName) find: 'Doe') size equals: 2.
	tx2 abort.
	soil reopen.

	tx3 := soil newTransaction.
	self assert: ((tx3 root indexFor: #lastName) find: 'Doe') size equals: 2.
	tx3 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testTwoTransactionsRemovingTheSameElementConflictAtTheSecondCommit [
	| tx1 tx2 |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx1 := soil newTransaction.
	tx2 := soil newTransaction.
	tx1 root remove: (self personIn: tx1 id: 'p1').
	tx2 root remove: (self personIn: tx2 id: 'p1').
	tx1 commit.
	self should: [ tx2 commit ] raise: SoilIndexHasConcurrentChange
]

{ #category : #tests }
SoilIndexedCollectionTest >> testTwoTransactionsUpdatingTheSameElement [
	| tx1 tx2 person1 person2 error |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx1 := soil newTransaction.
	tx2 := soil newTransaction.
	person1 := self personIn: tx1 id: 'p1'.
	person2 := self personIn: tx2 id: 'p1'.
	person1 lastName: 'Roe'.
	tx1 root update: person1.
	person2 lastName: 'Poe'.
	tx2 root update: person2.
	tx1 commit.
	error := [ tx2 commit. nil ] on: SoilObjectHasConcurrentChange do: [ :e | e ].
	self assert: error notNil.
	self assert: error class equals: SoilObjectHasConcurrentChange
]

{ #category : #tests }
SoilIndexedCollectionTest >> testUniqueDerivedIndexRefusesASecondElementWithTheSameValue [
	| tx tx2 error |
	tx := soil newTransaction.
	tx root: (SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		addIndex: (SoilDerivedIndex uniqueSelector: #lastName keySize: 16);
		yourself).
	tx root add: (self newPersonNamed: 'John' surname: 'Doe').
	error := self keyTakenIn: [ tx root add: (self newPersonNamed: 'Jane' surname: 'Doe') ].
	self assert: error indexSelector equals: #lastName.
	self assert: error value equals: 'Doe'.
	self assert: error messageText equals: 'derived index on #lastName: another element has the value ''Doe'' already'.
	tx root add: (self newPersonNamed: 'Jane' surname: 'Roe').
	tx commit.

	tx2 := soil newTransaction.
	self assert: tx2 root values size equals: 2.
	self assert: ((tx2 root indexFor: #lastName) find: 'Doe') size equals: 1.
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testUpdateAfterAddInOneTransaction [
	| tx tx2 person |
	tx := soil newTransaction.
	tx root: self newCollection.
	person := self newPersonNamed: 'John' surname: 'Doe' id: 'p1'.
	tx root add: person.
	person lastName: 'Roe'.
	tx root update: person.
	self assert: (self idsFound: 'Doe' in: tx by: #lastName) isEmpty.
	self assert: (self idsFound: 'Roe' in: tx by: #lastName) asArray equals: #( 'p1' ).
	tx commit.

	tx2 := soil newTransaction.
	self assert: (self idsFound: 'Doe' in: tx2 by: #lastName) isEmpty.
	self assert: (self idsFound: 'Roe' in: tx2 by: #lastName) asArray equals: #( 'p1' ).
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testUpdateOfAnUnchangedElementWritesNothing [
	| tx person before |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	before := tx journal entries size.
	tx root update: person.
	self assert: tx journal entries size equals: before.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testUpdateToATakenPrimaryKeyIsRefusedAndChangesNothing [
	| tx person error |
	self committedCollectionWith: {
		self newPersonNamed: 'John' surname: 'Doe' id: 'p1'.
		self newPersonNamed: 'Jane' surname: 'Roe' id: 'p2' }.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	person id: 'p2'; lastName: 'Poe'.
	error := [ tx root update: person. nil ] on: SoilKeyAlreadyPresent do: [ :e | e ].
	self assert: error notNil.
	self assert: error indexSelector equals: #id.
	"the live object carries the new id, so the entries are counted"
	self assert: ((tx root indexFor: #lastName) find: 'Doe') size equals: 1.
	self assert: ((tx root indexFor: #lastName) find: 'Poe') isEmpty.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testUpdateToATakenValueOfAUniqueIndexIsRefusedAndChangesNothing [
	| tx person |
	tx := soil newTransaction.
	tx root: (SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		addIndex: (SoilDerivedIndex uniqueSelector: #lastName keySize: 16);
		addIndex: (SoilDerivedIndex selector: #firstName);
		yourself).
	tx root
		add: (self newPersonNamed: 'John' surname: 'Doe' id: 'p1');
		add: (self newPersonNamed: 'Jane' surname: 'Roe' id: 'p2').
	tx commit.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	person lastName: 'Roe'; firstName: 'Joe'.
	self should: [ tx root update: person ] raise: SoilKeyAlreadyPresent.
	self assert: ((tx root indexFor: #lastName) find: 'Doe') size equals: 1.
	self assert: ((tx root indexFor: #firstName) find: 'John') size equals: 1.
	self assert: ((tx root indexFor: #firstName) find: 'Joe') isEmpty.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testUpdateToAValueThatCannotBeIndexedWritesNothing [
	| tx person before |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	person firstName: 'Joe'; lastName: nil.
	before := tx journal entries size.
	self should: [ tx root update: person ] raise: SoilUnsupportedError.
	self assert: tx journal entries size equals: before.
	self assert: ((tx root indexFor: #firstName) find: 'John') size equals: 1.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testUpdateWithoutAnOldEntryIsRefused [
	| tx person |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx := soil newTransaction.
	self
		should: [ tx root update: (self newPersonNamed: 'Jane' surname: 'Roe' id: 'p3') ]
		raise: SoilKeyNotPresent.
	person := self personIn: tx id: 'p1'.
	tx root remove: person.
	person lastName: 'Roe'.
	self should: [ tx root update: person ] raise: SoilKeyNotPresent.
	self assert: tx root values isEmpty.
	self assert: ((tx root indexFor: #lastName) find: 'Roe') isEmpty.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testUpdatedCommittedElementIsFoundUnderTheNewValueOnly [
	| tx tx2 tx3 person |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	person lastName: 'Roe'.
	tx root update: person.
	self assert: (self idsFound: 'Doe' in: tx by: #lastName) isEmpty.
	self assert: (self idsFound: 'Roe' in: tx by: #lastName) asArray equals: #( 'p1' ).
	tx commit.

	tx2 := soil newTransaction.
	self assert: (self idsFound: 'Doe' in: tx2 by: #lastName) isEmpty.
	self assert: (self idsFound: 'Roe' in: tx2 by: #lastName) asArray equals: #( 'p1' ).
	self assert: (self idsFound: 'John' in: tx2 by: #firstName) asArray equals: #( 'p1' ).
	tx2 abort.
	soil reopen.

	tx3 := soil newTransaction.
	self assert: (self idsFound: 'Doe' in: tx3 by: #lastName) isEmpty.
	self assert: (self idsFound: 'Roe' in: tx3 by: #lastName) asArray equals: #( 'p1' ).
	tx3 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testUpdatingOneOfTwoNewObjectsMovesOnlyItsEntry [
	| tx tx2 first second |
	tx := soil newTransaction.
	tx root: self newCollection.
	first := self newPersonNamed: 'John' surname: 'Doe' id: 'p1'.
	second := self newPersonNamed: 'Jane' surname: 'Doe' id: 'p2'.
	tx root add: first; add: second.
	second lastName: 'Roe'.
	tx root update: second.
	self assert: (self idsFound: 'Doe' in: tx by: #lastName) asArray equals: #( 'p1' ).
	self assert: (self idsFound: 'Roe' in: tx by: #lastName) asArray equals: #( 'p2' ).
	tx commit.

	tx2 := soil newTransaction.
	self assert: (self idsFound: 'Doe' in: tx2 by: #lastName) asArray equals: #( 'p1' ).
	self assert: (self idsFound: 'Roe' in: tx2 by: #lastName) asArray equals: #( 'p2' ).
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionTest >> testValueThatCannotBeIndexedFailsBeforeAnythingIsWritten [
	| tx tx2 |
	tx := soil newTransaction.
	tx root: self newCollection.
	self
		should: [ tx root add: (self newPersonNamed: 'John' surname: nil) ]
		raise: SoilUnsupportedError.
	self
		should: [ tx root add: (self newPersonNamed: nil surname: 'Doe') ]
		raise: SoilUnsupportedError.
	tx commit.

	tx2 := soil newTransaction.
	self assert: tx2 root values isEmpty.
	tx2 abort
]
