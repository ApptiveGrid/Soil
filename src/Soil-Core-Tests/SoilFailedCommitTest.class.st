"
PROBE (Weg d, question 1): what a transaction does after its commit failed, on Soil main, without any change to Soil. These
tests state what was measured, not what is wanted: where a test asserts a broken behavior, the name says so.

A commit goes through three stages that matter here: the gate and the checks before the ids of new objects are given
(nothing has happened to the transaction yet), the acquiring of locks, which gives the ids (SoilTransaction>>acquireLocksAndDetectWriteSkew),
and the building of the journal and everything after it (SoilTransaction>>buildJournal and what follows). The journal of the transaction is
not reset by a failed commit, and neither is anything the ids were given to.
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

{ #category : #helpers }
SoilFailedCommitTest >> stringAt: aKey [
	| tx |
	tx := soil newTransaction.
	^ [ (tx root at: aKey) soilRealObject ] ensure: [ tx abort ]
]

{ #category : #running }
SoilFailedCommitTest >> tearDown [
	soil ifNotNil: [ [ soil close ] on: Error do: [ :error | "a database that could not be opened again" ] ].
	super tearDown
]

{ #category : #tests }
SoilFailedCommitTest >> testACommitThatFailsAfterTheJournalWasBuiltCannotBeCommittedAgain [
	| tx object |
	"the checks of the commit fail the first time and pass the second. The second commit is the retry of a caller
	that found the reason gone"
	self commitPersistentRoot.
	tx := soil newTransaction.
	object := self newObjectIn: tx at: #x.
	tx addCommitValidation: SoilFailOnceValidation new.
	self should: [ tx commit ] raise: SoilIndexHasConcurrentChange.
	self assert: (tx objectIdOf: object) isInitialized.
	self deny: tx isAborted.
	self assert: tx journal entries size equals: 6.
	"the journal of the first attempt is still there and the second builds on: it holds everything twice"
	self should: [ tx commit ] raise: SoilInvalidDatabaseVersion.
	self assert: (tx journal entries select: [ :each | each isKindOf: SoilUpdateDatabaseVersion ]) size equals: 2.
	"and it raised after the first half of the journal was applied: the object is committed"
	self assert: soil control databaseVersion equals: 2.
	self assert: (self stringAt: #x) equals: 'x'.
	"the transaction is still registered, and a third commit finds its own"
	self should: [ tx commit ] raise: SoilObjectHasConcurrentChange.
	tx abort
]

{ #category : #tests }
SoilFailedCommitTest >> testACommitThatFailsAfterTheJournalWasBuiltCannotBeCommittedAgainWithoutNewObjectsEither [
	| tx |
	self commitPersistentRoot.
	tx := soil newTransaction.
	tx root at: #n put: 2.
	tx addCommitValidation: SoilFailOnceValidation new.
	self should: [ tx commit ] raise: SoilIndexHasConcurrentChange.
	self should: [ tx commit ] raise: SoilInvalidDatabaseVersion.
	tx abort
]

{ #category : #tests }
SoilFailedCommitTest >> testACommitThatFailsBeforeTheIdsAreGivenCanBeCommittedAgain [
	| tx object gate |
	self commitPersistentRoot.
	tx := soil newTransaction.
	object := self newObjectIn: tx at: #x.
	gate := self closeGateInAnotherProcess.
	self should: [ tx commit ] raise: SoilGateClosed.
	self deny: (tx objectIdOf: object) isInitialized.
	self deny: tx isAborted.
	self openGate: gate.
	tx commit.
	self assert: soil control databaseVersion equals: 2.
	self assert: (self stringAt: #x) equals: 'x' 
]

{ #category : #tests }
SoilFailedCommitTest >> testADatabaseWhoseJournalWasWrittenTwiceCannotBeOpenedAgain [
	| tx error |
	self commitPersistentRoot.
	tx := soil newTransaction.
	self newObjectIn: tx at: #x.
	tx addCommitValidation: SoilFailOnceValidation new.
	self should: [ tx commit ] raise: SoilIndexHasConcurrentChange.
	self should: [ tx commit ] raise: SoilInvalidDatabaseVersion.
	tx abort.
	soil close.
	soil := Soil path: 'soil-tests'.
	error := nil.
	[ soil open ] on: Error do: [ :each | error := each. each return ].
	self assert: (error notNil and: [ error messageText includesSubstring: 'unknown journal entry' ]) 
]

{ #category : #tests }
SoilFailedCommitTest >> testAnIdGivenByAnEarlierAttemptIsNotCountedInTheSegmentAgain [
	| tx object id second fresh |
	"replays what a failed attempt of #acquireLocksAndDetectWriteSkew leaves behind: the id is given, the locks are
	released, and the highest index of the segment that attempt counted is gone with it. The next attempt does not
	give the id again, so nothing counts it, and the next new object of any transaction gets it a second time"
	self commitPersistentRoot.
	tx := soil newTransaction.
	object := self newObjectIn: tx at: #x.
	id := tx objectIdOf: object.
	tx resetLastObjectIndexes.
	tx initializeObjectId: id.
	tx releaseLocks.
	tx commit.
	self assert: id index equals: 2.
	self assert: (soil objectRepository segmentAt: 1) lastObjectIndex equals: 1.
	second := soil newTransaction.
	id := second objectIdOf: (self newObjectIn: second at: #y).
	second commit.
	self assert: id index equals: 2.
	"the second object is where the first one was"
	self assert: (self stringAt: #x) equals: 'y' 
]

{ #category : #tests }
SoilFailedCommitTest >> testAnIndexConflictFailsTheSameWayAgainAndWritesNothing [
	| a b id |
	self commitIndexedRoot.
	a := soil newTransaction.
	b := soil newTransaction.
	a root at: 1 put: 'fromA' copy.
	a commit.
	id := b root at: 1 put: 'fromB' copy.
	self should: [ b commit ] raise: SoilIndexHasConcurrentChange.
	"the check is after the ids"
	self assert: id isInitialized.
	self should: [ b commit ] raise: SoilIndexHasConcurrentChange.
	self assert: soil control databaseVersion equals: 2.
	b abort.
	b := soil newTransaction.
	self assert: (b root at: 1) soilRealObject equals: 'fromA'.
	b abort
]

{ #category : #tests }
SoilFailedCommitTest >> testAnObjectConflictWithANewObjectFailsTheSameWayAgainAndWritesNothing [
	| a b object |
	self commitPersistentRoot.
	a := soil newTransaction.
	b := soil newTransaction.
	a root at: #n put: 2.
	a commit.
	object := self newObjectIn: b at: #x.
	self should: [ b commit ] raise: SoilObjectHasConcurrentChange.
	"the record of the new object came before the one of the root: its id is given"
	self assert: (b objectIdOf: object) isInitialized.
	self should: [ b commit ] raise: SoilObjectHasConcurrentChange.
	self assert: soil control databaseVersion equals: 2.
	b abort
]
