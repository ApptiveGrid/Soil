"
I test SoilCachedObjectSegment on its record cache: a store of its own, an access that is closed with the segment and new when it is opened again, the setup of an embedder, and the record above the maximum that emptied the LRUCache it had before.
"
Class {
	#name : #SoilCachedObjectSegmentTest,
	#superclass : #TestCase,
	#instVars : [
		'soil'
	],
	#category : #'Soil-Core-Tests-Model'
}

{ #category : #helpers }
SoilCachedObjectSegmentTest >> commitLabels: aCollection [
	"commits one object for each label, hung on the root, and answers their object indexes"
	| objects tx |
	objects := aCollection collect: [ :each | SoilTestNestedObject new label: each ].
	tx := soil newTransaction.
	tx root: (SoilTestGraphRoot new nested: objects asArray).
	objects do: [ :each | tx makeRoot: each ].
	tx commit.
	^ self indexes
]

{ #category : #helpers }
SoilCachedObjectSegmentTest >> indexes [
	"the object indexes of the objects under the root, in the order of the labels"
	| tx |
	tx := soil newTransaction.
	^ [ tx root nested collect: [ :each | (tx objectIdOf: each) index ] ] ensure: [ tx abort ]
]

{ #category : #helpers }
SoilCachedObjectSegmentTest >> labels [
	"the labels of the objects under the root, read in a transaction of their own"
	| tx |
	tx := soil newTransaction.
	^ [ tx root nested collect: [ :each | each label ] ] ensure: [ tx abort ]
]

{ #category : #helpers }
SoilCachedObjectSegmentTest >> segment [
	^ soil objectRepository firstSegment
]

{ #category : #initialization }
SoilCachedObjectSegmentTest >> setUp [
	super setUp.
	soil := (Soil new path: 'soil-cached-segment-tests')
		destroy;
		initializeFilesystem;
		yourself
]

{ #category : #running }
SoilCachedObjectSegmentTest >> tearDown [
	soil ifNotNil: [ soil close ].
	super tearDown
]

{ #category : #tests }
SoilCachedObjectSegmentTest >> testCacheMaximumBytesSetsUpTheSegment [
	"SoilSetup>>#cacheSegmentAt:maximumBytes: sets the weight on the cache of the segment, not on the segment"
	soil setup cacheSegmentAt: 1 maximumBytes: 30000.
	self assert: self segment class equals: SoilCachedObjectSegment.
	self assert: self segment cache computeWeight equals: #soilSizeInMemory.
	self assert: self segment cache maximumWeight equals: 30000
]

{ #category : #tests }
SoilCachedObjectSegmentTest >> testCachedSegmentCountsRecordsWhenSetUpByNumber [
	"cacheObjectRecords: n is a number of records, as it was with the LRUCache: each counts for one"
	soil setup cacheObjectRecords: 3.
	self commitLabels: #('one' 'two' 'three' 'four' 'five').
	self assert: self segment cache maximumWeight equals: 3.
	self assert: self segment cache size equals: 3.
	self assert: self segment cache weight equals: 3.
	self assert: self labels equals: #('one' 'two' 'three' 'four' 'five')
]

{ #category : #tests }
SoilCachedObjectSegmentTest >> testCloseAndOpenGiveAnEmptyAccessAtTheSameStore [
	| segment store closedAccess ids |
	soil setup cacheObjectRecords: 1000.
	segment := self segment.
	ids := self commitLabels: #('one' 'two').
	self assert: segment cache size > 0.
	store := segment recordCache.
	closedAccess := segment cache.
	segment close.
	self assert: closedAccess isClosed.
	self assert: closedAccess size equals: 0.
	self assert: store totalWeight equals: 0.
	segment open.
	self deny: segment cache isClosed.
	self deny: segment cache identicalTo: closedAccess.
	self assert: segment recordCache identicalTo: store.
	self assert: segment cache size equals: 0.
	"it fills again, and what it answers is right"
	self assert: self labels equals: #('one' 'two').
	self assert: (segment cache includesKey: ids first).
	self assert: segment cache size > 0
]

{ #category : #tests }
SoilCachedObjectSegmentTest >> testGarbageCollectCloneIsNotCached [
	| clone |
	soil setup cacheObjectRecords: 1000.
	clone := self segment makeGCClone.
	[ self assert: clone class equals: SoilObjectSegment ]
		ensure: [ clone close. clone path ensureDeleteAll ]
]

{ #category : #tests }
SoilCachedObjectSegmentTest >> testGarbageCollectGivesAnEmptyAccessWithRightPositions [
	| segment ids |
	soil setup cacheObjectRecords: 1000.
	segment := self segment.
	ids := self commitLabels: #('one' 'two' 'three').
	self assert: (ids allSatisfy: [ :each | segment cache includesKey: each ]).
	soil checkpoint.
	soil garbageCollect.
	self assert: segment class equals: SoilCachedObjectSegment.
	self deny: segment cache isClosed.
	self assert: segment cache size equals: 0.
	"it fills again from the new files"
	self assert: self labels equals: #('one' 'two' 'three').
	self assert: (ids allSatisfy: [ :each | segment cache includesKey: each ]).
	ids do: [ :each |
		self assert: (segment at: each) position equals: (segment basicAt: each) position ].
	self assert: self labels equals: #('one' 'two' 'three')
]

{ #category : #tests }
SoilCachedObjectSegmentTest >> testGarbageCollectKeepsTheCounters [
	"the garbage collection swaps the files and opens the segment again. That is no restart
	of the counters, only the cached records (positions of the old files) are gone"
	| segment hits misses missDurations |
	soil setup cacheObjectRecords: 1000.
	segment := self segment.
	self commitLabels: #('one' 'two' 'three').
	segment flushCachedObjectRecords.
	self labels.
	self labels.
	hits := segment cache statistics hits.
	misses := segment cache statistics misses.
	missDurations := segment cache statistics missDurations.
	self assert: hits > 0.
	self assert: misses > 0.
	self assert: missDurations > 0.
	soil checkpoint.
	soil garbageCollect.
	"the garbage collection may read through the segment itself, so no equality"
	self assert: segment cache statistics hits >= hits.
	self assert: segment cache statistics misses >= misses.
	self assert: segment cache statistics missDurations >= missDurations.
	self assert: segment cache size equals: 0
]

{ #category : #tests }
SoilCachedObjectSegmentTest >> testMaximumEntryWeightIsReachable [
	"records heavier than the maximum are passed through, lighter ones are cached"
	| ids |
	soil setup cacheObjectRecordsUsing: [ :each |
		each cache
			maximumWeight: 50000;
			maximumEntryWeight: 1000 ].
	ids := self commitLabels: { 'small'. String new: 5000 withAll: $y }.
	self assert: self segment cache maximumEntryWeight equals: 1000.
	self assert: (self segment cache includesKey: ids first).
	self deny: (self segment cache includesKey: ids last).
	self assert: self labels last size equals: 5000
]

{ #category : #tests }
SoilCachedObjectSegmentTest >> testMetaSegmentAndObjectSegmentHaveStoresOfTheirOwn [
	"both have an index 3, a different record each. The first two indexes of the meta segment hold no records, the behavior descriptions start at 3"
	| meta object |
	soil setup
		cacheMetaRecords: 100;
		cacheObjectRecords: 100.
	meta := soil objectRepository metaSegment.
	object := self segment.
	self assert: meta id equals: 0.
	self deny: meta recordCache identicalTo: object recordCache.
	self deny: meta cache identicalTo: object cache.
	self commitLabels: #('one' 'two').
	self assert: (meta at: 3) objectId segment equals: 0.
	self assert: (object at: 3) objectId segment equals: 1.
	self assert: (meta cache includesKey: 3).
	self assert: (object cache includesKey: 3).
	"each answers its own record, also from the cache"
	self assert: (meta at: 3) position equals: (meta basicAt: 3) position.
	self assert: (object at: 3) position equals: (object basicAt: 3) position.
	"flushing one leaves the other"
	object flushCachedObjectRecords.
	self assert: object cache size equals: 0.
	self assert: (meta cache includesKey: 3).
	self assert: meta recordCache totalWeight > 0.
	self assert: object recordCache totalWeight equals: 0
]

{ #category : #tests }
SoilCachedObjectSegmentTest >> testRecordAboveTheMaximumDoesNotPoisonTheCache [
	"with the LRUCache one record above the maximum emptied the cache for good. Now it is not
	taken in, and the segment goes on caching, reading and writing"
	| segment ids misses tx |
	soil setup cacheObjectRecordsUsing: [ :each | each cache maximumWeight: 20000 ].
	segment := self segment.
	"write: the small ones are cached, the big one is passed through"
	ids := self commitLabels: { 'small one'. 'small two'. String new: 60000 withAll: $x }.
	self assert: (segment cache includesKey: ids first).
	self assert: (segment cache includesKey: ids second).
	self deny: (segment cache includesKey: ids last).
	"read: the big one comes from the file every time, the cache keeps what it has"
	misses := segment cache misses.
	segment flushCachedObjectRecords.
	2 timesRepeat: [
		self assert: self labels last size equals: 60000.
		self assert: (segment cache includesKey: ids first).
		self assert: (segment cache includesKey: ids second).
		self deny: (segment cache includesKey: ids last) ].
	self assert: segment cache size >= 2.
	"the small ones are hits now, the big one is a miss"
	segment cache hits > 0 ifFalse: [ self fail: 'no hit' ].
	self assert: segment cache misses > misses.
	"write again, big and small"
	tx := soil newTransaction.
	tx root nested first label: 'changed'.
	tx root nested last label: (String new: 70000 withAll: $z).
	tx commit.
	self assert: self labels first equals: 'changed'.
	self assert: self labels last size equals: 70000.
	self assert: (segment cache includesKey: ids first).
	self deny: (segment cache includesKey: ids last).
	self assert: segment cache weight <= 20000
]

{ #category : #tests }
SoilCachedObjectSegmentTest >> testSegmentAnswersACopyOfTheCachedRecord [
	| ids |
	soil setup cacheObjectRecords: 100.
	ids := self commitLabels: #('one').
	self deny: (self segment at: ids first) identicalTo: (self segment at: ids first).
	self assert: (self segment at: ids first) position equals: (self segment at: ids first) position
]

{ #category : #tests }
SoilCachedObjectSegmentTest >> testSetupAgainKeepsTheRecordsWhenTheWeightIsTheSame [
	"what the Canopy accessor of apptive-base does on a running database: only the budget changes"
	| size |
	soil setup cacheObjectRecordsUsing: [ :segment |
		segment cache
			computeWeight: #soilSizeInMemory;
			maximumWeight: 100000 ].
	self commitLabels: #('one' 'two').
	size := self segment cache size.
	self assert: size > 0.
	soil setup cacheObjectRecordsUsing: [ :segment |
		segment cache
			computeWeight: #soilSizeInMemory;
			maximumWeight: 200000 ].
	self assert: self segment cache maximumWeight equals: 200000.
	self assert: self segment cache size equals: size
]

{ #category : #tests }
SoilCachedObjectSegmentTest >> testSetupLikeApptiveBaseWeighsRecordsByTheirSizeInMemory [
	"the block an embedder gives to #cacheObjectRecordsUsing:, as AGBaseDatabase>>#doSetup does"
	| ids |
	soil setup cacheObjectRecordsUsing: [ :segment |
		segment cache
			computeWeight: #soilSizeInMemory;
			maximumWeight: 100000 ].
	self assert: self segment cache computeWeight equals: #soilSizeInMemory.
	self assert: self segment cache maximumWeight equals: 100000.
	ids := self commitLabels: #('one' 'two').
	self assert: (ids allSatisfy: [ :each | self segment cache includesKey: each ]).
	self assert: self segment cache weight > 0.
	self assert: self segment cache weight <= 100000.
	"the budget acts: a record that does not fit is not cached"
	soil setup cacheObjectRecordsUsing: [ :segment |
		segment cache
			computeWeight: #soilSizeInMemory;
			maximumWeight: 10 ].
	"a lowered budget works when the next record is entered"
	self segment flushCachedObjectRecords.
	self assert: self labels equals: #('one' 'two').
	self assert: self segment cache size equals: 0
]
