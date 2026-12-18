"
I test the record cache of the whole image as an offer: two real databases whose object segments hang at one SoilRecordCache (SoilSetup>>#cacheObjectRecordsIn:), the weights that add up at the store, closing one of them, opening again, the meta segment that keeps a store of its own, and the default that stays local. setUp creates the databases a and b and sets neither of them up; tearDown gives the shared store of the image back.
"
Class {
	#name : #SoilSharedRecordCacheTest,
	#superclass : #TestCase,
	#instVars : [
		'soilA',
		'soilB',
		'store'
	],
	#category : #'Soil-Core-Tests-Cache'
}

{ #category : #helpers }
SoilSharedRecordCacheTest >> commitLabels: aCollection into: aSoil [
	| objects tx |
	objects := aCollection collect: [ :each | SoilTestNestedObject new label: each ].
	tx := aSoil newTransaction.
	tx root: (SoilTestGraphRoot new nested: objects asArray).
	objects do: [ :each | tx makeRoot: each ].
	tx commit
]

{ #category : #helpers }
SoilSharedRecordCacheTest >> freshSoilAt: aString [
	^ (Soil new path: aString)
		destroy;
		initializeFilesystem;
		yourself
]

{ #category : #helpers }
SoilSharedRecordCacheTest >> labelsIn: aSoil [
	"the labels of the objects under the root, read in a transaction of their own"
	| tx |
	tx := aSoil newTransaction.
	^ [ tx root nested collect: [ :each | each label ] ] ensure: [ tx abort ]
]

{ #category : #helpers }
SoilSharedRecordCacheTest >> segmentOf: aSoil [
	^ aSoil objectRepository firstSegment
]

{ #category : #running }
SoilSharedRecordCacheTest >> setUp [
	super setUp.
	soilA := self freshSoilAt: 'soil-shared-cache-a'.
	soilB := self freshSoilAt: 'soil-shared-cache-b'.
	store := SoilRecordCache new
		maximumWeight: 100000000;
		yourself
]

{ #category : #running }
SoilSharedRecordCacheTest >> tearDown [
	soilA ifNotNil: [ soilA isOpen ifTrue: [ soilA close ] ].
	soilB ifNotNil: [ soilB isOpen ifTrue: [ soilB close ] ].
	SoilSharedRecordCache reset.
	super tearDown
]

{ #category : #tests }
SoilSharedRecordCacheTest >> testASegmentAddedLaterJoinsTheStoreWithAnAccessOfItsOwn [
	| added first |
	soilA setup cacheObjectRecordsIn: store.
	added := soilA objectRepository addNewSegment.
	first := self segmentOf: soilA.
	self assert: added class equals: SoilCachedObjectSegment.
	self assert: (soilA objectRepository segmentAt: added id) identicalTo: added.
	self assert: added recordCache identicalTo: store.
	self deny: added cache identicalTo: first cache.
	self assert: added cache name ~= first cache name
]

{ #category : #tests }
SoilSharedRecordCacheTest >> testASharedStoreWeighsBytesWithTheDefaultBudgets [
	| shared |
	shared := SoilSharedRecordCache new.
	self assert: shared computeWeight equals: #cacheWeight.
	self assert: shared maximumWeight equals: 512 * 1024 * 1024.
	self assert: shared maximumEntryWeight equals: 64 * 1024 * 1024
]

{ #category : #tests }
SoilSharedRecordCacheTest >> testAStoreNotToldToBeSharedIsSetThroughItsAccess [
	| cache |
	soilA setup cacheObjectRecordsIn: store.
	cache := (self segmentOf: soilA) cache.
	self deny: store isShared.
	cache maximumWeight: 5000.
	cache maximumEntryWeight: 1000.
	self assert: store maximumWeight equals: 5000.
	self assert: store maximumEntryWeight equals: 1000.
	self deny: store isShared
]

{ #category : #tests }
SoilSharedRecordCacheTest >> testCacheObjectRecordsSharedUsesTheStoreOfTheImage [
	soilA setup
		cacheMetaRecords: 10;
		cacheObjectRecordsShared.
	self assert: (self segmentOf: soilA) recordCache identicalTo: SoilSharedRecordCache default.
	self deny: soilA objectRepository metaSegment recordCache identicalTo: SoilSharedRecordCache default.
	self deny: soilA objectRepository metaSegment recordCache isShared
]

{ #category : #tests }
SoilSharedRecordCacheTest >> testClosingOneDatabaseGivesBackItsWeightAtOnce [
	| accessA accessB weightOfB |
	soilA setup cacheObjectRecordsIn: store.
	soilB setup cacheObjectRecordsIn: store.
	self commitLabels: #('one' 'two') into: soilA.
	self commitLabels: #('three' 'four') into: soilB.
	accessA := (self segmentOf: soilA) cache.
	accessB := (self segmentOf: soilB) cache.
	weightOfB := accessB weight.
	self assert: accessA weight > 0.
	self assert: store totalWeight equals: accessA weight + weightOfB.
	soilA close.
	self assert: accessA isClosed.
	self assert: accessA weight equals: 0.
	self assert: store totalWeight equals: weightOfB.
	self assert: (self labelsIn: soilB) equals: #('three' 'four').
	self assert: accessB weight equals: weightOfB
]

{ #category : #tests }
SoilSharedRecordCacheTest >> testDefaultIsOneStoreUntilItIsReset [
	| first |
	first := SoilSharedRecordCache default.
	self assert: SoilSharedRecordCache default identicalTo: first.
	self assert: first isShared.
	SoilSharedRecordCache reset.
	self deny: SoilSharedRecordCache default identicalTo: first
]

{ #category : #tests }
SoilSharedRecordCacheTest >> testReopeningTheDatabaseNeedsTheSetupAgain [
	| segment |
	soilA setup cacheObjectRecordsIn: store.
	self commitLabels: #('one' 'two') into: soilA.
	soilA close.
	self assert: store totalWeight equals: 0.
	soilA := (Soil new path: 'soil-shared-cache-a')
		open;
		yourself.
	"the repository is built anew with plain segments: local until the setup is done again"
	segment := self segmentOf: soilA.
	self deny: segment class equals: SoilCachedObjectSegment.
	soilA setup cacheObjectRecordsIn: store.
	segment := self segmentOf: soilA.
	self assert: segment recordCache identicalTo: store.
	self assert: segment cache size equals: 0.
	self assert: (self labelsIn: soilA) equals: #('one' 'two').
	self assert: segment cache size > 0.
	self assert: store totalWeight equals: segment cache weight
]

{ #category : #tests }
SoilSharedRecordCacheTest >> testReopeningTheSegmentGivesAnEmptyAccessAtTheSameStore [
	| segment closed |
	soilA setup cacheObjectRecordsIn: store.
	self commitLabels: #('one' 'two') into: soilA.
	segment := self segmentOf: soilA.
	closed := segment cache.
	segment close.
	self assert: store totalWeight equals: 0.
	segment open.
	self assert: segment recordCache identicalTo: store.
	self deny: segment cache identicalTo: closed.
	self assert: segment cache size equals: 0.
	self assert: (self labelsIn: soilA) equals: #('one' 'two').
	self assert: segment cache size > 0
]

{ #category : #tests }
SoilSharedRecordCacheTest >> testTheMetaSegmentKeepsAStoreOfItsOwn [
	soilA setup
		cacheMetaRecords: 10;
		cacheObjectRecordsIn: store.
	soilB setup
		cacheObjectRecordsIn: store;
		cacheMetaRecords: 10.
	{ soilA . soilB } do: [ :each | | meta |
		meta := each objectRepository metaSegment.
		self assert: meta class equals: SoilCachedObjectSegment.
		self deny: meta recordCache identicalTo: store.
		self deny: meta recordCache isShared.
		self assert: meta cache maximumWeight equals: 10 ].
	self deny: soilA objectRepository metaSegment recordCache identicalTo: soilB objectRepository metaSegment recordCache
]

{ #category : #tests }
SoilSharedRecordCacheTest >> testTheSetupOfWeightAndBudgetIsRefusedAtASharedStore [
	| cache |
	store := SoilSharedRecordCache new.
	store maximumWeight: 100000000.
	soilA setup cacheObjectRecordsIn: store.
	cache := (self segmentOf: soilA) cache.
	self should: [ soilA setup cacheObjectRecords: 5 ] raise: Error.
	self should: [ cache maximumWeight: 5 ] raise: Error.
	self should: [ cache maximumEntryWeight: 5 ] raise: Error.
	self should: [ cache computeWeight: [ :each | 1 ] ] raise: Error.
	self assert: store maximumWeight equals: 100000000.
	self assert: store computeWeight equals: #cacheWeight.
	"the store itself is set by its embedder"
	store maximumWeight: 200000000.
	self assert: cache maximumWeight equals: 200000000
]

{ #category : #tests }
SoilSharedRecordCacheTest >> testTwoDatabasesAtOneStoreAddUpTheirWeights [
	| accessA accessB hitsA hitsB |
	soilA setup cacheObjectRecordsIn: store.
	soilB setup cacheObjectRecordsIn: store.
	self commitLabels: #('one' 'two') into: soilA.
	self commitLabels: #('three' 'four') into: soilB.
	accessA := (self segmentOf: soilA) cache.
	accessB := (self segmentOf: soilB) cache.
	self assert: (self segmentOf: soilA) recordCache identicalTo: store.
	self assert: (self segmentOf: soilB) recordCache identicalTo: store.
	self deny: accessA identicalTo: accessB.
	hitsA := accessA hits.
	hitsB := accessB hits.
	self assert: (self labelsIn: soilA) equals: #('one' 'two').
	self assert: (self labelsIn: soilB) equals: #('three' 'four').
	self assert: accessA hits > hitsA.
	self assert: accessB hits > hitsB.
	self assert: accessA weight > 0.
	self assert: accessB weight > 0.
	self assert: store totalWeight equals: accessA weight + accessB weight
]

{ #category : #tests }
SoilSharedRecordCacheTest >> testWithoutTheSetupEverySegmentHasAStoreOfItsOwn [
	soilA setup cacheRecords: 100.
	soilB setup cacheRecords: 100.
	self commitLabels: #('one' 'two') into: soilA.
	self commitLabels: #('three' 'four') into: soilB.
	self assert: (self labelsIn: soilA) equals: #('one' 'two').
	self deny: (self segmentOf: soilA) recordCache identicalTo: (self segmentOf: soilB) recordCache.
	{ soilA . soilB } do: [ :each | | stores |
		stores := each objectRepository allSegments collect: #recordCache.
		self deny: (stores anySatisfy: #isShared).
		self assert: stores asIdentitySet size equals: stores size ].
	self assert: SoilSharedRecordCache default totalWeight equals: 0.
	self assert: SoilSharedRecordCache default size equals: 0
]
