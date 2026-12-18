Class {
	#name : #SoilSetup,
	#superclass : #Object,
	#instVars : [
		'soil',
		'fsyncEnabled'
	],
	#category : #'Soil-Core-Model'
}

{ #category : #caching }
SoilSetup >> cacheMetaRecords: anInteger [
	soil objectRepository cacheSegmentAt: 0 upTo: anInteger  
]

{ #category : #caching }
SoilSetup >> cacheObjectRecords: anInteger [
	1 to: soil objectRepository segments size do: [:n |
		soil objectRepository cacheSegmentAt: n upTo: anInteger ]
]

{ #category : #caching }
SoilSetup >> cacheObjectRecordsIn: aSoilRecordCache [
	"all object segments of the database, those added later too, cache their records at
	aSoilRecordCache. The meta segment keeps a store of its own. Nothing is marked at the
	store: if it is a SoilSharedRecordCache, its weight and budget are its own, and
	#cacheObjectRecords: and the like are refused afterwards. Not remembered over closing
	the database: do it again after opening"
	soil objectRepository cacheObjectSegmentsIn: aSoilRecordCache
]

{ #category : #caching }
SoilSetup >> cacheObjectRecordsShared [
	"all object segments cache their records in the one store of the image"
	self cacheObjectRecordsIn: SoilSharedRecordCache default
]

{ #category : #caching }
SoilSetup >> cacheObjectRecordsUsing: aBlock [
	1 to: soil objectRepository segments size do: [:n |
		soil objectRepository 
			cacheSegmentAt: n 
			using: aBlock  ]
]

{ #category : #caching }
SoilSetup >> cacheRecords [
	self cacheRecords: self defaultCacheRecordsSize
]

{ #category : #caching }
SoilSetup >> cacheRecords: anInteger [
	self 
		cacheMetaRecords: anInteger;
		cacheObjectRecords: anInteger
]

{ #category : #caching }
SoilSetup >> cacheSegmentAt: index maximumBytes: anInteger [
	self 
		cacheSegmentAt: index 
		using: [ :segment | 
			segment cache
				computeWeight: #soilSizeInMemory;
				maximumWeight: anInteger ]
]

{ #category : #caching }
SoilSetup >> cacheSegmentAt: index using: aBlock [
	soil objectRepository 
		cacheSegmentAt: index
		using: aBlock
]

{ #category : #accessing }
SoilSetup >> defaultCacheRecordsSize [
	^ 1000
]

{ #category : #fsync }
SoilSetup >> disableFsync [ 
	fsyncEnabled := false
]

{ #category : #fsync }
SoilSetup >> enableFsync [ 
	fsyncEnabled := true
]

{ #category : #flushing }
SoilSetup >> flushCachedIndexes [
	soil objectRepository segmentsDo: [ :segment |
		segment flushIndexes ]
]

{ #category : #flushing }
SoilSetup >> flushCachedObjectRecords [
	soil objectRepository segmentsDo: [ :segment |
		segment flushCachedObjectRecords ]
]

{ #category : #flushing }
SoilSetup >> flushCaches [ 
	self 
		flushCachedObjectRecords;
		flushCachedIndexes
]

{ #category : #accessing }
SoilSetup >> fsyncEnabled: anObject [

	fsyncEnabled := anObject
]

{ #category : #initialization }
SoilSetup >> initialize [ 
	super initialize.
	fsyncEnabled := true
]

{ #category : #testing }
SoilSetup >> isFsyncEnabled [ 
	^ fsyncEnabled 
]

{ #category : #caching }
SoilSetup >> maxFragmentFiles:  anInteger [
	soil journal maxFragmentFiles: anInteger
]

{ #category : #accessing }
SoilSetup >> soil: aSoil [ 
	soil := aSoil
]
