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
SoilRecordCacheTest >> record: aWeight [
	"a stand-in for a record, the first element is its weight"
	^ { aWeight }
]

{ #category : #running }
SoilRecordCacheTest >> setUp [
	super setUp.
	cache := SoilRecordCache new
		initialCapacity: 4;
		maximumWeight: 4;
		computeWeight: #first;
		yourself.
	access := cache newAccessNamed: 'a'
]

{ #category : #tests }
SoilRecordCacheTest >> testAccessEvictsFromTheOther [
	| other |
	other := cache newAccessNamed: 'b'.
	1 to: 4 do: [ :each | access at: each put: (self record: 1) ].
	other at: 1 put: (self record: 1).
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
	[ access at: 2 ifAbsentPut: [ self record: 1 ].
		access at: 3 put: (self record: 1).
		done signal ] fork.
	self assert: (done waitTimeoutSeconds: 2) not.
	self assert: cache totalWeight equals: 2
]

{ #category : #tests }
SoilRecordCacheTest >> testCloseReleasesAtOnce [
	| other mine |
	other := cache newAccessNamed: 'b'.
	1 to: 2 do: [ :each | access at: each put: (self record: 1) ].
	3 to: 4 do: [ :each | other at: each put: (self record: 1) ].
	access close.
	self assert: access isClosed.
	self assert: access size equals: 0.
	"no hand run is needed: weight and slots are free at once"
	self assert: cache size equals: 2.
	self assert: cache totalWeight equals: 2.
	"the other access reuses the freed slots without evicting"
	other at: 5 put: (self record: 1).
	other at: 6 put: (self record: 1).
	3 to: 6 do: [ :each | self assert: (other includesKey: each) ].
	self assert: cache size equals: 4.
	self assert: cache totalWeight equals: 4.
	self assert: cache capacity equals: 4.
	"a closed access passes through"
	mine := self record: 1.
	self assert: (access at: 9 ifAbsentPut: [ mine ]) identicalTo: mine.
	access at: 10 put: mine.
	self deny: (access includesKey: 9).
	self assert: cache size equals: 4
]

{ #category : #tests }
SoilRecordCacheTest >> testCloseTwice [
	access at: 1 put: (self record: 1).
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
	access at: 2 put: (self record: 1).
	[ access at: 1 ifAbsentPut: [ started signal. gate wait. self record: 1 ].
		done signal ] fork.
	started wait.
	[ access close. closed signal ] fork.
	"close waits on the lock of the access, held over the read"
	Processor yield.
	self assert: (closed waitTimeoutSeconds: 0) not.
	gate signal.
	self assert: (done waitTimeoutSeconds: 2) not.
	self assert: (closed waitTimeoutSeconds: 2) not.
	self assert: access isClosed.
	self assert: cache size equals: 0.
	self assert: cache totalWeight equals: 0.
	self deny: (access includesKey: 1)
]

{ #category : #tests }
SoilRecordCacheTest >> testFreeListIsReused [
	1 to: 4 do: [ :each | access at: each put: (self record: 1) ].
	access removeAll.
	self assert: cache size equals: 0.
	11 to: 14 do: [ :each | access at: each put: (self record: 1) ].
	self assert: cache capacity equals: 4.
	self assert: cache size equals: 4
]

{ #category : #tests }
SoilRecordCacheTest >> testGrowsBeyondInitialCapacity [
	| records |
	cache maximumWeight: 100.
	records := (1 to: 5) collect: [ :each | self record: 1 ].
	records doWithIndex: [ :each :index | access at: index put: each ].
	self assert: cache capacity equals: 8.
	records doWithIndex: [ :each :index |
		self assert: (access at: index ifAbsentPut: [ self fail ]) identicalTo: each ]
]

{ #category : #tests }
SoilRecordCacheTest >> testMaximumEntryWeightDefaultsToBudget [
	self assert: cache maximumEntryWeight equals: 4.
	access at: 1 put: (self record: 4).
	self assert: (access includesKey: 1).
	access at: 2 put: (self record: 5).
	self deny: (access includesKey: 2).
	"a limit above the budget does not let more in than the budget"
	cache maximumEntryWeight: 10.
	access at: 3 put: (self record: 5).
	self deny: (access includesKey: 3)
]

{ #category : #tests }
SoilRecordCacheTest >> testMissEvaluatesBlockOnce [
	| count record |
	count := 0.
	record := self record: 1.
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
	old := self record: 1.
	new := self record: 1.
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
	access at: 1 put: (self record: 1).
	access at: 2 put: (self record: 1).
	"equally old, but only 1 was hit"
	access at: 1 ifAbsentPut: [ self fail ].
	access at: 3 put: (self record: 1).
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
	record := self record: 2.
	self assert: (access at: 1 put: record) identicalTo: record.
	self assert: (access at: 1 ifAbsentPut: [ self fail ]) identicalTo: record.
	self assert: cache totalWeight equals: 2.
	self assert: cache size equals: 1.
	self assert: access name equals: 'a'
]

{ #category : #tests }
SoilRecordCacheTest >> testReferenceBitSparesForOneRound [
	1 to: 4 do: [ :each | access at: each put: (self record: 1) ].
	"a hit sets the bit of 2, the hand takes slot 1 which has none"
	access at: 2 ifAbsentPut: [ self fail ].
	access at: 5 put: (self record: 1).
	self assert: cache hand equals: 1.
	self deny: (access includesKey: 1).
	"the hand clears the bit of 2 and takes 3"
	access at: 6 put: (self record: 1).
	#(2 4 5 6) do: [ :each | self assert: (access includesKey: each) ].
	self deny: (access includesKey: 3).
	self assert: cache totalWeight equals: 4
]

{ #category : #tests }
SoilRecordCacheTest >> testRejectedWriteThroughDropsExistingEntry [
	cache maximumEntryWeight: 2.
	access at: 1 put: (self record: 1).
	access at: 2 put: (self record: 1).
	access at: 1 put: (self record: 3).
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
	heavy := self record: 3.
	2 timesRepeat: [
		self assert: (access at: 1 ifAbsentPut: [ count := count + 1. heavy ]) identicalTo: heavy ].
	"handed through, not cached: the second read loads again"
	self assert: count equals: 2.
	self assert: cache size equals: 0.
	self assert: cache totalWeight equals: 0
]

{ #category : #tests }
SoilRecordCacheTest >> testRemoveAll [
	1 to: 3 do: [ :each | access at: each put: (self record: 1) ].
	access removeAll.
	self assert: access size equals: 0.
	self assert: cache size equals: 0.
	self assert: cache totalWeight equals: 0.
	self deny: (access includesKey: 1)
]

{ #category : #tests }
SoilRecordCacheTest >> testRemoveAllAfterClose [
	access at: 1 put: (self record: 1).
	access close.
	access removeAll.
	self assert: access size equals: 0.
	self assert: cache size equals: 0.
	self assert: cache totalWeight equals: 0
]

{ #category : #tests }
SoilRecordCacheTest >> testTwoAccessesDoNotDisturbEachOther [
	| other mine theirs |
	other := cache newAccessNamed: 'b'.
	mine := self record: 1.
	theirs := self record: 1.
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
	1 to: 4 do: [ :each | access at: each put: (self record: 1) ].
	access at: 5 put: (self record: 3).
	#(1 2 3) do: [ :each | self deny: (access includesKey: each) ].
	#(4 5) do: [ :each | self assert: (access includesKey: each) ].
	self assert: cache totalWeight equals: 4.
	"three steps, each taking a slot without a bit"
	self assert: cache hand equals: 3
]

{ #category : #tests }
SoilRecordCacheTest >> testWeightIsMeasuredOnce [
	| record |
	record := self record: 3.
	access at: 1 put: record.
	record at: 1 put: 100.
	self assert: cache totalWeight equals: 3.
	access removeAll.
	self assert: cache totalWeight equals: 0
]

{ #category : #tests }
SoilRecordCacheTest >> testWholeBudgetRecordClearsTheCache [
	1 to: 4 do: [ :each | access at: each put: (self record: 1) ].
	"worst case: every bit set by a hit, two full rounds"
	1 to: 4 do: [ :each | access at: each ifAbsentPut: [ self fail ] ].
	access at: 5 put: (self record: 4).
	self assert: access size equals: 1.
	self assert: cache totalWeight equals: 4.
	self assert: cache hand equals: 4
]
