"
Tests for SoilTransaction>>#keyPartOf: and the temporary numbers the transaction gives to its new objects: what goes into a key for an
object that is stored and for one that is new, that the number of an object is the same each time, that the numbers belong to the
transaction, and that they end with the commit that continues the transaction.
"
Class {
	#name : #SoilKeyPartTest,
	#superclass : #TestCase,
	#instVars : [
		'soil'
	],
	#category : #'Soil-Core-Tests-Index'
}

{ #category : #helpers }
SoilKeyPartTest >> commitPersistentRoot [
	| tx |
	tx := soil newTransaction.
	tx root: (SoilPersistentDictionary new at: #n put: 1; yourself).
	tx commit
]

{ #category : #helpers }
SoilKeyPartTest >> newObjectIn: aTransaction at: aKey [
	"puts a new object under aKey of the root, a cluster root of its own, which has no object id before the commit"
	| object |
	object := aKey asString copy.
	aTransaction makeRoot: object.
	aTransaction root at: aKey put: object.
	^ object
]

{ #category : #running }
SoilKeyPartTest >> setUp [
	super setUp.
	soil := Soil path: 'soil-tests'.
	soil
		destroy;
		initializeFilesystem.
	self commitPersistentRoot
]

{ #category : #running }
SoilKeyPartTest >> tearDown [
	soil ifNotNil: [ soil close ].
	super tearDown
]

{ #category : #tests }
SoilKeyPartTest >> testAFreshRawIdIsNoPartOfAKeyAndTheTransactionGivesTheRightOne [
	| tx object part |
	tx := soil newTransaction.
	object := self newObjectIn: tx at: #x.
	self should: [ SoilCompositeKey parts: { tx objectIdOf: object } ] raise: SoilUnsupportedError.
	part := tx keyPartOf: object.
	self assert: (SoilCompositeKey parts: { part }) keyByteSize equals: 8.
	tx abort
]

{ #category : #tests }
SoilKeyPartTest >> testANewObjectGivesAPartWithItsIdAndANumberTheSameEachTime [
	| tx a b part |
	tx := soil newTransaction.
	a := self newObjectIn: tx at: #a.
	b := self newObjectIn: tx at: #b.
	part := tx keyPartOf: a.
	self assert: part class equals: SoilNewObjectKeyPart.
	self assert: part objectId identicalTo: (tx objectIdOf: a).
	self assert: part number equals: 1.
	self assert: (tx keyPartOf: b) number equals: 2.
	self assert: (tx keyPartOf: a) number equals: 1.
	self assert: (tx keyPartOf: a) equals: part.
	self assert: (tx keyPartOf: a) hash equals: part hash.
	self deny: (tx keyPartOf: b) = part.
	self deny: part hasKeyBytes.
	self should: [ part keyBytes ] raise: SoilUnsupportedError.
	tx abort
]

{ #category : #tests }
SoilKeyPartTest >> testAPartHasTheBytesOfItsIdOnceTheCommitGaveItAnIndex [
	| tx part |
	tx := soil newTransaction.
	part := tx keyPartOf: (self newObjectIn: tx at: #x).
	tx commitAndContinue.
	self assert: part hasKeyBytes.
	self assert: part keyBytes equals: part objectId asByteArray.
	self assert: part number equals: 1.
	tx abort
]

{ #category : #tests }
SoilKeyPartTest >> testAStoredObjectGivesItsIdAsAProxyAndAsAnObject [
	| tx proxy id |
	tx := soil newTransaction.
	self newObjectIn: tx at: #x.
	tx commit.
	tx := soil newTransaction.
	proxy := tx root at: #x.
	id := tx keyPartOf: proxy.
	self assert: id class equals: SoilObjectId.
	self assert: id isInitialized.
	self assert: id equals: proxy objectId.
	self assert: (tx keyPartOf: proxy soilRealObject) equals: id.
	self assert: (SoilCompositeKey parts: { id }) keyByteSize equals: 8.
	tx abort
]

{ #category : #tests }
SoilKeyPartTest >> testTheNumbersBelongToTheTransaction [
	| first second a b |
	first := soil newTransaction.
	second := soil newTransaction.
	a := self newObjectIn: first at: #a.
	b := self newObjectIn: second at: #b.
	"each transaction counts its own new objects"
	self assert: (first keyPartOf: a) number equals: 1.
	self assert: (second keyPartOf: b) number equals: 1.
	first abort.
	second abort
]

{ #category : #tests }
SoilKeyPartTest >> testTheNumbersEndWithTheCommitThatContinuesTheTransaction [
	| tx a b before |
	tx := soil newTransaction.
	a := self newObjectIn: tx at: #a.
	before := tx keyPartOf: a.
	tx commitAndContinue.
	"the object is stored now: what goes into a key for it is its id"
	self assert: (tx keyPartOf: a) equals: (tx objectIdOf: a).
	self assert: (tx keyPartOf: a) class equals: SoilObjectId.
	"and the count starts again"
	b := self newObjectIn: tx at: #b.
	self assert: (tx keyPartOf: b) number equals: 1.
	self assert: before number equals: 1.
	tx abort
]
