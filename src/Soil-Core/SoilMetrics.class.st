Class {
	#name : #SoilMetrics,
	#superclass : #SoilNotificationHandler,
	#instVars : [
		'transactionsCreated',
		'objectsSerialized',
		'objectsMaterialized',
		'transactionsCommittedReadOnly',
		'transactionsCommittedWrite',
		'transactionsAborted',
		'metaRecordsRead',
		'metaRecordsWritten',
		'objectRecordsRead',
		'objectRecordsWritten'
	],
	#category : #'Soil-Core-Model'
}

{ #category : #metrics }
SoilMetrics >> cachedSegments [
	^ soil objectRepository segments select: [ :each | each isKindOf: SoilCachedObjectSegment  ]
]

{ #category : #initialization }
SoilMetrics >> initialize [ 
	super initialize.
	transactionsCreated := 0.
	transactionsCommittedReadOnly := 0.
	transactionsCommittedWrite := 0.
	transactionsAborted := 0.
	metaRecordsRead := 0.
	metaRecordsWritten := 0. 
	objectRecordsRead := 0.
	objectRecordsWritten := 0.
	objectsSerialized := 0.
	objectsMaterialized := 0
]

{ #category : #metrics }
SoilMetrics >> metaRecordCacheHitRatio [
	| metaSegment |
	metaSegment := soil objectRepository metaSegment.
	^ (metaSegment isKindOf: SoilCachedObjectSegment)
		ifTrue: [ metaSegment cache hitRatio ] 
		ifFalse: [ 0 ]
	
]

{ #category : #metrics }
SoilMetrics >> metaRecordCacheHits [ 
	| metaSegment |
	metaSegment := soil objectRepository metaSegment.
	^ (metaSegment isKindOf: SoilCachedObjectSegment)
		ifTrue: [ metaSegment cache hits ]
		ifFalse: [ 0 ]
]

{ #category : #metrics }
SoilMetrics >> metaRecordCacheMaximumSize [
	| metaSegment |
	metaSegment := soil objectRepository metaSegment.
	^ (metaSegment isKindOf: SoilCachedObjectSegment)
		ifTrue: [ metaSegment cache maximumWeight ]
		ifFalse: [ 0 ]
]

{ #category : #metrics }
SoilMetrics >> metaRecordCacheMisses [
	| metaSegment |
	metaSegment := soil objectRepository metaSegment.
	^ (metaSegment isKindOf: SoilCachedObjectSegment)
		ifTrue: [ metaSegment cache misses ]
		ifFalse: [ 0 ]
]

{ #category : #metrics }
SoilMetrics >> metaRecordCacheSize [
	| metaSegment |
	metaSegment := soil objectRepository metaSegment.
	^ (metaSegment isKindOf: SoilCachedObjectSegment)
		ifTrue: [ metaSegment cache size ]
		ifFalse: [ 0 ]
]

{ #category : #metrics }
SoilMetrics >> metaRecordCacheSnapshot [
	"the counters of the cache of the meta segment by name, nil if it has none"
	| metaSegment |
	metaSegment := soil objectRepository metaSegment.
	^ (metaSegment isKindOf: SoilCachedObjectSegment)
		ifTrue: [ metaSegment cache snapshot ]
		ifFalse: [ nil ]
]

{ #category : #metrics }
SoilMetrics >> metaRecordCacheTotalWeight [
	| metaSegment |
	metaSegment := soil objectRepository metaSegment.
	^ (metaSegment isKindOf: SoilCachedObjectSegment)
		ifTrue: [ metaSegment cache weight ]
		ifFalse: [ 0 ]
]

{ #category : #metrics }
SoilMetrics >> metaRecordsRead [
	^ metaRecordsRead
]

{ #category : #metrics }
SoilMetrics >> metaRecordsWritten [
	^ metaRecordsWritten
]

{ #category : #counting }
SoilMetrics >> objectMaterialized: anObject [
	objectsMaterialized := objectsMaterialized + 1
]

{ #category : #metrics }
SoilMetrics >> objectRecordCacheAccesses [
	"the accesses of the cached object segments, one for each segment"
	^ self cachedSegments collect: [ :each | each cache ]
]

{ #category : #metrics }
SoilMetrics >> objectRecordCacheEvictions [
	"records of this database that the hand took out, also when it was entering another one's"
	^ self cachedSegments inject: 0 into: [ :sum :each | sum + each cache evictions ]
]

{ #category : #metrics }
SoilMetrics >> objectRecordCacheHitRatio [
	"hits per read over all the cached segments, from the sums of hits and misses. The mean of
	the ratios of the segments, which this answered before, counted a segment with a handful
	of reads as much as one with millions"
	| hits reads |
	hits := self objectRecordCacheHits.
	reads := hits + self objectRecordCacheMisses.
	^ reads = 0
		ifTrue: [ 0 ]
		ifFalse: [ hits / reads asFloat ]
]

{ #category : #metrics }
SoilMetrics >> objectRecordCacheHits [ 
	^ self cachedSegments 
		ifNotEmpty: [:segments | segments sum: [ :each | each cache hits ] ]
		ifEmpty: 0
]

{ #category : #metrics }
SoilMetrics >> objectRecordCacheMaximumSize [
	"the budgets of the stores behind the cached segments, each store once: segments that
	share a store do not count its budget more than once"
	^ self objectRecordCacheStores inject: 0 into: [ :sum :each | sum + each maximumWeight ]
]

{ #category : #metrics }
SoilMetrics >> objectRecordCacheMissDurations [
	"the number of timed loads, to divide #objectRecordCacheMissMicroseconds by"
	^ self cachedSegments inject: 0 into: [ :sum :each | sum + each cache missDurations ]
]

{ #category : #metrics }
SoilMetrics >> objectRecordCacheMissMicroseconds [
	"the time the loads of misses took, summed, in microseconds"
	^ self cachedSegments inject: 0 into: [ :sum :each | sum + each cache missMicroseconds ]
]

{ #category : #metrics }
SoilMetrics >> objectRecordCacheMisses [
	^ self cachedSegments 
		ifNotEmpty: [:segments | segments sum: [ :each | each cache misses ] ]
		ifEmpty: 0
]

{ #category : #metrics }
SoilMetrics >> objectRecordCacheRejections [
	"records of this database that were not cached for their weight"
	^ self cachedSegments inject: 0 into: [ :sum :each | sum + each cache rejections ]
]

{ #category : #metrics }
SoilMetrics >> objectRecordCacheSize [
	^ self cachedSegments 
		ifNotEmpty: [:segments | (segments collect: [ :each | each cache size ]) sum ]
		ifEmpty: 0
	
]

{ #category : #metrics }
SoilMetrics >> objectRecordCacheSnapshots [
	"the counters of each cached object segment by name, with the name of the access (the
	database and the segment) in it, for an embedder to label them. Hits, misses, evictions,
	rejections, writes, entries, weight, missDurations, missMicroseconds"
	^ self objectRecordCacheAccesses collect: [ :each | each snapshot ]
]

{ #category : #metrics }
SoilMetrics >> objectRecordCacheStoreSnapshots [
	"what the stores behind the cached segments know, one for each store: its weight, slots,
	hand and contended entries. Not this database's alone when a store is shared"
	^ self objectRecordCacheStores collect: [ :each | each snapshot ]
]

{ #category : #metrics }
SoilMetrics >> objectRecordCacheStoreWeight [
	"the weight of the stores behind the cached segments, each store once"
	^ self objectRecordCacheStores inject: 0 into: [ :sum :each | sum + each totalWeight ]
]

{ #category : #metrics }
SoilMetrics >> objectRecordCacheStores [
	"the stores behind the cached segments, each one once"
	| stores |
	stores := OrderedCollection new.
	self cachedSegments do: [ :each |
		(stores includes: each recordCache) ifFalse: [ stores add: each recordCache ] ].
	^ stores
]

{ #category : #metrics }
SoilMetrics >> objectRecordCacheTotalWeight [
	"the weight of the records of this database, which is the sum of what its segments hold.
	At a shared store that is less than the weight of the store (#objectRecordCacheStoreWeight)"
	^ self cachedSegments inject: 0 into: [ :sum :each | sum + each cache weight ]
]

{ #category : #metrics }
SoilMetrics >> objectRecordCacheWrites [
	"write-throughs of this database's segments"
	^ self cachedSegments inject: 0 into: [ :sum :each | sum + each cache writes ]
]

{ #category : #metrics }
SoilMetrics >> objectRecordsRead [
	^ objectRecordsRead
]

{ #category : #metrics }
SoilMetrics >> objectRecordsWritten [
	^ objectRecordsWritten
]

{ #category : #counting }
SoilMetrics >> objectSerialized: aString [ 
	objectsSerialized := objectsSerialized + 1
]

{ #category : #metrics }
SoilMetrics >> objectsMaterialized [

	^ objectsMaterialized
]

{ #category : #metrics }
SoilMetrics >> objectsSerialized [

	^ objectsSerialized
]

{ #category : #metrics }
SoilMetrics >> oldestReaderLag [
	"How many versions have been committed since the oldest open transaction took its
	read version. Nothing those commits superseded can be discarded while it stays
	open - neither by the index cleaner nor by a garbage collect. Zero with nothing
	open, and zero on a database nobody writes to, where holding on costs nothing"
	^ soil transactionManager smallestReadVersion
		ifNil: [ 0 ]
		ifNotNil: [ :version | soil control databaseVersion - version ]
]

{ #category : #counting }
SoilMetrics >> recordRead: aSoilPersistentClusterVersion [ 
	(aSoilPersistentClusterVersion objectId isMeta)
		ifTrue: [ metaRecordsRead := metaRecordsRead + 1 ]
		ifFalse: [ objectRecordsRead := objectRecordsRead + 1 ]
]

{ #category : #counting }
SoilMetrics >> recordWritten: anObjectId [
	anObjectId isMeta 
		ifTrue: [ metaRecordsWritten := metaRecordsWritten + 1 ]
		ifFalse: [ objectRecordsWritten := objectRecordsWritten + 1 ]
]

{ #category : #counting }
SoilMetrics >> transactionAborted: aSoilTransaction [ 
	transactionsAborted := transactionsAborted + 1
]

{ #category : #counting }
SoilMetrics >> transactionCommitted: aSoilTransaction [ 
	super transactionCommitted: aSoilTransaction. 
	aSoilTransaction needsCommit 
		ifTrue: [ transactionsCommittedWrite := transactionsCommittedWrite + 1 ]
		ifFalse: [ transactionsCommittedReadOnly := transactionsCommittedReadOnly + 1 ]
]

{ #category : #counting }
SoilMetrics >> transactionCreated: aSoilTransaction [ 
	transactionsCreated := transactionsCreated + 1
]

{ #category : #metrics }
SoilMetrics >> transactionsAborted [

	^ transactionsAborted
]

{ #category : #metrics }
SoilMetrics >> transactionsCommittedReadOnly [

	^ transactionsCommittedReadOnly
]

{ #category : #metrics }
SoilMetrics >> transactionsCommittedWrite [
	^ transactionsCommittedWrite
]

{ #category : #metrics }
SoilMetrics >> transactionsCreated [
	^ transactionsCreated
]
