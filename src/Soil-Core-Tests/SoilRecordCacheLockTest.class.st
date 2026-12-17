"
I test that the lock of a SoilRecordCache survives what happens to processes: termination inside a hit, while waiting, and right after taking the lock, and many processes of different priorities at once. Every wait has a time limit, so a lost lock ends as a red test and not as a hanging image.
"
Class {
	#name : #SoilRecordCacheLockTest,
	#superclass : #TestCase,
	#instVars : [
		'cache',
		'access',
		'gated',
		'forked'
	],
	#category : #'Soil-Core-Tests-Cache'
}

{ #category : #running }
SoilRecordCacheLockTest >> assertCacheStillWorks [
	"another process gets through a hit, an entry, a size query and a close"
	| done mine other |
	done := Semaphore new.
	mine := { 1 }.
	other := cache newAccessNamed: 'other'.
	self fork: [
		access at: 100 put: mine.
		self assert: (access at: 100 ifAbsentPut: [ self fail ]) identicalTo: mine.
		other at: 1 put: { 1 }.
		self assert: (cache lookup: 1 for: other) notNil.
		cache size.
		other close.
		done signal ] at: Processor userSchedulingPriority.
	self assert: (done waitTimeoutSeconds: 5) not description: 'the lock of the cache is lost'.
	self assert: cache lockOwner isNil
]

{ #category : #running }
SoilRecordCacheLockTest >> defaultTimeLimit [
	^ 40 seconds
]

{ #category : #running }
SoilRecordCacheLockTest >> fork: aBlock at: aPriority [
	| process |
	process := aBlock forkAt: aPriority.
	forked add: process.
	^ process
]

{ #category : #running }
SoilRecordCacheLockTest >> setUp [
	super setUp.
	forked := OrderedCollection new.
	cache := SoilRecordCache new
		initialCapacity: 4;
		maximumWeight: 60;
		computeWeight: #first;
		yourself.
	access := cache newAccessNamed: 'a'.
	gated := SoilRecordCacheGatedAccess cache: cache name: 'gated'.
	gated at: 1 put: { 1 }
]

{ #category : #running }
SoilRecordCacheLockTest >> stormStep: aRandom on: anAccess [
	| key operation |
	key := aRandom nextInteger: 150.
	operation := aRandom nextInteger: 10.
	operation <= 5 ifTrue: [
		^ anAccess at: key ifAbsentPut: [ { (aRandom nextInteger: 3) } ] ].
	operation <= 8 ifTrue: [
		^ anAccess at: key put: { (aRandom nextInteger: 3) } ].
	^ cache lookup: key for: anAccess
]

{ #category : #running }
SoilRecordCacheLockTest >> tearDown [
	forked do: [ :each | each terminate ].
	super tearDown
]

{ #category : #tests }
SoilRecordCacheLockTest >> testLockIsNotReentrant [
	self should: [ cache critical: [ cache critical: [ ] ] ] raise: Error.
	self assert: cache lockOwner isNil.
	self assertCacheStillWorks
]

{ #category : #tests }
SoilRecordCacheLockTest >> testManyProcessesOfDifferentPriorities [
	| accesses priorities finished workers deadline failures closer total |
	accesses := (1 to: 3) collect: [ :each | cache newAccessNamed: 'w' , each printString ].
	priorities := { Processor userBackgroundPriority. Processor userSchedulingPriority. Processor userInterruptPriority }.
	finished := Semaphore new.
	failures := OrderedCollection new.
	deadline := Time millisecondClockValue + 3000.
	workers := (1 to: 12) collect: [ :n | | random target priority |
		random := Random seed: n.
		target := accesses at: n \\ 3 + 1.
		priority := priorities at: n \\ 3 + 1.
		self fork: [
			[ | count |
			count := 0.
			[ Time millisecondClockValue < deadline ] whileTrue: [
				self stormStep: random on: target.
				(count := count + 1) \\ 50 = 0 ifTrue: [
					priority = Processor userBackgroundPriority
						ifTrue: [ Processor yield ]
						ifFalse: [ (Delay forMilliseconds: 1) wait ] ] ] ]
				on: Error
				do: [ :error | failures add: error description ].
			finished signal ] at: priority ].
	"a segment that is opened, filled and closed again and again"
	closer := self fork: [
		[ Time millisecondClockValue < deadline ] whileTrue: [ | mine |
			mine := cache newAccessNamed: 'closing'.
			1 to: 20 do: [ :each | mine at: each put: { 2 } ].
			mine close.
			(Delay forMilliseconds: 1) wait ].
		finished signal ] at: Processor userSchedulingPriority.
	"processes that only hit are started and terminated all the time, one priority below this
	one, so this one stops them anywhere, inside the lock included"
	1 to: 250 do: [ :n | | target victim |
		target := accesses at: n \\ 3 + 1.
		victim := self fork: [
			[ true ] whileTrue: [ cache lookup: n \\ 20 + 1 for: target ] ]
			at: Processor activePriority - 1.
		(Delay forMilliseconds: 3) wait.
		victim terminate ].
	(workers size + 1) timesRepeat: [
		self assert: (finished waitTimeoutSeconds: 15) not description: 'a process hangs, the lock is lost' ].
	self assertEmpty: failures.
	total := 0.
	accesses do: [ :each |
		1 to: 150 do: [ :key | (each at: key ifAbsentPut: [ nil ]) ifNotNil: [ :record | total := total + record first ] ] ].
	self assert: cache totalWeight equals: total.
	self assert: cache totalWeight <= 60.
	self assert: cache size equals: (accesses inject: 0 into: [ :sum :each | sum + each size ]).
	self assert: cache capacity >= cache size.
	self assertCacheStillWorks
]

{ #category : #tests }
SoilRecordCacheLockTest >> testTerminatedAfterTakingTheLock [
	"a process that took the lock and is terminated before it is inside: nothing unwinds"
	| process claimed |
	claimed := Semaphore new.
	process := self fork: [
		cache instVarNamed: #lockOwner put: Processor activeProcess.
		claimed signal.
		Semaphore new wait ] at: Processor userSchedulingPriority.
	claimed wait.
	self assert: cache lockOwner identicalTo: process.
	process terminate.
	self assertCacheStillWorks
]

{ #category : #tests }
SoilRecordCacheLockTest >> testTerminatedInCriticalSectionReleasesTheLock [
	| process inside |
	inside := Semaphore new.
	process := self fork: [ cache critical: [ inside signal. Semaphore new wait ] ] at: Processor userSchedulingPriority.
	inside wait.
	self assert: cache lockOwner identicalTo: process.
	process terminate.
	self assert: cache lockOwner isNil.
	self assertCacheStillWorks
]

{ #category : #tests }
SoilRecordCacheLockTest >> testTerminatedInHitSection [
	| process |
	gated armGate.
	process := self fork: [ gated at: 1 ifAbsentPut: [ self fail ] ] at: Processor userSchedulingPriority.
	gated entered wait.
	self assert: cache lockOwner identicalTo: process.
	process terminate.
	self assert: process isTerminated.
	self assertCacheStillWorks
]

{ #category : #tests }
SoilRecordCacheLockTest >> testTerminatedInHitSectionWhileOthersWait [
	| holder done |
	done := Semaphore new.
	gated armGate.
	holder := self fork: [ gated at: 1 ifAbsentPut: [ self fail ] ] at: Processor userSchedulingPriority.
	gated entered wait.
	3 timesRepeat: [
		self fork: [ access at: 7 put: { 1 }. cache lookup: 7 for: access. done signal ] at: Processor userSchedulingPriority ].
	(Delay forMilliseconds: 50) wait.
	self assert: cache lockOwner identicalTo: holder.
	holder terminate.
	3 timesRepeat: [ self assert: (done waitTimeoutSeconds: 5) not description: 'a waiter did not get through' ].
	self assertCacheStillWorks
]

{ #category : #tests }
SoilRecordCacheLockTest >> testTerminatedWhileWaitingForTheLock [
	| holder waiter |
	gated armGate.
	holder := self fork: [ gated at: 1 ifAbsentPut: [ self fail ] ] at: Processor userSchedulingPriority.
	gated entered wait.
	waiter := self fork: [ cache lookup: 1 for: access ] at: Processor userSchedulingPriority.
	"the waiter yields, then sleeps in its polling loop"
	(Delay forMilliseconds: 50) wait.
	waiter terminate.
	self assert: cache lockOwner identicalTo: holder.
	gated openGate.
	(Delay forMilliseconds: 50) wait.
	self assert: holder isTerminated.
	self assert: cache lockOwner isNil.
	self assertCacheStillWorks
]
