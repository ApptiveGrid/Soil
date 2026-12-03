"
Tests for the keys a SoilIndexedCollection remembers it wrote in a transaction, see SoilWrittenIndexKeys.
The written keys have to answer what the entries of the journal of the transaction add up to, in their order, the keys
added for an index and an element and not removed since: #assertWrittenKeysMatchJournalFor: asks both after every step.
"
Class {
	#name : #SoilIndexedCollectionWrittenKeysTest,
	#superclass : #TestCase,
	#instVars : [
		'soil'
	],
	#category : #'Soil-Core-Tests-Index'
}

{ #category : #helpers }
SoilIndexedCollectionWrittenKeysTest >> assertWrittenKeysMatchJournalFor: aPerson in: aTransaction [
	"the written keys and what the journal adds up to answer the same for every index"
	| collection objectId |
	collection := aTransaction root.
	objectId := collection objectIdOf: aPerson.
	({ collection index } , collection derivedIndexes) do: [ :each |
		self
			assert: (collection writtenKeys at: each id objectId: objectId ifAbsent: [ nil ])
			equals: (self journalKeysIn: each of: objectId in: aTransaction) ]
]

{ #category : #helpers }
SoilIndexedCollectionWrittenKeysTest >> committedCollectionWith: somePersons [
	| tx |
	tx := soil newTransaction.
	tx root: self newCollection.
	somePersons do: [ :each | tx root add: each ].
	tx commit
]

{ #category : #helpers }
SoilIndexedCollectionWrittenKeysTest >> idsFound: aValue in: aTransaction by: aSelector [
	^ (((aTransaction root indexFor: aSelector) find: aValue) collect: [ :each | each id ]) asArray
]

{ #category : #helpers }
SoilIndexedCollectionWrittenKeysTest >> journalKeysIn: anIndex of: anObjectId in: aTransaction [
	"what the entries of the journal add up to for anIndex and the element, in their order: the keys added and
	not removed again, nil if the journal has no entry for it. A new element is told apart by the identity of its
	object id"
	| keys found |
	keys := Set new.
	found := false.
	aTransaction journal entries do: [ :each |
		((each isKindOf: SoilAddKeyEntry) and: [
			each id = anIndex id and: [
				each value == anObjectId or: [
					anObjectId isInitialized and: [ each value = anObjectId ] ] ] ]) ifTrue: [
			found := true.
			keys add: each key ].
		((each isKindOf: SoilRemoveKeyEntry) and: [
			each id = anIndex id and: [
				each oldValue == anObjectId or: [
					anObjectId isInitialized and: [ each oldValue = anObjectId ] ] ] ]) ifTrue: [
			found := true.
			keys remove: each key ifAbsent: [ ] ] ].
	^ found ifTrue: [ keys ]
]

{ #category : #helpers }
SoilIndexedCollectionWrittenKeysTest >> newCollection [
	^ SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		addIndex: (SoilDerivedIndex selector: #lastName);
		addIndex: (SoilDerivedIndex selector: #firstName);
		yourself
]

{ #category : #helpers }
SoilIndexedCollectionWrittenKeysTest >> newPersonNamed: firstName surname: lastName id: anId [
	^ SoilPerson new
		firstName: firstName;
		lastName: lastName;
		id: anId;
		yourself
]

{ #category : #helpers }
SoilIndexedCollectionWrittenKeysTest >> personIn: aTransaction id: anId [
	^ aTransaction root values detect: [ :each | each id = anId ]
]

{ #category : #running }
SoilIndexedCollectionWrittenKeysTest >> setUp [
	super setUp.
	soil := Soil path: 'soil-tests'.
	soil
		destroy;
		initializeFilesystem
]

{ #category : #running }
SoilIndexedCollectionWrittenKeysTest >> tearDown [
	soil ifNotNil: [
		soil close ].
	super tearDown
]

{ #category : #tests }
SoilIndexedCollectionWrittenKeysTest >> testAbortedTransactionLeavesNothingToTheNextOne [
	| tx tx2 person |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	person lastName: 'Roe'.
	tx root update: person.
	self assertWrittenKeysMatchJournalFor: person in: tx.
	tx abort.

	tx2 := soil newTransaction.
	person := self personIn: tx2 id: 'p1'.
	self assert: person lastName equals: 'Doe'.
	self
		assert: (tx2 root writtenKeys at: (tx2 root indexFor: #lastName) id objectId: (tx2 root objectIdOf: person) ifAbsent: [ nil ])
		equals: nil.
	person lastName: 'Poe'.
	tx2 root update: person.
	self assertWrittenKeysMatchJournalFor: person in: tx2.
	self assert: (self idsFound: 'Doe' in: tx2 by: #lastName) isEmpty.
	self assert: (self idsFound: 'Poe' in: tx2 by: #lastName) equals: #( 'p1' ).
	tx2 commit
]

{ #category : #tests }
SoilIndexedCollectionWrittenKeysTest >> testChangeAfterCommitAndContinue [
	| tx tx2 person added |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	person lastName: 'Roe'.
	tx root update: person.
	added := self newPersonNamed: 'Jim' surname: 'Moe' id: 'p2'.
	tx root add: added.
	self assertWrittenKeysMatchJournalFor: person in: tx.
	tx commitAndContinue.
	"the journal is empty, the committed version is what the indexes hold now"
	self assertWrittenKeysMatchJournalFor: person in: tx.
	self assertWrittenKeysMatchJournalFor: added in: tx.
	person lastName: 'Poe'.
	tx root update: person.
	added lastName: 'Noe'.
	tx root update: added.
	self assertWrittenKeysMatchJournalFor: person in: tx.
	self assertWrittenKeysMatchJournalFor: added in: tx.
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
SoilIndexedCollectionWrittenKeysTest >> testChangedPrimaryKeyIsRemembered [
	| tx tx2 person |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	person id: 'p7'.
	tx root update: person.
	self assertWrittenKeysMatchJournalFor: person in: tx.
	person id: 'p8'.
	tx root update: person.
	self assertWrittenKeysMatchJournalFor: person in: tx.
	person lastName: 'Roe'.
	tx root update: person.
	self assertWrittenKeysMatchJournalFor: person in: tx.
	tx commit.

	tx2 := soil newTransaction.
	self assert: (tx2 root values collect: [ :each | each id ]) asArray equals: #( 'p8' ).
	self assert: (self idsFound: 'Roe' in: tx2 by: #lastName) equals: #( 'p8' ).
	self assert: (self idsFound: 'Doe' in: tx2 by: #lastName) isEmpty.
	tx2 abort
]

{ #category : #tests }
SoilIndexedCollectionWrittenKeysTest >> testChangedRemovedAndAddedAgain [
	| tx tx2 person again |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	person lastName: 'Roe'.
	tx root update: person.
	self assertWrittenKeysMatchJournalFor: person in: tx.
	tx root remove: person.
	"the removal is remembered, as the journal holds it"
	self assertWrittenKeysMatchJournalFor: person in: tx.
	again := self newPersonNamed: 'Jane' surname: 'Poe' id: 'p1'.
	tx root add: again.
	self assertWrittenKeysMatchJournalFor: again in: tx.
	again lastName: 'Qoe'.
	tx root update: again.
	self assertWrittenKeysMatchJournalFor: again in: tx.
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
SoilIndexedCollectionWrittenKeysTest >> testUnchangedCommittedElementHasNoWrittenKey [
	| tx person collection |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	collection := tx root.
	self assertWrittenKeysMatchJournalFor: person in: tx.
	collection update: person.
	self assertWrittenKeysMatchJournalFor: person in: tx.
	self
		assert: (collection writtenKeys at: (collection indexFor: #lastName) id objectId: (collection objectIdOf: person) ifAbsent: [ nil ])
		equals: nil.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionWrittenKeysTest >> testWrittenKeysAreMadeAgainFromAJournalThatHoldsEntries [
	| tx person |
	self committedCollectionWith: { self newPersonNamed: 'John' surname: 'Doe' id: 'p1' }.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	person lastName: 'Roe'.
	tx root update: person.
	person lastName: 'Poe'.
	tx root update: person.
	"another instance of the collection in the same transaction, or written keys that were lost"
	tx root instVarNamed: #writtenKeys put: nil.
	self assertWrittenKeysMatchJournalFor: person in: tx.
	person lastName: 'Qoe'.
	tx root update: person.
	self assertWrittenKeysMatchJournalFor: person in: tx.
	self assert: (self idsFound: 'Qoe' in: tx by: #lastName) equals: #( 'p1' ).
	self assert: (self idsFound: 'Poe' in: tx by: #lastName) isEmpty.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionWrittenKeysTest >> testNewElementChangedTwice [
	| tx tx2 person |
	tx := soil newTransaction.
	tx root: self newCollection.
	person := self newPersonNamed: 'John' surname: 'Doe' id: 'p1'.
	tx root add: person.
	self assertWrittenKeysMatchJournalFor: person in: tx.
	person lastName: 'Roe'.
	tx root update: person.
	self assertWrittenKeysMatchJournalFor: person in: tx.
	person lastName: 'Poe'.
	tx root update: person.
	self assertWrittenKeysMatchJournalFor: person in: tx.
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
SoilIndexedCollectionWrittenKeysTest >> testTwoIndexesChangedTogether [
	| tx tx2 person other |
	self committedCollectionWith: {
		self newPersonNamed: 'John' surname: 'Doe' id: 'p1'.
		self newPersonNamed: 'Jane' surname: 'Doe' id: 'p2' }.

	tx := soil newTransaction.
	person := self personIn: tx id: 'p1'.
	other := self personIn: tx id: 'p2'.
	person lastName: 'Roe'; firstName: 'Jack'.
	tx root update: person.
	self assertWrittenKeysMatchJournalFor: person in: tx.
	self assertWrittenKeysMatchJournalFor: other in: tx.
	person lastName: 'Poe'; firstName: 'Joe'.
	tx root update: person.
	self assertWrittenKeysMatchJournalFor: person in: tx.
	self assertWrittenKeysMatchJournalFor: other in: tx.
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
SoilIndexedCollectionWrittenKeysTest >> testTwoNewElementsWithTheSameAttribute [
	| tx tx2 first second |
	tx := soil newTransaction.
	tx root: self newCollection.
	first := self newPersonNamed: 'John' surname: 'Doe' id: 'p1'.
	second := self newPersonNamed: 'John' surname: 'Doe' id: 'p2'.
	tx root add: first; add: second.
	self assertWrittenKeysMatchJournalFor: first in: tx.
	self assertWrittenKeysMatchJournalFor: second in: tx.
	second lastName: 'Roe'.
	tx root update: second.
	self assertWrittenKeysMatchJournalFor: first in: tx.
	self assertWrittenKeysMatchJournalFor: second in: tx.
	first firstName: 'Jack'.
	tx root update: first.
	self assertWrittenKeysMatchJournalFor: first in: tx.
	self assertWrittenKeysMatchJournalFor: second in: tx.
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
SoilIndexedCollectionWrittenKeysTest >> testWrittenKeysAreNotStored [
	| tx tx2 |
	self assert: (SoilIndexedCollection soilTransientInstVars includes: #writtenKeys).
	tx := soil newTransaction.
	tx root: self newCollection.
	tx root add: (self newPersonNamed: 'John' surname: 'Doe' id: 'p1').
	self deny: (tx root instVarNamed: #writtenKeys) isNil.
	tx commit.
	soil reopen.
	tx2 := soil newTransaction.
	self assert: (tx2 root instVarNamed: #writtenKeys) isNil.
	tx2 abort
]
