"
Tests of what SoilRecordCache and SoilRecordCacheAccess count: for each access its hits, misses, evictions, refusals, write-throughs, entries, weight and miss durations, at the store its slots, hand and contended entries, and the epoch with the age histogram. Two accesses share one store in most of them, because the numbers have to be right there.
"
Class {
	#name : #SoilRecordCacheMetricsTest,
	#superclass : #TestCase,
	#instVars : [
		'cache',
		'access',
		'other'
	],
	#category : #'Soil-Core-Tests-Cache'
}

{ #category : #running }
SoilRecordCacheMetricsTest >> record: aWeight at: anIndex [
	^ SoilRecordCacheTestRecord weight: aWeight index: anIndex
]

{ #category : #running }
SoilRecordCacheMetricsTest >> setUp [
	super setUp.
	cache := SoilRecordCache new
		initialCapacity: 4;
		maximumWeight: 4;
		yourself.
	access := cache newAccessNamed: 'a'.
	other := cache newAccessNamed: 'b'
]

{ #category : #tests }
SoilRecordCacheMetricsTest >> testAccessCountsOnlyItsOwnHitsAndMisses [
	access at: 1 put: (self record: 1 at: 1).
	other at: 1 put: (self record: 1 at: 1).
	2 timesRepeat: [ access at: 1 ifAbsentPut: [ self fail ] ].
	other at: 1 ifAbsentPut: [ self fail ].
	access at: 2 ifAbsentPut: [ self record: 1 at: 2 ].
	self assert: access hits equals: 2.
	self assert: access misses equals: 1.
	self assert: other hits equals: 1.
	self assert: other misses equals: 0.
	self assert: access size equals: 2.
	self assert: other size equals: 1
]

{ #category : #tests }
SoilRecordCacheMetricsTest >> testAdvanceEpoch [
	self assert: cache epoch equals: 0.
	self assert: cache advanceEpoch equals: 1.
	cache advanceEpoch.
	self assert: cache epoch equals: 2
]

{ #category : #tests }
SoilRecordCacheMetricsTest >> testAgeHistogramByAccessAndClass [
	| histogram |
	cache maximumWeight: 100.
	1 to: 3 do: [ :each | access at: each put: (self record: each at: each) ].
	other at: 1 put: (self record: 10 at: 1).
	cache epoch: 3.
	other at: 2 put: (self record: 20 at: 2).
	cache epoch: 7.
	"a hit moves the record to the epoch of now"
	access at: 1 ifAbsentPut: [ self fail ].
	histogram := cache ageHistogramBoundaries: #(1 5) chunkSize: 2.
	self assert: histogram boundaries equals: #(1 5).
	self assert: histogram classCount equals: 3.
	self assert: (histogram countsFor: access) equals: #(1 0 2).
	self assert: (histogram weightsFor: access) equals: #(1 0 5).
	self assert: (histogram countsFor: other) equals: #(0 1 1).
	self assert: (histogram weightsFor: other) equals: #(0 20 10).
	self assert: histogram totalCount equals: 5.
	self assert: histogram totalWeight equals: cache totalWeight
]

{ #category : #tests }
SoilRecordCacheMetricsTest >> testAgeHistogramChunksGiveTheSameAnswer [
	| whole |
	cache maximumWeight: 100.
	1 to: 9 do: [ :each |
		cache epoch: each.
		(each odd ifTrue: [ access ] ifFalse: [ other ])
			at: each put: (self record: each at: each) ].
	cache epoch: 12.
	whole := cache ageHistogramBoundaries: #(3 6) chunkSize: 1000.
	#(1 2 3 4 9 10) do: [ :chunk | | chunked |
		chunked := cache ageHistogramBoundaries: #(3 6) chunkSize: chunk.
		self assert: (chunked countsFor: access) equals: (whole countsFor: access).
		self assert: (chunked weightsFor: other) equals: (whole weightsFor: other) ].
	self assert: whole totalCount equals: 9
]

{ #category : #tests }
SoilRecordCacheMetricsTest >> testAgeHistogramDefaults [
	| histogram |
	access at: 1 put: (self record: 1 at: 1).
	histogram := cache ageHistogram.
	self assert: histogram boundaries equals: SoilRecordCacheAgeHistogram defaultBoundaries.
	self assert: histogram classCount equals: SoilRecordCacheAgeHistogram defaultBoundaries size + 1.
	self assert: (histogram countsFor: access) first equals: 1.
	"an access without records has all zeros"
	self assert: (histogram countsFor: other) equals: (Array new: histogram classCount withAll: 0)
]

{ #category : #tests }
SoilRecordCacheMetricsTest >> testAgeHistogramLeavesOutFreeSlots [
	cache maximumWeight: 100.
	1 to: 3 do: [ :each | access at: each put: (self record: 1 at: each) ].
	other at: 1 put: (self record: 1 at: 1).
	access removeAll.
	self assert: cache ageHistogram totalCount equals: 1.
	self assert: cache ageHistogram totalWeight equals: 1.
	other close.
	self assert: cache ageHistogram totalCount equals: 0
]

{ #category : #tests }
SoilRecordCacheMetricsTest >> testContendedEntriesAreCounted [
	| holding gate done |
	holding := Semaphore new.
	gate := Semaphore new.
	done := Semaphore new.
	100 timesRepeat: [ cache lookup: 1 for: access ].
	self assert: cache statistics contendedEntries equals: 0.
	[ cache critical: [ holding signal. gate wait ] ] fork.
	holding wait.
	"the holder came to a free lock"
	self assert: cache statistics contendedEntries equals: 0.
	[ cache lookup: 1 for: access. done signal ] fork.
	Processor yield.
	"this one found it owned and waits"
	self assert: cache statistics contendedEntries equals: 1.
	gate signal.
	self assert: (done waitTimeoutSeconds: 2) not.
	self assert: cache statistics contendedEntries equals: 1
]

{ #category : #tests }
SoilRecordCacheMetricsTest >> testEvictionIsCountedAtTheVictim [
	1 to: 4 do: [ :each | access at: each put: (self record: 1 at: each) ].
	other at: 1 put: (self record: 1 at: 1).
	self assert: access statistics evictions equals: 1.
	self assert: other statistics evictions equals: 0.
	self assert: access size equals: 3.
	self assert: other size equals: 1.
	self assert: access weight equals: 3.
	self assert: other weight equals: 1.
	"replacing and removing are not evictions"
	other at: 1 put: (self record: 1 at: 1).
	other removeAll.
	self assert: other statistics evictions equals: 0.
	self assert: access statistics evictions equals: 1
]

{ #category : #tests }
SoilRecordCacheMetricsTest >> testMissDurationsCountOnlyLoadsThatEnd [
	access at: 1 ifAbsentPut: [ (Delay forMilliseconds: 20) wait. self record: 1 at: 1 ].
	self assert: access misses equals: 1.
	self assert: access statistics missDurations equals: 1.
	self assert: access statistics missMicroseconds >= 15000.
	"a load that raises is a miss without a duration"
	[ access at: 2 ifAbsentPut: [ Error signal: 'no record' ] ] on: Error do: [ :e | e return ].
	self assert: access misses equals: 2.
	self assert: access statistics missDurations equals: 1.
	self assert: other statistics missDurations equals: 0.
	self assert: other statistics missMicroseconds equals: 0
]

{ #category : #tests }
SoilRecordCacheMetricsTest >> testReadersOfAccessAndStore [
	| copy |
	access at: 1 put: (self record: 2 at: 1).
	access at: 1 ifAbsentPut: [ self fail ].
	"the access"
	self assert: access name equals: 'a'.
	self assert: access size equals: 1.
	self assert: access weight equals: 2.
	self assert: access statistics hits equals: 1.
	self assert: access statistics writes equals: 1.
	"the store"
	self assert: cache totalWeight equals: 2.
	self assert: cache maximumWeight equals: 4.
	self assert: cache maximumEntryWeight equals: 4.
	self assert: cache occupiedSlots equals: 1.
	self assert: cache freeSlotCount equals: 3.
	self assert: cache capacity equals: 4.
	self assert: cache epoch equals: 0.
	self assert: cache statistics handRuns equals: 0.
	"a copy of the statistics is not touched by later counts"
	copy := access statistics copy.
	access at: 1 ifAbsentPut: [ self fail ].
	self assert: copy hits equals: 1.
	self assert: access statistics hits equals: 2
]

{ #category : #tests }
SoilRecordCacheMetricsTest >> testRejectionsAreCountedAtTheAccess [
	cache maximumEntryWeight: 2.
	access at: 1 put: (self record: 3 at: 1).
	access at: 2 ifAbsentPut: [ self record: 3 at: 2 ].
	other at: 1 put: (self record: 1 at: 1).
	self assert: access statistics rejections equals: 2.
	self assert: other statistics rejections equals: 0.
	self assert: access weight equals: 0.
	self assert: access size equals: 0.
	"a closed access refuses nothing, it takes nothing"
	access close.
	access at: 3 put: (self record: 3 at: 3).
	self assert: access statistics rejections equals: 2
]

{ #category : #tests }
SoilRecordCacheMetricsTest >> testStatisticsAddUp [
	| sum |
	access at: 1 put: (self record: 1 at: 1).
	access at: 1 ifAbsentPut: [ self fail ].
	other at: 2 ifAbsentPut: [ self record: 1 at: 2 ].
	sum := access statistics + other statistics.
	self assert: sum hits equals: 1.
	self assert: sum misses equals: 1.
	self assert: sum writes equals: 1.
	self assert: sum missDurations equals: 1.
	"the sum is a new object, the counted ones are not touched"
	self assert: access statistics hits equals: 1.
	self assert: other statistics hits equals: 0.
	self assert: (sum hitRatio - 0.5) abs < 1.0e-9
]

{ #category : #tests }
SoilRecordCacheMetricsTest >> testStoreSlotsAndHand [
	self assert: cache capacity equals: 4.
	self assert: cache occupiedSlots equals: 0.
	self assert: cache freeSlotCount equals: 4.
	1 to: 4 do: [ :each | access at: each put: (self record: 1 at: each) ].
	self assert: cache occupiedSlots equals: 4.
	self assert: cache freeSlotCount equals: 0.
	self assert: cache statistics handRuns equals: 0.
	self assert: cache statistics handSteps equals: 0.
	"a record of weight 3 sends the hand over three slots without a bit"
	access at: 5 put: (self record: 3 at: 5).
	self assert: cache statistics handRuns equals: 1.
	self assert: cache statistics handSteps equals: 3.
	self assert: cache occupiedSlots equals: 2.
	self assert: cache freeSlotCount equals: 2.
	"the store grows by doubling, twice here"
	cache maximumWeight: 100.
	6 to: 12 do: [ :each | other at: each put: (self record: 1 at: each) ].
	self assert: cache capacity equals: 16.
	self assert: cache occupiedSlots equals: 9.
	self assert: cache freeSlotCount equals: 7.
	self assert: cache statistics handRuns equals: 1
]

{ #category : #tests }
SoilRecordCacheMetricsTest >> testSumOfWeightsIsTheWeightOfTheStore [
	cache maximumWeight: 20.
	1 to: 5 do: [ :each | access at: each put: (self record: each at: each) ].
	1 to: 3 do: [ :each | other at: each ifAbsentPut: [ self record: each * 2 at: each ] ].
	self assert: access weight + other weight equals: cache totalWeight.
	self assert: access storeWeight equals: cache totalWeight.
	self assert: other storeWeight equals: cache totalWeight.
	access at: 3 put: (self record: 1 at: 3).
	other removeAll.
	self assert: access weight + other weight equals: cache totalWeight.
	self assert: other weight equals: 0
]

{ #category : #tests }
SoilRecordCacheMetricsTest >> testWeightFollowsReplaceRejectRemoveAndClose [
	cache maximumWeight: 20.
	cache maximumEntryWeight: 6.
	access at: 1 put: (self record: 3 at: 1).
	access at: 2 put: (self record: 2 at: 2).
	other at: 1 put: (self record: 4 at: 1).
	self assert: access weight equals: 5.
	self assert: other weight equals: 4.
	"replaced by one of another weight"
	access at: 1 put: (self record: 5 at: 1).
	self assert: access weight equals: 7.
	"refused for its weight: the old entry of that index goes, its weight with it"
	access at: 1 put: (self record: 7 at: 1).
	self assert: access weight equals: 2.
	self assert: access size equals: 1.
	"a miss that loads"
	access at: 3 ifAbsentPut: [ self record: 6 at: 3 ].
	self assert: access weight equals: 8.
	self assert: access weight + other weight equals: cache totalWeight.
	"emptied, and closed"
	access removeAll.
	self assert: access weight equals: 0.
	other at: 2 put: (self record: 1 at: 2).
	other close.
	self assert: other weight equals: 0.
	self assert: cache totalWeight equals: 0
]

{ #category : #tests }
SoilRecordCacheMetricsTest >> testWeightOfAnEvictedRecordLeavesItsAccess [
	1 to: 4 do: [ :each | access at: each put: (self record: 1 at: each) ].
	other at: 1 put: (self record: 3 at: 1).
	self assert: access weight equals: 1.
	self assert: other weight equals: 3.
	self assert: access weight + other weight equals: cache totalWeight
]

{ #category : #tests }
SoilRecordCacheMetricsTest >> testWritesAreCounted [
	access at: 1 put: (self record: 1 at: 1).
	access at: 1 put: (self record: 1 at: 1).
	other at: 1 put: (self record: 1 at: 1).
	self assert: access statistics writes equals: 2.
	self assert: other statistics writes equals: 1.
	access at: 2 ifAbsentPut: [ self record: 1 at: 2 ].
	self assert: access statistics writes equals: 2
]
