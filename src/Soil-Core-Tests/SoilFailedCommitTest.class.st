"
What a transaction does after its commit failed.

A commit goes through two stages that matter here. The first is the gate: a commit that is refused there has done nothing to the transaction, which can commit again once the gate is open. The second begins with the locks (SoilTransaction>>#basicCommit): the commit gives ids to the new objects, builds the journal and writes it. A commit that fails in this stage leaves the transaction aborted and unregistered with the transaction manager. A second commit would build on the journal of the first and write everything twice, and an id that was given is not counted in its segment again.
"
Class {
	#name : #SoilFailedCommitTest,
	#superclass : #TestCase,
	#instVars : [
		'soil'
	],
	#category : #'Soil-Core-Tests-Transaction'
}

{ #category : #helpers }
SoilFailedCommitTest >> closeGateInAnotherProcess [
	"closes the gate of the database from another process, which holds it until the semaphore this answers is signalled.
	A commit of the active process fails at the gate then, before anything of it happened"
	| closed released |
	closed := Semaphore new.
	released := Semaphore new.
	[ soil transactionManager closeGate.
	closed signal.
	released wait.
	soil transactionManager openGate ] fork.
	closed wait.
	^ released
]

{ #category : #helpers }
SoilFailedCommitTest >> commitIndexedRoot [
	| tx |
	tx := soil newTransaction.
	tx root: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 8; yourself).
	tx commit
]

{ #category : #helpers }
SoilFailedCommitTest >> commitPersistentRoot [
	| tx |
	tx := soil newTransaction.
	tx root: (SoilPersistentDictionary new at: #n put: 1; yourself).
	tx commit
]

{ #category : #helpers }
SoilFailedCommitTest >> hasOpenTransactions [
	"the manager only lets the gate close when no transaction is registered with it"
	^ [ soil transactionManager closeGateAndDrainWithin: 0 seconds.
		soil transactionManager openGate.
		false ]
			on: SoilDatabaseBusy
			do: [ :busy | busy return: true ]
]

{ #category : #helpers }
SoilFailedCommitTest >> newObjectIn: aTransaction at: aKey [
	"puts a new object under aKey of the root, a cluster root of its own, which has no object id before the commit"
	| object |
	object := aKey asString copy.
	aTransaction makeRoot: object.
	aTransaction root at: aKey put: object.
	^ object
]

{ #category : #helpers }
SoilFailedCommitTest >> openGate: aSemaphore [
	aSemaphore signal.
	100 timesRepeat: [
		soil transactionManager gateHolder ifNil: [ ^ self ].
		(Delay forMilliseconds: 10) wait ]
]

{ #category : #running }
SoilFailedCommitTest >> setUp [
	super setUp.
	soil := Soil path: 'soil-tests'.
	soil
		destroy;
		initializeFilesystem
]

{ #category : #running }
SoilFailedCommitTest >> tearDown [
	soil ifNotNil: [ [ soil close ] on: Error do: [ :error | "a database that could not be opened again" ] ].
	super tearDown
]

{ #category : #tests }
SoilFailedCommitTest >> testACommitAndContinueThatFailsAfterTheLocksAbortsTheTransaction [
	| tx |
	self commitPersistentRoot.
	tx := soil newTransaction.
	self newObjectIn: tx at: #x.
	tx addCommitValidation: SoilFailOnceValidation new.
	self should: [ tx commitAndContinue ] raise: SoilIndexHasConcurrentChange.
	self assert: tx isAborted.
	self deny: self hasOpenTransactions.
	self assert: soil control databaseVersion equals: 1.
	self assert: (self valueAt: #x) isNil
]

{ #category : #tests }
SoilFailedCommitTest >> testACommitThatFailsAfterTheLocksAbortsTheTransaction [
	| tx error |
	"the checks of the commit fail the first time. The ids of the new object are given by then and the journal is built"
	self commitPersistentRoot.
	tx := soil newTransaction.
	self newObjectIn: tx at: #x.
	tx addCommitValidation: SoilFailOnceValidation new.
	error := [ tx commit. nil ] on: SoilIndexHasConcurrentChange do: [ :each | each return: each ].
	self assert: error notNil.
	self assert: error indexId equals: 'once'.
	self assert: tx isAborted.
	self deny: self hasOpenTransactions.
	"nothing of the transaction was written"
	self assert: soil control databaseVersion equals: 1.
	self assert: (self valueAt: #x) isNil
]

{ #category : #tests }
SoilFailedCommitTest >> testACommitThatFailsAfterTheLocksAbortsTheTransactionWithoutNewObjectsToo [
	| tx |
	self commitPersistentRoot.
	tx := soil newTransaction.
	tx root at: #n put: 2.
	tx addCommitValidation: SoilFailOnceValidation new.
	self should: [ tx commit ] raise: SoilIndexHasConcurrentChange.
	self assert: tx isAborted.
	self deny: self hasOpenTransactions.
	self assert: (self valueAt: #n) equals: 1
]

{ #category : #tests }
SoilFailedCommitTest >> testACommitThatFailsBeforeTheIdsAreGivenCanBeCommittedAgain [
	| tx object gate |
	self commitPersistentRoot.
	tx := soil newTransaction.
	object := self newObjectIn: tx at: #x.
	gate := self closeGateInAnotherProcess.
	self should: [ tx commit ] raise: SoilGateClosed.
	"the gate refused it before it did anything: no id, not aborted, still registered"
	self deny: (tx objectIdOf: object) isInitialized.
	self deny: tx isAborted.
	self openGate: gate.
	self assert: self hasOpenTransactions.
	tx commit.
	self assert: soil control databaseVersion equals: 2.
	self assert: (self valueAt: #x) equals: 'x'
]

{ #category : #tests }
SoilFailedCommitTest >> testADatabaseWhoseCommitFailedAfterTheLocksOpensAgain [
	| tx |
	self commitPersistentRoot.
	tx := soil newTransaction.
	self newObjectIn: tx at: #x.
	tx addCommitValidation: SoilFailOnceValidation new.
	self should: [ tx commit ] raise: SoilIndexHasConcurrentChange.
	soil close.
	soil := Soil path: 'soil-tests'.
	soil open.
	self assert: soil control databaseVersion equals: 1.
	self assert: (self valueAt: #n) equals: 1.
	self assert: (self valueAt: #x) isNil
]

{ #category : #tests }
SoilFailedCommitTest >> testAFailedCommitLeavesTheLocksAndTheObjectIdsFreeForTheNextTransaction [
	| failing next |
	"the id the failed commit gave its new object was not written anywhere: the next transaction that adds an object
	commits, and nothing of the failed one is in the database"
	self commitPersistentRoot.
	failing := soil newTransaction.
	self newObjectIn: failing at: #x.
	failing addCommitValidation: SoilFailOnceValidation new.
	self should: [ failing commit ] raise: SoilIndexHasConcurrentChange.
	next := soil newTransaction.
	self newObjectIn: next at: #y.
	next commit.
	self assert: (self valueAt: #y) equals: 'y'.
	self assert: (self valueAt: #x) isNil.
	self assert: soil control databaseVersion equals: 2
]

{ #category : #tests }
SoilFailedCommitTest >> testAnAbortAfterAFailedCommitDoesNothing [
	| tx |
	"a caller aborts after an error, as the context of a request does: the commit has done it already"
	self commitPersistentRoot.
	tx := soil newTransaction.
	self newObjectIn: tx at: #x.
	tx addCommitValidation: SoilFailOnceValidation new.
	self should: [ tx commit ] raise: SoilIndexHasConcurrentChange.
	tx abort.
	self assert: tx isAborted.
	self deny: self hasOpenTransactions.
	self assert: soil control databaseVersion equals: 1
]

{ #category : #tests }
SoilFailedCommitTest >> testAnIndexConflictAbortsTheTransactionAndWritesNothing [
	| a b |
	self commitIndexedRoot.
	a := soil newTransaction.
	b := soil newTransaction.
	a root at: 1 put: 'fromA' copy.
	a commit.
	b root at: 1 put: 'fromB' copy.
	self should: [ b commit ] raise: SoilIndexHasConcurrentChange.
	self assert: b isAborted.
	self deny: self hasOpenTransactions.
	self assert: soil control databaseVersion equals: 2.
	b := soil newTransaction.
	self assert: (b root at: 1) soilRealObject equals: 'fromA'.
	b abort
]

{ #category : #tests }
SoilFailedCommitTest >> testAnObjectConflictWithANewObjectAbortsTheTransactionAndWritesNothing [
	| a b |
	self commitPersistentRoot.
	a := soil newTransaction.
	b := soil newTransaction.
	a root at: #n put: 2.
	a commit.
	self newObjectIn: b at: #x.
	self should: [ b commit ] raise: SoilObjectHasConcurrentChange.
	self assert: b isAborted.
	self deny: self hasOpenTransactions.
	self assert: soil control databaseVersion equals: 2.
	self assert: (self valueAt: #x) isNil
]

{ #category : #helpers }
SoilFailedCommitTest >> valueAt: aKey [
	"what a transaction of its own reads under aKey of the root, nil if there is nothing"
	| tx value |
	tx := soil newTransaction.
	^ [ value := tx root at: aKey ifAbsent: [ nil ].
		value isSoilProxy ifTrue: [ value soilRealObject ] ifFalse: [ value ] ] ensure: [ tx abort ]
]
