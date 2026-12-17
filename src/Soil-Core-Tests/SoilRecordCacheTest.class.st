Class {
	#name : #SoilRecordCacheTest,
	#superclass : #TestCase,
	#instVars : [
		'cache',
		'access'
	],
	#category : #'Soil-Core-Tests-Cache'
}


{ #category : #running }
SoilRecordCacheTest >> record: aWeight at: anIndex [
	"a stand-in for a record of segment 1 with the weight it is cached with"
	^ SoilRecordCacheTestRecord weight: aWeight index: anIndex
]

{ #category : #running }
SoilRecordCacheTest >> setUp [
	super setUp.
	cache := SoilRecordCache new
		initialCapacity: 4;
		maximumWeight: 4;
		yourself.
	access := cache newAccessNamed: 'a'
]

{ #category : #tests }
SoilRecordCacheTest >> testAccessEvictsFromTheOther [
	| other |
	other := cache newAccessNamed: 'b'.
	1 to: 4 do: [ :each | access at: each put: (self record: 1 at: each) ].
	other at: 1 put: (self record: 1 at: 1).
	self deny: (access includesKey: 1).
	self assert: access size equals: 3.
	self assert: other size equals: 1.
	self assert: cache totalWeight equals: 4
]

{ #category : #tests }
SoilRecordCacheTest >> testBlockThatRaisesEntersNothing [
	| done |
	[ access at: 1 ifAbsentPut: [ Error signal: 'no record' ] ] on: Error do: [ :e | e return ].
	self assert: access size equals: 0.
	self assert: cache totalWeight equals: 0.
	"both locks are free: another process is not held up"
	done := Semaphore new.
	[ access at: 2 ifAbsentPut: [ self record: 1 at: 2 ].
		access at: 3 put: (self record: 1 at: 3).
		done signal ] fork.
	self assert: (done waitTimeoutSeconds: 2) not.
	self assert: cache totalWeight equals: 2
]

{ #category : #tests }
SoilRecordCacheTest >> testCloseReleasesAtOnce [
	| other mine |
	other := cache newAccessNamed: 'b'.
	1 to: 2 do: [ :each | access at: each put: (self record: 1 at: each) ].
	3 to: 4 do: [ :each | other at: each put: (self record: 1 at: each) ].
	access close.
	self assert: access isClosed.
	self assert: access size equals: 0.
	"no hand run is needed: weight and slots are free at once"
	self assert: cache size equals: 2.
	self assert: cache totalWeight equals: 2.
	"the other access reuses the freed slots without evicting"
	other at: 5 put: (self record: 1 at: 5).
	other at: 6 put: (self record: 1 at: 6).
	3 to: 6 do: [ :each | self assert: (other includesKey: each) ].
	self assert: cache size equals: 4.
	self assert: cache totalWeight equals: 4.
	self assert: cache capacity equals: 4.
	"a closed access passes through"
	mine := self record: 1 at: 9.
	self assert: (access at: 9 ifAbsentPut: [ mine ]) identicalTo: mine.
	access at: 10 put: (self record: 1 at: 10).
	self deny: (access includesKey: 9).
	self assert: cache size equals: 4
]

{ #category : #tests }
SoilRecordCacheTest >> testCloseTwice [
	access at: 1 put: (self record: 1 at: 1).
	access close.
	access close.
	self assert: access isClosed.
	self assert: cache size equals: 0.
	self assert: cache totalWeight equals: 0
]

{ #category : #tests }
SoilRecordCacheTest >> testCloseWaitsForLoadingMiss [
	| started gate done closed |
	started := Semaphore new.
	gate := Semaphore new.
	done := Semaphore new.
	closed := Semaphore new.
	access at: 2 put: (self record: 1 at: 2).
	[ access at: 1 ifAbsentPut: [ started signal. gate wait. self record: 1 at: 1 ].
		done signal ] fork.
	started wait.
	[ access close. closed signal ] fork.
	"close waits on the lock of the access, held over the read"
	Processor yield.
	self deny: closed isSignaled.
	gate signal.
	self assert: (done waitTimeoutSeconds: 2) not.
	self assert: (closed waitTimeoutSeconds: 2) not.
	self assert: access isClosed.
	self assert: cache size equals: 0.
	self assert: cache totalWeight equals: 0.
	self deny: (access includesKey: 1)
]

{ #category : #tests }
SoilRecordCacheTest >> testComputeWeightOnlyWhileEmpty [
	access at: 1 put: (self record: 1 at: 1).
	self should: [ cache computeWeight: [ :each | 2 ] ] raise: Error.
	access removeAll.
	cache computeWeight: [ :each | 2 ].
	access at: 1 put: (self record: 1 at: 1).
	self assert: cache totalWeight equals: 2.
	access removeAll.
	self assert: cache totalWeight equals: 0
]

{ #category : #tests }
SoilRecordCacheTest >> testFreeListIsReused [
	1 to: 4 do: [ :each | access at: each put: (self record: 1 at: each) ].
	access removeAll.
	self assert: cache size equals: 0.
	11 to: 14 do: [ :each | access at: each put: (self record: 1 at: each) ].
	self assert: cache capacity equals: 4.
	self assert: cache size equals: 4
]

{ #category : #tests }
SoilRecordCacheTest >> testGrowsBeyondInitialCapacity [
	| records |
	cache maximumWeight: 100.
	records := (1 to: 5) collect: [ :each | self record: 1 at: each ].
	records doWithIndex: [ :each :index | access at: index put: each ].
	self assert: cache capacity equals: 8.
	records doWithIndex: [ :each :index |
		self assert: (access at: index ifAbsentPut: [ self fail ]) identicalTo: each ]
]

{ #category : #tests }
SoilRecordCacheTest >> testMaximumEntryWeightDefaultsToBudget [
	self assert: cache maximumEntryWeight equals: 4.
	access at: 1 put: (self record: 4 at: 1).
	self assert: (access includesKey: 1).
	access at: 2 put: (self record: 5 at: 2).
	self deny: (access includesKey: 2).
	"a limit above the budget does not let more in than the budget"
	cache maximumEntryWeight: 10.
	access at: 3 put: (self record: 5 at: 3).
	self deny: (access includesKey: 3)
]

{ #category : #tests }
SoilRecordCacheTest >> testMissEvaluatesBlockOnce [
	| count record |
	count := 0.
	record := self record: 1 at: 7.
	self assert: (access at: 7 ifAbsentPut: [ :index |
		self assert: index equals: 7.
		count := count + 1.
		record ]) identicalTo: record.
	self assert: (access at: 7 ifAbsentPut: [ count := count + 1. nil ]) identicalTo: record.
	self assert: count equals: 1.
	self assert: cache totalWeight equals: 1
]

{ #category : #tests }
SoilRecordCacheTest >> testMissWriteThroughRace [
	| started gate done old new |
	started := Semaphore new.
	gate := Semaphore new.
	done := Semaphore new.
	old := self record: 1 at: 1.
	new := self record: 1 at: 1.
	[ access at: 1 ifAbsentPut: [ started signal. gate wait. old ].
		done signal ] fork.
	started wait.
	[ access at: 1 put: new. done signal ] fork.
	"the writer waits on the lock of the access, held over the read"
	Processor yield.
	gate signal.
	self assert: (done waitTimeoutSeconds: 2) not.
	self assert: (done waitTimeoutSeconds: 2) not.
	self assert: (access at: 1 ifAbsentPut: [ self fail ]) identicalTo: new.
	self assert: cache totalWeight equals: 1
]

{ #category : #tests }
SoilRecordCacheTest >> testNeverHitGoesBeforeHitOnce [
	cache maximumWeight: 2.
	access at: 1 put: (self record: 1 at: 1).
	access at: 2 put: (self record: 1 at: 2).
	"equally old, but only 1 was hit"
	access at: 1 ifAbsentPut: [ self fail ].
	access at: 3 put: (self record: 1 at: 3).
	self assert: (access includesKey: 1).
	self deny: (access includesKey: 2).
	self assert: (access includesKey: 3)
]

{ #category : #tests }
SoilRecordCacheTest >> testNilIsNotEntered [
	self assert: (access at: 1 ifAbsentPut: [ nil ]) isNil.
	self assert: cache size equals: 0
]

{ #category : #tests }
SoilRecordCacheTest >> testPutAndHit [
	| record |
	record := self record: 2 at: 1.
	self assert: (access at: 1 put: record) identicalTo: record.
	self assert: (access at: 1 ifAbsentPut: [ self fail ]) identicalTo: record.
	self assert: cache totalWeight equals: 2.
	self assert: cache size equals: 1.
	self assert: access name equals: 'a'
]

{ #category : #tests }
SoilRecordCacheTest >> testRecordWithOtherIndexIsRefused [
	access at: 1 put: (self record: 1 at: 1).
	self should: [ access at: 1 put: (self record: 1 at: 2) ] raise: Error.
	self should: [ access at: 2 ifAbsentPut: [ self record: 1 at: 3 ] ] raise: Error.
	self should: [ access at: 5 ifAbsentPut: [ self record: 1 at: 1 ] ] raise: Error.
	self assert: (access includesKey: 1).
	self deny: (access includesKey: 2).
	self deny: (access includesKey: 5).
	self assert: cache totalWeight equals: 1.
	access removeAll.
	self assert: cache totalWeight equals: 0
]

{ #category : #tests }
SoilRecordCacheTest >> testRecordWithoutObjectIdIsRefused [
	access at: 1 put: (self record: 1 at: 1).
	self should: [ access at: 1 put: (SoilRecordCacheTestRecord new weight: 1; yourself) ] raise: Error.
	self should: [ access at: 2 ifAbsentPut: [ SoilRecordCacheTestRecord new weight: 1; yourself ] ] raise: Error.
	"nothing was dropped or entered, and the locks are free"
	self assert: (access includesKey: 1).
	self deny: (access includesKey: 2).
	self assert: cache totalWeight equals: 1.
	access at: 3 put: (self record: 1 at: 3).
	self assert: cache totalWeight equals: 2
]

{ #category : #tests }
SoilRecordCacheTest >> testReferenceBitSparesForOneRound [
	1 to: 4 do: [ :each | access at: each put: (self record: 1 at: each) ].
	"a hit sets the bit of 2, the hand takes slot 1 which has none"
	access at: 2 ifAbsentPut: [ self fail ].
	access at: 5 put: (self record: 1 at: 5).
	self assert: cache hand equals: 1.
	self deny: (access includesKey: 1).
	"the hand clears the bit of 2 and takes 3"
	access at: 6 put: (self record: 1 at: 6).
	#(2 4 5 6) do: [ :each | self assert: (access includesKey: each) ].
	self deny: (access includesKey: 3).
	self assert: cache totalWeight equals: 4
]

{ #category : #tests }
SoilRecordCacheTest >> testRejectedWriteThroughDropsExistingEntry [
	cache maximumEntryWeight: 2.
	access at: 1 put: (self record: 1 at: 1).
	access at: 2 put: (self record: 1 at: 2).
	access at: 1 put: (self record: 3 at: 1).
	self deny: (access includesKey: 1).
	self assert: (access includesKey: 2).
	self assert: cache totalWeight equals: 1.
	self assert: cache size equals: 1
]

{ #category : #tests }
SoilRecordCacheTest >> testRejectsAboveMaximumEntryWeight [
	| count heavy |
	cache maximumEntryWeight: 2.
	count := 0.
	heavy := self record: 3 at: 1.
	2 timesRepeat: [
		self assert: (access at: 1 ifAbsentPut: [ count := count + 1. heavy ]) identicalTo: heavy ].
	"handed through, not cached: the second read loads again"
	self assert: count equals: 2.
	self assert: cache size equals: 0.
	self assert: cache totalWeight equals: 0
]

{ #category : #tests }
SoilRecordCacheTest >> testRemoveAll [
	1 to: 3 do: [ :each | access at: each put: (self record: 1 at: each) ].
	access removeAll.
	self assert: access size equals: 0.
	self assert: cache size equals: 0.
	self assert: cache totalWeight equals: 0.
	self deny: (access includesKey: 1)
]

{ #category : #tests }
SoilRecordCacheTest >> testRemoveAllAfterClose [
	access at: 1 put: (self record: 1 at: 1).
	access close.
	access removeAll.
	self assert: access size equals: 0.
	self assert: cache size equals: 0.
	self assert: cache totalWeight equals: 0
]

{ #category : #tests }
SoilRecordCacheTest >> testReplacedRecordIsWeighedAgain [
	access at: 1 put: (self record: 3 at: 1).
	access at: 2 put: (self record: 1 at: 2).
	self assert: cache totalWeight equals: 4.
	"the same index with a record of another weight: the old one leaves with its own weight"
	access at: 1 put: (self record: 2 at: 1).
	self assert: cache totalWeight equals: 3.
	self assert: cache size equals: 2.
	access at: 1 put: (self record: 1 at: 1).
	self assert: cache totalWeight equals: 2.
	access removeAll.
	self assert: cache totalWeight equals: 0
]

{ #category : #tests }
SoilRecordCacheTest >> testTwoAccessesDoNotDisturbEachOther [
	| other mine theirs |
	other := cache newAccessNamed: 'b'.
	mine := self record: 1 at: 1.
	theirs := self record: 1 at: 1.
	access at: 1 put: mine.
	other at: 1 put: theirs.
	self assert: (access at: 1 ifAbsentPut: [ self fail ]) identicalTo: mine.
	self assert: (other at: 1 ifAbsentPut: [ self fail ]) identicalTo: theirs.
	self assert: cache totalWeight equals: 2.
	other removeAll.
	self assert: (access includesKey: 1).
	self assert: cache totalWeight equals: 1
]

{ #category : #tests }
SoilRecordCacheTest >> testWeightDecidesHowManyGo [
	1 to: 4 do: [ :each | access at: each put: (self record: 1 at: each) ].
	access at: 5 put: (self record: 3 at: 5).
	#(1 2 3) do: [ :each | self deny: (access includesKey: each) ].
	#(4 5) do: [ :each | self assert: (access includesKey: each) ].
	self assert: cache totalWeight equals: 4.
	"three steps, each taking a slot without a bit"
	self assert: cache hand equals: 3
]

{ #category : #tests }
SoilRecordCacheTest >> testWholeBudgetRecordClearsTheCache [
	1 to: 4 do: [ :each | access at: each put: (self record: 1 at: each) ].
	"worst case: every bit set by a hit, two full rounds"
	1 to: 4 do: [ :each | access at: each ifAbsentPut: [ self fail ] ].
	access at: 5 put: (self record: 4 at: 5).
	self assert: access size equals: 1.
	self assert: cache totalWeight equals: 4.
	self assert: cache hand equals: 4
]
