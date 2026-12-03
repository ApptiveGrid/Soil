"
Tests for the memo a SoilIndexedCollection keeps of the keys it added in a transaction, see SoilCollectionKeyMemo.
The memo has to answer what the search of the journal of the transaction answered, the last add of a key for an
index and an element: #assertMemoMatchesJournalFor: asks both after every step.
"
Class {
	#name : #SoilIndexedCollectionKeyMemoTest,
	#superclass : #TestCase,
	#instVars : [
		'soil'
	],
	#category : #'Soil-Core-Tests-Index'
}

{ #category : #helpers }
SoilIndexedCollectionKeyMemoTest >> assertMemoMatchesJournalFor: aPerson in: aTransaction [
	"the memo and the search of the journal answer the same for every index. Answers the key of the primary"
	| collection objectId |
	collection := aTransaction root.
	objectId := collection objectIdOf: aPerson.
	({ collection index } , collection derivedIndexes) do: [ :each |
		self
			assert: (collection keyMemo at: each id objectId: objectId ifAbsent: [ nil ])
			equals: (self journalKeyIn: each of: objectId in: aTransaction) ]
]

{ #category : #helpers }
SoilIndexedCollectionKeyMemoTest >> committedCollectionWith: somePersons [
	| tx |
	tx := soil newTransaction.
	tx root: self newCollection.
	somePersons do: [ :each | tx root add: each ].
	tx commit
]

{ #category : #helpers }
SoilIndexedCollectionKeyMemoTest >> idsFound: aValue in: aTransaction by: aSelector [
	^ (((aTransaction root indexFor: aSelector) find: aValue) collect: [ :each | each id ]) asArray
]

{ #category : #helpers }
SoilIndexedCollectionKeyMemoTest >> journalKeyIn: anIndex of: anObjectId in: aTransaction [
	"the search the collection used to make: the key of the last entry the transaction added to anIndex
	for the element, or nil. A new element is told apart by the identity of its object id"
	^ (aTransaction journal entries reverse
		detect: [ :each |
			(each isKindOf: SoilAddKeyEntry) and: [
				each id = anIndex id and: [
					each value == anObjectId or: [
						anObjectId isInitialized and: [ each value = anObjectId ] ] ] ] ]
		ifNone: [ nil ])
		ifNotNil: [ :entry | entry key ]
]

{ #category : #helpers }
SoilIndexedCollectionKeyMemoTest >> newCollection [
	^ SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		addIndex: (SoilDerivedIndex selector: #lastName);
		addIndex: (SoilDerivedIndex selector: #firstName);
		yourself
]

{ #category : #helpers }
SoilIndexedCollectionKeyMemoTest >> newPersonNamed: firstName surname: lastName id: anId [
	^ SoilPerson new
		firstName: firstName;
		lastName: lastName;
		id: anId;
		yourself
]

{ #category : #helpers }
SoilIndexedCollectionKeyMemoTest >> personIn: aTransaction id: anId [
	^ aTransaction root values detect: [ :each | each id = anId ]
]

{ #category : #running }
SoilIndexedCollectionKeyMemoTest >> setUp [
	super setUp.
	soil := Soil path: 'soil-tests'.
	soil
		destroy;
		initializeFilesystem
]

{ #category : #running }
SoilIndexedCollectionKeyMemoTest >> tearDown [
	soil ifNotNil: [
		soil close ].
	super tearDown
]

{ #category : #tests }
SoilIndexedCollectionKeyMemoTest >> testAbortedTransactionLeavesNothingToTheNextOne [
	| tx tx2 person |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	person lastName: 'Roe'.
	tx root update: person.
	self assertMemoMatchesJournalFor: person in: tx.
	tx abort.

	tx2 := soil newTransaction.
	person := self personIn: tx2 id: 'p1'.
	self assert: person lastName equals: 'Doe'.
	self
		assert: (tx2 root keyMemo at: (tx2 root indexFor: #lastName) id objectId: (tx2 root objectIdOf: person) ifAbsent: [ nil ])
		equals: nil.
	person lastName: 'Poe'.
	tx2 root update: person.
	self assertMemoMatchesJournalFor: person in: tx2.
	self assert: (self idsFound: 'Doe' in: tx2 by: #lastName) isEmpty.
	self assert: (self idsFound: 'Poe' in: tx2 by: #lastName) equals: #( 'p1' ).
	tx2 commit
]

{ #category : #tests }
SoilIndexedCollectionKeyMemoTest >> testChangeAfterCommitAndContinue [
	| tx tx2 person added |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	person lastName: 'Roe'.
	tx root update: person.
	added := self newPersonNamed: 'Jim' surname: 'Moe' id: 'p2'.
	tx root add: added.
	self assertMemoMatchesJournalFor: person in: tx.
	tx commitAndContinue.
	"the journal is empty, the committed version is what the indexes hold now"
	self assertMemoMatchesJournalFor: person in: tx.
	self assertMemoMatchesJournalFor: added in: tx.
	person lastName: 'Poe'.
	tx root update: person.
	added lastName: 'Noe'.
	tx root update: added.
	self assertMemoMatchesJournalFor: person in: tx.
	self assertMemoMatchesJournalFor: added in: tx.
	tx commit.

	tx2 := soil newTransaction.
	self assert: (self idsFound: 'Doe' in: tx2 by: #lastName) isEmpty.
	self assert: (self idsFound: 'Roe' in: tx2 by: #lastName) isEmpty.
	self assert: (self idsFound: 'Moe' in: tx2 by: #lastName) isEmpty.
	self assert: (self idsFound: 'Poe' in: tx2 by: #lastName) equals: #( 'p1' ).
	self assert: (self idsFound: 'Noe' in: tx2 by: #lastName) equals: #( 'p2' ).
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionKeyMemoTest >> testChangedPrimaryKeyIsRemembered [
	| tx tx2 person |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	person id: 'p7'.
	tx root update: person.
	self assertMemoMatchesJournalFor: person in: tx.
	person id: 'p8'.
	tx root update: person.
	self assertMemoMatchesJournalFor: person in: tx.
	person lastName: 'Roe'.
	tx root update: person.
	self assertMemoMatchesJournalFor: person in: tx.
	tx commit.

	tx2 := soil newTransaction.
	self assert: (tx2 root values collect: [ :each | each id ]) asArray equals: #( 'p8' ).
	self assert: (self idsFound: 'Roe' in: tx2 by: #lastName) equals: #( 'p8' ).
	self assert: (self idsFound: 'Doe' in: tx2 by: #lastName) isEmpty.
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionKeyMemoTest >> testChangedRemovedAndAddedAgain [
	| tx tx2 person again |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	person lastName: 'Roe'.
	tx root update: person.
	self assertMemoMatchesJournalFor: person in: tx.
	tx root remove: person.
	"a removal is not remembered, as the search of the journal did not look at it"
	self assertMemoMatchesJournalFor: person in: tx.
	again := self newPersonNamed: 'Jane' surname: 'Poe' id: 'p1'.
	tx root add: again.
	self assertMemoMatchesJournalFor: again in: tx.
	again lastName: 'Qoe'.
	tx root update: again.
	self assertMemoMatchesJournalFor: again in: tx.
	tx commit.

	tx2 := soil newTransaction.
	self assert: (self idsFound: 'Doe' in: tx2 by: #lastName) isEmpty.
	self assert: (self idsFound: 'Roe' in: tx2 by: #lastName) isEmpty.
	self assert: (self idsFound: 'Poe' in: tx2 by: #lastName) isEmpty.
	self assert: (self idsFound: 'Qoe' in: tx2 by: #lastName) equals: #( 'p1' ).
	self assert: (self idsFound: 'Jane' in: tx2 by: #firstName) equals: #( 'p1' ).
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionKeyMemoTest >> testMemoIsMadeAgainFromAJournalThatHoldsEntries [
	| tx person |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	person lastName: 'Roe'.
	tx root update: person.
	person lastName: 'Poe'.
	tx root update: person.
	"another instance of the collection in the same transaction, or a memo that was lost"
	tx root instVarNamed: #keyMemo put: nil.
	self assertMemoMatchesJournalFor: person in: tx.
	person lastName: 'Qoe'.
	tx root update: person.
	self assertMemoMatchesJournalFor: person in: tx.
	self assert: (self idsFound: 'Qoe' in: tx by: #lastName) equals: #( 'p1' ).
	self assert: (self idsFound: 'Poe' in: tx by: #lastName) isEmpty.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionKeyMemoTest >> testMemoIsNotStored [
	| tx tx2 |
	self assert: (SoilIndexedCollection soilTransientInstVars includes: #keyMemo).
	tx := soil newTransaction.
	tx root: self newCollection.
	tx root add: (self newPersonNamed: 'John' surname: 'Doe' id: 'p1').
	self deny: (tx root instVarNamed: #keyMemo) isNil.
	tx commit.
	soil reopen.
	tx2 := soil newTransaction.
	self assert: (tx2 root instVarNamed: #keyMemo) isNil.
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionKeyMemoTest >> testNewElementChangedTwice [
	| tx tx2 person |
	tx := soil newTransaction.
	tx root: self newCollection.
	person := self newPersonNamed: 'John' surname: 'Doe' id: 'p1'.
	tx root add: person.
	self assertMemoMatchesJournalFor: person in: tx.
	person lastName: 'Roe'.
	tx root update: person.
	self assertMemoMatchesJournalFor: person in: tx.
	person lastName: 'Poe'.
	tx root update: person.
	self assertMemoMatchesJournalFor: person in: tx.
	self assert: (self idsFound: 'Doe' in: tx by: #lastName) isEmpty.
	self assert: (self idsFound: 'Roe' in: tx by: #lastName) isEmpty.
	self assert: (self idsFound: 'Poe' in: tx by: #lastName) equals: #( 'p1' ).
	tx commit.

	tx2 := soil newTransaction.
	self assert: (self idsFound: 'Poe' in: tx2 by: #lastName) equals: #( 'p1' ).
	self assert: (self idsFound: 'Doe' in: tx2 by: #lastName) isEmpty.
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionKeyMemoTest >> testTwoIndexesChangedTogether [
	| tx tx2 person other |
	self committedCollectionWith: {
		self newPersonNamed: 'John' surname: 'Doe' id: 'p1'.
		self newPersonNamed: 'Jane' surname: 'Doe' id: 'p2' }.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	other := self personIn: tx id: 'p2'.
	person lastName: 'Roe'; firstName: 'Jack'.
	tx root update: person.
	self assertMemoMatchesJournalFor: person in: tx.
	self assertMemoMatchesJournalFor: other in: tx.
	person lastName: 'Poe'; firstName: 'Joe'.
	tx root update: person.
	self assertMemoMatchesJournalFor: person in: tx.
	self assertMemoMatchesJournalFor: other in: tx.
	tx commit.

	tx2 := soil newTransaction.
	self assert: (self idsFound: 'Doe' in: tx2 by: #lastName) equals: #( 'p2' ).
	self assert: (self idsFound: 'Poe' in: tx2 by: #lastName) equals: #( 'p1' ).
	self assert: (self idsFound: 'John' in: tx2 by: #firstName) isEmpty.
	self assert: (self idsFound: 'Jack' in: tx2 by: #firstName) isEmpty.
	self assert: (self idsFound: 'Joe' in: tx2 by: #firstName) equals: #( 'p1' ).
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionKeyMemoTest >> testTwoNewElementsWithTheSameAttribute [
	| tx tx2 first second |
	tx := soil newTransaction.
	tx root: self newCollection.
	first := self newPersonNamed: 'John' surname: 'Doe' id: 'p1'.
	second := self newPersonNamed: 'John' surname: 'Doe' id: 'p2'.
	tx root add: first; add: second.
	self assertMemoMatchesJournalFor: first in: tx.
	self assertMemoMatchesJournalFor: second in: tx.
	second lastName: 'Roe'.
	tx root update: second.
	self assertMemoMatchesJournalFor: first in: tx.
	self assertMemoMatchesJournalFor: second in: tx.
	first firstName: 'Jack'.
	tx root update: first.
	self assertMemoMatchesJournalFor: first in: tx.
	self assertMemoMatchesJournalFor: second in: tx.
	self assert: (self idsFound: 'Doe' in: tx by: #lastName) equals: #( 'p1' ).
	self assert: (self idsFound: 'Roe' in: tx by: #lastName) equals: #( 'p2' ).
	self assert: (self idsFound: 'John' in: tx by: #firstName) equals: #( 'p2' ).
	tx commit.

	tx2 := soil newTransaction.
	self assert: (self idsFound: 'Doe' in: tx2 by: #lastName) equals: #( 'p1' ).
	self assert: (self idsFound: 'Roe' in: tx2 by: #lastName) equals: #( 'p2' ).
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionKeyMemoTest >> testUnchangedCommittedElementHasNoMemo [
	| tx person collection |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	collection := tx root.
	self assertMemoMatchesJournalFor: person in: tx.
	collection update: person.
	self assertMemoMatchesJournalFor: person in: tx.
	self
		assert: (collection keyMemo at: (collection indexFor: #lastName) id objectId: (collection objectIdOf: person) ifAbsent: [ nil ])
		equals: nil.
	tx abort
]
