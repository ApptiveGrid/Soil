Class {
	#name : #SoilTransactionManager,
	#superclass : #Object,
	#instVars : [
		'soil',
		'transactions',
		'semaphore',
		'gateHolder'
	],
	#category : #'Soil-Core-Model'
}

{ #category : #'commit/abort' }
SoilTransactionManager >> abortAll [
	transactions copy do: [ :transaction |
		transaction abort ]
]

{ #category : #'commit/abort' }
SoilTransactionManager >> abortTransaction: aTransaction [ 	
	soil ifNotNil: [  
		soil notificationHandler transactionAborted: aTransaction ].
	aTransaction announceAborted.
	aTransaction basicAbort.
	self removeTransaction: aTransaction 

]

{ #category : #adding }
SoilTransactionManager >> addTransaction: aSoilTransaction [ 
	"the gate is tested under the same semaphore that registers the transaction: tested
	before, a transaction could slip in between #closeGate and a drain that has already
	looked at the list"
	semaphore critical: [  
		self assertGateOpenFor: 'a new transaction'.
		transactions add: aSoilTransaction ]
]

{ #category : #'commit/abort' }
SoilTransactionManager >> announceEndOfCommitOf: aTransaction [
	"a commit that had nothing to write has changed nothing. To who observes the
	transaction that is an abort, see SoilTransaction>>addObserver:. A commit that
	failed has left through #abortTransaction: and does not get here. The observers
	are told before the checkpoint: what is committed is in the journal and can be read"
	aTransaction needsCommit
		ifTrue: [ aTransaction announceCommitted ]
		ifFalse: [ aTransaction announceAborted ]
]

{ #category : #gate }
SoilTransactionManager >> assertGateOpenFor: aString [
	"signals unless the gate is open or the active process is the one that closed it"
	| holder |
	holder := self gateHolder.
	(holder isNil or: [ holder == Processor activeProcess ]) ifFalse: [
		SoilGateClosed new
			holder: holder;
			signal: 'the gate of the database is closed, ', aString, ' is refused' ]
]

{ #category : #gate }
SoilTransactionManager >> closeGate [
	"Refuse new transactions and commits from every process but the active one, until
	#openGate. Open transactions are left alone: they can still read, but they cannot
	commit any more. Use #closeGateAndDrainWithin: to wait for them as well."
	semaphore critical: [
		self gateHolder ifNotNil: [ :holder |
			SoilGateClosed new
				holder: holder;
				signal: (holder == Processor activeProcess
					ifTrue: [ 'the gate is already closed by this process' ]
					ifFalse: [ 'the gate is already closed by another process' ]) ].
		gateHolder := Processor activeProcess ].
	"a commit that already passed its test is inside the database's critical section;
	the next one to enter sees the closed gate, so waiting for this one is all it takes"
	soil ifNotNil: [
		soil critical: [ ].
		soil emit: 'gate closed' ]
]

{ #category : #gate }
SoilTransactionManager >> closeGateAndDrainWithin: aDuration [
	"Close the gate and wait until every transaction that was open has ended, so that
	nobody else is in the database. If some are still open after aDuration the gate is
	opened again and SoilDatabaseBusy tells which ones. A transaction of the caller
	counts too: it has to be finished before."
	| deadline |
	self closeGate.
	deadline := DateAndTime now + aDuration.
	[ [ semaphore critical: [ transactions isEmpty ] ] whileFalse: [
		DateAndTime now > deadline ifTrue: [
			SoilDatabaseBusy new
				transactions: (semaphore critical: [ transactions copy ]);
				signal: 'transactions are still open' ].
		(Delay forMilliseconds: 10) wait ] ]
			ifCurtailed: [ self openGate ]
]

{ #category : #'commit/abort' }
SoilTransactionManager >> commitAndContinueTransaction: aTransaction [ 	
	aTransaction announceAboutToCommit.
	aTransaction basicCommit.
	self announceEndOfCommitOf: aTransaction.
	aTransaction needsCommit ifTrue: [ 
		soil checkpoint ].
	aTransaction continue
]

{ #category : #'commit/abort' }
SoilTransactionManager >> commitTransaction: aTransaction [ 	
	| modified |
	aTransaction announceAboutToCommit.
	aTransaction basicCommit.
	self announceEndOfCommitOf: aTransaction.
	modified := aTransaction needsCommit .
	aTransaction basicAbort.
	self removeTransaction: aTransaction.
	modified ifTrue: [ 
		soil checkpoint ].

]

{ #category : #gate }
SoilTransactionManager >> gateDo: aBlock [
	"Run aBlock with the gate closed, and open it again afterwards however aBlock ends.
	The process that holds the gate already may nest: it just runs aBlock."
	self gateHolder == Processor activeProcess ifTrue: [ ^ aBlock value ].
	self closeGate.
	^ aBlock ensure: [ self openGate ]
]

{ #category : #gate }
SoilTransactionManager >> gateHolder [
	"the process that closed the gate, nil if it is open. A holder that has died without
	opening the gate would keep everybody out for good, so it counts as not there"
	^ gateHolder ifNotNil: [
		gateHolder isTerminated
			ifTrue: [ gateHolder := nil ]
			ifFalse: [ gateHolder ] ]
]

{ #category : #initialization }
SoilTransactionManager >> initialize [ 
	super initialize.
	transactions := OrderedCollection new.
	semaphore := Semaphore forMutualExclusion 
]

{ #category : #gate }
SoilTransactionManager >> isGateClosed [
	^ self gateHolder notNil
]

{ #category : #'instance creation' }
SoilTransactionManager >> newTransaction: aClass readVersion: version [ 
	| txn |
	txn := aClass new 
		soil: soil;
		readVersion: version;
		start;
		yourself.
	self addTransaction: txn.
	soil notificationHandler transactionCreated: txn.
	^ txn
]

{ #category : #gate }
SoilTransactionManager >> openGate [
	"only the process that closed the gate may open it"
	semaphore critical: [
		self gateHolder == Processor activeProcess ifFalse: [
			^ SoilGateClosed new
				holder: self gateHolder;
				signal: 'only the process that closed the gate can open it' ].
		gateHolder := nil ].
	soil ifNotNil: [ soil emit: 'gate opened' ]
]

{ #category : #removing }
SoilTransactionManager >> removeTransaction: aSoilTransaction [ 
	semaphore critical: [  
		transactions remove: aSoilTransaction ]
]

{ #category : #versions }
SoilTransactionManager >> smallestReadVersion [ 
	"detect the smallest read version currently in use. The versions are taken under
	the semaphore that guards adding and removing: read without it, the last transaction
	can be removed between the test for emptiness and #min:, which then fails on an
	empty collection"
	| readVersions |
	readVersions := semaphore critical: [
		transactions collect: [ :each | each readVersion ] ].
	^ readVersions
		ifNotEmpty: [ readVersions min ]
		ifEmpty: [ nil ]
]

{ #category : #accessing }
SoilTransactionManager >> soil: aSoil [ 
	soil := aSoil
]
