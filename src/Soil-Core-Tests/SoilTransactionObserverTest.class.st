"
What a transaction tells who observes it: that it is about to commit, that it has
committed, that it was aborted. See SoilTransaction>>addObserver:.
"
Class {
	#name : #SoilTransactionObserverTest,
	#superclass : #TestCase,
	#instVars : [
		'soil',
		'observer'
	],
	#category : #'Soil-Core-Tests-Transaction'
}

{ #category : #helpers }
SoilTransactionObserverTest >> newObservedTransaction [
	^ soil newTransaction
		addObserver: observer;
		yourself
]

{ #category : #accessing }
SoilTransactionObserverTest >> path [
	^ 'soil-tests'
]

{ #category : #running }
SoilTransactionObserverTest >> setUp [
	super setUp.
	soil := Soil new
		path: self path;
		destroy;
		initializeFilesystem;
		yourself.
	observer := SoilRecordingTransactionObserver new
]

{ #category : #running }
SoilTransactionObserverTest >> tearDown [
	soil ifNotNil: [ soil close ].
	super tearDown
]

{ #category : #tests }
SoilTransactionObserverTest >> testACommitThatFailsSaysAborted [
	| tx other |
	tx := soil newTransaction.
	tx root: SoilTestGraphRoot new.
	tx commit.
	tx := self newObservedTransaction.
	other := soil newTransaction.
	other root nested: 1.
	tx root nested: 2.
	other markDirty: other root.
	tx markDirty: tx root.
	other commit.
	self should: [ tx commit ] raise: SoilObjectHasConcurrentChange.
	self assert: observer received equals: #( #aboutToCommit: #aborted: )
]

{ #category : #tests }
SoilTransactionObserverTest >> testACommitThatWritesSaysAboutToCommitAndThenCommitted [
	| tx |
	tx := self newObservedTransaction.
	tx root: SoilTestGraphRoot new.
	tx commit.
	self assert: observer received equals: #( #aboutToCommit: #committed: ).
	self assert: observer transactions first identicalTo: tx.
	self assert: observer transactions last identicalTo: tx
]

{ #category : #tests }
SoilTransactionObserverTest >> testACommitWithNothingToWriteSaysAborted [
	| tx |
	tx := self newObservedTransaction.
	tx commit.
	self assert: observer received equals: #( #aboutToCommit: #aborted: )
]

{ #category : #tests }
SoilTransactionObserverTest >> testAFailingObserverStopsNeitherTheCommitNorTheOtherObservers [
	| tx second |
	second := SoilRecordingTransactionObserver new.
	observer on: #aboutToCommit: do: [ :transaction | self error: 'not today' ].
	observer on: #committed: do: [ :transaction | self error: 'still not' ].
	tx := self newObservedTransaction.
	tx addObserver: second.
	tx root: SoilTestGraphRoot new.
	tx commit.
	self assert: second received equals: #( #aboutToCommit: #committed: ).
	tx := soil newTransaction.
	self assert: tx root notNil.
	tx abort
]

{ #category : #tests }
SoilTransactionObserverTest >> testARemovedObserverIsNotTold [
	| tx |
	tx := self newObservedTransaction.
	tx removeObserver: observer.
	tx root: SoilTestGraphRoot new.
	tx commit.
	self assert: observer received isEmpty
]

{ #category : #tests }
SoilTransactionObserverTest >> testAnAbortSaysAbortedOnce [
	| tx |
	tx := self newObservedTransaction.
	tx root: SoilTestGraphRoot new.
	tx abort.
	tx abort.
	self assert: observer received equals: #( #aborted: )
]

{ #category : #tests }
SoilTransactionObserverTest >> testAnAbortTellsTheNotificationHandlerTheTransaction [
	| tx |
	soil notificationHandler: observer.
	tx := soil newTransaction.
	tx abort.
	self assert: observer received equals: #( #transactionAborted: ).
	self assert: observer transactions first identicalTo: tx
]

{ #category : #tests }
SoilTransactionObserverTest >> testAnObserverAddedTwiceIsToldOnce [
	| tx |
	tx := self newObservedTransaction.
	tx addObserver: observer.
	tx abort.
	self assert: observer received equals: #( #aborted: )
]

{ #category : #tests }
SoilTransactionObserverTest >> testCommitAndContinueKeepsTheObserver [
	| tx |
	tx := self newObservedTransaction.
	tx root: SoilTestGraphRoot new.
	tx commitAndContinue.
	tx root nested: 2.
	tx markDirty: tx root.
	tx commitAndContinue.
	tx abort.
	self
		assert: observer received
		equals: #( #aboutToCommit: #committed: #aboutToCommit: #committed: #aborted: )
]

{ #category : #tests }
SoilTransactionObserverTest >> testWhatAnObserverWritesWhenAboutToCommitIsCommitted [
	| tx |
	observer
		on: #aboutToCommit:
		do: [ :transaction | transaction root: (SoilTestGraphRoot new nested: 7; yourself) ].
	tx := self newObservedTransaction.
	tx commit.
	self assert: observer received equals: #( #aboutToCommit: #committed: ).
	tx := soil newTransaction.
	self assert: tx root nested equals: 7.
	tx abort
]
