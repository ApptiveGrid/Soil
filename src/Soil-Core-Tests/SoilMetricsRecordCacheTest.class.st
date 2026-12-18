"
Tests of the numbers SoilMetrics makes of the record caches of a database: sums over its cached segments, not means of their ratios, and the budget and weight of a shared store counted once.
"
Class {
	#name : #SoilMetricsRecordCacheTest,
	#superclass : #TestCase,
	#instVars : [
		'cache',
		'busy',
		'quiet',
		'metrics'
	],
	#category : #'Soil-Core-Tests-Cache'
}

{ #category : #running }
SoilMetricsRecordCacheTest >> setUp [
	super setUp.
	cache := SoilRecordCache new
		maximumWeight: 1000;
		yourself.
	busy := cache newAccessNamed: 'busy'.
	quiet := cache newAccessNamed: 'quiet'.
	metrics := SoilRecordCacheMetricsStub segments: {
		SoilRecordCacheMetricsStubSegment cache: busy.
		SoilRecordCacheMetricsStubSegment cache: quiet }
]

{ #category : #tests }
SoilMetricsRecordCacheTest >> testBudgetAndStoreWeightCountAStoreOnce [
	busy at: 1 put: (SoilRecordCacheTestRecord weight: 3 index: 1).
	quiet at: 1 put: (SoilRecordCacheTestRecord weight: 4 index: 1).
	self assert: metrics objectRecordCacheMaximumSize equals: 1000.
	self assert: metrics objectRecordCacheStoreWeight equals: 7.
	"what the database holds is the sum of its segments, here the same as the store's"
	self assert: metrics objectRecordCacheTotalWeight equals: 7.
	self assert: metrics objectRecordCacheStores size equals: 1
]

{ #category : #tests }
SoilMetricsRecordCacheTest >> testCountersAreSummedOverSegments [
	busy at: 1 put: (SoilRecordCacheTestRecord weight: 1 index: 1).
	busy at: 2 ifAbsentPut: [ SoilRecordCacheTestRecord weight: 1 index: 2 ].
	quiet at: 1 ifAbsentPut: [ SoilRecordCacheTestRecord weight: 1 index: 1 ].
	quiet at: 1 ifAbsentPut: [ self fail ].
	self assert: metrics objectRecordCacheHits equals: 1.
	self assert: metrics objectRecordCacheMisses equals: 2.
	self assert: metrics objectRecordCacheWrites equals: 1.
	self assert: metrics objectRecordCacheMissDurations equals: 2.
	self assert: metrics objectRecordCacheMissMicroseconds >= 0.
	self assert: metrics objectRecordCacheEvictions equals: 0.
	self assert: metrics objectRecordCacheRejections equals: 0.
	self assert: metrics objectRecordCacheSize equals: 3.
	self assert: metrics objectRecordCacheAccesses size equals: 2
]

{ #category : #tests }
SoilMetricsRecordCacheTest >> testHitRatioIsMadeOfSums [
	"one segment with one read, a hit, and one with 99 reads, all misses. The mean of the
	ratios is 0.5, what the database saw is one hit in a hundred reads"
	busy at: 1 put: (SoilRecordCacheTestRecord weight: 1 index: 1).
	busy at: 1 ifAbsentPut: [ self fail ].
	1 to: 99 do: [ :each |
		quiet at: each ifAbsentPut: [ SoilRecordCacheTestRecord weight: 1 index: each ] ].
	self assert: busy hitRatio equals: 1.
	self assert: quiet hitRatio equals: 0.
	self assert: (metrics objectRecordCacheHitRatio - 0.01) abs < 1.0e-9
]

{ #category : #tests }
SoilMetricsRecordCacheTest >> testHitRatioWithoutReads [
	self assert: metrics objectRecordCacheHitRatio equals: 0
]

{ #category : #tests }
SoilMetricsRecordCacheTest >> testSnapshotsAreOneForEachSegmentAndStore [
	busy at: 1 put: (SoilRecordCacheTestRecord weight: 2 index: 1).
	self assert: metrics objectRecordCacheSnapshots size equals: 2.
	self assert: ((metrics objectRecordCacheSnapshots collect: [ :each | each at: #name ]) asArray)
		equals: #('busy' 'quiet').
	self assert: ((metrics objectRecordCacheSnapshots first) at: #weight) equals: 2.
	self assert: metrics objectRecordCacheStoreSnapshots size equals: 1.
	self assert: (metrics objectRecordCacheStoreSnapshots first at: #weight) equals: 2
]
