Class {
	#name : #SoilFileLockRegistryTest,
	#superclass : #TestCase,
	#category : #'Soil-File-Tests'
}

{ #category : #initialization }
SoilFileLockRegistryTest >> setUp [
	super setUp.
	SoilFileLockRegistry reset
]

{ #category : #running }
SoilFileLockRegistryTest >> tearDown [ 
	super tearDown.
	SoilFileLockRegistry reset
]

{ #category : #tests }
SoilFileLockRegistryTest >> testALockOfLengthZeroComesAndGoes [
	"from:length: 0 makes to one less than from, and in a bucket border that is the
	bucket before"
	| registry lock |
	registry := SoilFileLockRegistry forPath: '/tmp/foo'.
	lock := SoilRangeLock from: 64 length: 0 context: Object new.
	lock lockInMemory: registry.
	self assert: registry numberOfLocks equals: 1.
	lock release.
	self assert: registry numberOfLocks equals: 0
]

{ #category : #tests }
SoilFileLockRegistryTest >> testAWideLockConflictsWithASmallOne [
	"a lock over many buckets is kept apart from the others: it still conflicts with
	the small ones, whichever comes first"
	| registry |
	registry := SoilFileLockRegistry forPath: '/tmp/foo'.
	registry lockFrom: 0 to: 10000 for: Object new.
	self
		should: [ registry lockFrom: 5000 to: 5007 for: Object new ]
		raise: SoilAlreadyLocked.
	registry := SoilFileLockRegistry forPath: '/tmp/bar'.
	registry lockFrom: 5000 to: 5007 for: Object new.
	self
		should: [ registry lockFrom: 0 to: 10000 for: Object new ]
		raise: SoilAlreadyLocked
]

{ #category : #tests }
SoilFileLockRegistryTest >> testAcquireAndGarbageCollect [
	| registry |
	registry := SoilFileLockRegistry forPath: '/tmp/foo'.
	self assert: registry numberOfLocks equals: 0.
	self assert: SoilFileLockRegistry numberOfRegistries > 0.
	registry := nil.
	[  SoilFileLockRegistry numberOfRegistries == 0 ] whileFalse: [ Smalltalk garbageCollect ].

	"The registry should have been vanished"
	self assert: SoilFileLockRegistry numberOfRegistries equals: 0.
]

{ #category : #tests }
SoilFileLockRegistryTest >> testAcquireRegistry [ 
	| registry |
	registry := SoilFileLockRegistry forPath: '/tmp/foo'.
	self assert: registry numberOfLocks equals: 0.
	self assert: SoilFileLockRegistry numberOfRegistries equals: 1
]

{ #category : #tests }
SoilFileLockRegistryTest >> testCanonicalizePaths [
	| registry registry2 |
	registry := SoilFileLockRegistry forPath: '/tmp/foo'.
	registry2 := SoilFileLockRegistry forPath: '/tmp/../tmp/foo'.
	self assert: registry == registry2
]

{ #category : #tests }
SoilFileLockRegistryTest >> testCanonicalizePathsTrailingSlash [
	| registry registry2 |
	registry := SoilFileLockRegistry forPath: '/tmp/foo'.
	registry2 := SoilFileLockRegistry forPath: '/tmp/foo/'.
	self assert: registry == registry2
]

{ #category : #tests }
SoilFileLockRegistryTest >> testConflictsAreTheSameAsCheckingEveryLock [
	"the buckets only spare the registry looking at locks far away: taking and letting
	go of locks at random answers what checking against every lock answers. Seeded,
	so a failure comes back the same"
	| registry random reference contexts |
	registry := SoilFileLockRegistry forPath: '/tmp/foo'.
	random := Random seed: 632.
	reference := OrderedCollection new.
	contexts := (1 to: 3) collect: [ :each | Object new ].
	1 to: 3000 do: [ :step | | from length lock conflicts refused |
		(reference isNotEmpty and: [ (random nextInteger: 3) = 1 ])
			ifTrue: [
				lock := reference removeAt: (random nextInteger: reference size).
				lock release ]
			ifFalse: [
				from := random nextInteger: 3000.
				length := #( 0 1 8 8 8 13 64 65 500 1500 ) atRandom: random.
				lock := SoilRangeLock from: from length: length context: (contexts atRandom: random).
				conflicts := reference anySatisfy: [ :each | each conflictsWith: lock ].
				refused := false.
				[ lock lockInMemory: registry ]
					on: SoilAlreadyLocked
					do: [ :error | refused := true ].
				self assert: refused equals: conflicts.
				refused ifFalse: [ reference add: lock ] ].
		self assert: registry numberOfLocks equals: reference size ]
]

{ #category : #tests }
SoilFileLockRegistryTest >> testLockBorderOverlapLowerBound [
	| registry pOne pTwo |
	pOne := Object new.
	pTwo := Object new.
	registry := SoilFileLockRegistry forPath: '/tmp/foo'.
	registry lockFrom: 100 to: 1000 for: pOne.
	self assert: registry numberOfLocks equals: 1.
	"locking from the same context should always work"
	self
		should: [ registry lockFrom: 1 to: 100 for: pTwo ]
		raise: SoilAlreadyLocked 
]

{ #category : #tests }
SoilFileLockRegistryTest >> testLockBorderOverlapUpperBound [
	| registry pOne pTwo |
	pOne := Object new.
	pTwo := Object new.
	registry := SoilFileLockRegistry forPath: '/tmp/foo'.
	registry lockFrom: 100 to: 1000 for: pOne.
	self assert: registry numberOfLocks equals: 1.
	"locking from the same context should always work"
	self
		should: [ registry lockFrom: 1000 to: 2000 for: pTwo ]
		raise: SoilAlreadyLocked 
]

{ #category : #tests }
SoilFileLockRegistryTest >> testLockConflictAcrossABucketBorder [
	"the registry keeps locks in buckets of the file: a lock still runs into one that
	starts in the bucket before"
	| registry |
	registry := SoilFileLockRegistry forPath: '/tmp/foo'.
	registry lockFrom: 60 to: 70 for: Object new.
	self
		should: [ registry lockFrom: 70 to: 80 for: Object new ]
		raise: SoilAlreadyLocked.
	registry lockFrom: 71 to: 80 for: Object new.
	self assert: registry numberOfLocks equals: 2
]

{ #category : #tests }
SoilFileLockRegistryTest >> testLockSameRangeDifferentContext [
	| registry pOne pTwo |
	pOne := Object new.
	pTwo := Object new.
	registry := SoilFileLockRegistry forPath: '/tmp/foo'.
	registry lockFrom: 100 to: 1000 for: pOne.
	self assert: registry numberOfLocks equals: 1.
	"locking from the same context should always work"
	self
		should: [ registry lockFrom: 100 to: 1000 for: pTwo ]
		raise: SoilAlreadyLocked
]

{ #category : #tests }
SoilFileLockRegistryTest >> testLockSameRangeSameContext [
	| registry pOne |
	pOne := Object new.
	registry := SoilFileLockRegistry forPath: '/tmp/foo'.
	registry lockFrom: 100 to: 1000 for: pOne.
	self assert: registry numberOfLocks equals: 1.
	"locking from the same context should always work"
	registry lockFrom: 100 to: 1000 for: pOne.
	self assert: registry numberOfLocks equals: 2.

]

{ #category : #tests }
SoilFileLockRegistryTest >> testLockSameRangeTwoProcesses [
	| registry pOneFailed pTwoFailed |
	registry := SoilFileLockRegistry forPath: '/tmp/foo'.
	pOneFailed := false.
	pTwoFailed := false.
	[ 
		[ registry lockFrom: 100 to: 1000 for: Processor activeProcess ] 
			on: Error do: [ :err| Transcript show: err messageText; cr. pOneFailed := true ] ] fork.
	[ 
		50 milliSeconds wait.
	   [ registry lockFrom: 100 to: 1000 for: Processor activeProcess ] 
			on: Error do: [ :err| pTwoFailed := true ]  ] fork.
	100 milliSeconds wait.
	self assert: registry numberOfLocks equals: 1.
	self deny: pOneFailed.
	self assert: pTwoFailed.
	
]

{ #category : #tests }
SoilFileLockRegistryTest >> testNeighbouringLocksDoNotConflict [
	"object index slots of 8 bytes, each locked by another transaction"
	| registry |
	registry := SoilFileLockRegistry forPath: '/tmp/foo'.
	0 to: 999 do: [ :index |
		registry lockFrom: 100 + (index * 8) to: 107 + (index * 8) for: Object new ].
	self assert: registry numberOfLocks equals: 1000
]

{ #category : #tests }
SoilFileLockRegistryTest >> testTwoRegistries [
	| registry registry2 |
	registry := SoilFileLockRegistry forPath: '/tmp/foo'.
	registry2 := SoilFileLockRegistry forPath: '/tmp/bar'.
	self deny: registry == registry2
]

{ #category : #tests }
SoilFileLockRegistryTest >> testUnlockAWideLock [
	| registry context |
	context := Object new.
	registry := SoilFileLockRegistry forPath: '/tmp/foo'.
	registry lockFrom: 0 to: 10000 for: context.
	registry unlockFrom: 0 to: 10000 for: context.
	self assert: registry numberOfLocks equals: 0.
	registry lockFrom: 5000 to: 5007 for: Object new.
	self assert: registry numberOfLocks equals: 1
]

{ #category : #tests }
SoilFileLockRegistryTest >> testUnlockDifferentContext [
	| registry pOne pTwo |
	pOne := Object new.
	pTwo := Object new.
	registry := SoilFileLockRegistry forPath: '/tmp/foo'.
	registry lockFrom: 100 to: 1000 for: pOne.
	self assert: registry numberOfLocks equals: 1.
	"locking from the same context should always work"
	self 
		should: [ registry unlockFrom: 100 to: 1001 for: pTwo ]
		raise: SoilLockNotFound.

]

{ #category : #tests }
SoilFileLockRegistryTest >> testUnlockInvalidRange [
	| registry pOne |
	pOne := Object new.
	registry := SoilFileLockRegistry forPath: '/tmp/foo'.
	registry lockFrom: 100 to: 1000 for: pOne.
	self assert: registry numberOfLocks equals: 1.
	"locking from the same context should always work"
	self 
		should: [ registry unlockFrom: 100 to: 1001 for: pOne ]
		raise: SoilLockNotFound.

]

{ #category : #tests }
SoilFileLockRegistryTest >> testUnlockRangeSameContext [
	| registry pOne |
	pOne := Object new.
	registry := SoilFileLockRegistry forPath: '/tmp/foo'.
	registry lockFrom: 100 to: 1000 for: pOne.
	self assert: registry numberOfLocks equals: 1.
	"locking from the same context should always work"
	registry unlockFrom: 100 to: 1000 for: pOne.
	self assert: registry numberOfLocks equals: 0.

]
