"
I am an object segment that caches the records it reads and writes. My cache is a SoilRecordCacheAccess, one for each of me, at a SoilRecordCache. By default the store behind it is my own (see #resetCache), so that a segment, the meta segment included, never shares its cache; #useCacheStore: puts me on another store, and nothing else in me depends on whose it is.

#at: and #at:putBytes: only know the access. Opening me gives me a new, empty access at the same store, closing me closes it, and a closed segment holds no cache memory.

#cache answers the access. It understands what an embedder sets up a segment with (#computeWeight:, #maximumWeight:, #maximumEntryWeight:), for a store that is mine alone.
"
Class {
	#name : #SoilCachedObjectSegment,
	#superclass : #SoilObjectSegment,
	#instVars : [
		'cache',
		'recordCache'
	],
	#category : #'Soil-Core-Model'
}

{ #category : #converting }
SoilCachedObjectSegment >> asCachedSegment [ 
	^ self
]

{ #category : #accessing }
SoilCachedObjectSegment >> at: anInteger [ 
	^ (cache 
		at: anInteger 
		ifAbsentPut: [ super at: anInteger ]) copy
]

{ #category : #accessing }
SoilCachedObjectSegment >> at: anInteger putBytes: bytes [ 
	| position |
	position := super at: anInteger putBytes: bytes.
	cache 
		at: anInteger 
		put: ((SoilPersistentClusterVersion readFrom: bytes readStream)
			objectId: (SoilObjectId segment: id index: anInteger);
			position: position;
			yourself).
	^ position
]

{ #category : #accessing }
SoilCachedObjectSegment >> cache [
	"my SoilRecordCacheAccess"
	^ cache
]

{ #category : #private }
SoilCachedObjectSegment >> cacheName [
	"what the access is called: the database and my id"
	| soil |
	soil := objectRepository ifNotNil: [ :repository | repository soil ].
	^ (soil ifNil: [ '' ] ifNotNil: [ :each | each name ]) , ' segment #' , id printString
]

{ #category : #'open/close' }
SoilCachedObjectSegment >> close [
	"the access goes first: it gives all its records back, also when the files do not close cleanly"
	cache close.
	super close
]

{ #category : #accessing }
SoilCachedObjectSegment >> flushCachedObjectRecords [
	cache removeAll
]

{ #category : #gc }
SoilCachedObjectSegment >> gcCloneClass [
	"the clone is only written and then swapped in, nobody reads it through a cache"
	^ SoilObjectSegment
]

{ #category : #initialization }
SoilCachedObjectSegment >> initialize [ 
	super initialize.
	self resetCache 
]

{ #category : #'open/close' }
SoilCachedObjectSegment >> open [
	super open.
	self openCacheAccess
]

{ #category : #private }
SoilCachedObjectSegment >> openCacheAccess [
	"a new, empty access at my store, the one I had is closed"
	cache ifNotNil: [ cache close ].
	cache := recordCache newAccessNamed: self cacheName
]

{ #category : #accessing }
SoilCachedObjectSegment >> putAll: aCollectionOfAssociations [
	| positions |
	positions := super putAll: aCollectionOfAssociations.
	aCollectionOfAssociations with: positions do: [ :each :position |
		cache 
			at: each key 
			put: ((SoilPersistentClusterVersion readFrom: each value readStream)
				objectId: (SoilObjectId segment: id index: each key);
				position: position;
				yourself) ].
	^ positions
]

{ #category : #accessing }
SoilCachedObjectSegment >> recordCache [
	"the SoilRecordCache behind my access"
	^ recordCache
]

{ #category : #gc }
SoilCachedObjectSegment >> replaceWith: aCloneSegment [
	"the cached records carry positions of the files that are replaced, drop them. Opening
	after the swap gives me an empty access already, this is for the one that stays. The
	new access goes on counting where the old one stopped: a garbage collection is no
	restart of the counters, they are only reset by a real close"
	| statistics |
	statistics := cache statistics.
	super replaceWith: aCloneSegment.
	cache statistics: statistics.
	self flushCachedObjectRecords
]

{ #category : #initialization }
SoilCachedObjectSegment >> resetCache [
	"a store of my own and an empty access at it"
	self useCacheStore: SoilRecordCache new
]

{ #category : #initialization }
SoilCachedObjectSegment >> useCacheStore: aSoilRecordCache [
	"take aSoilRecordCache as my store, with a new access. What I held at the old one is given back"
	recordCache := aSoilRecordCache.
	self openCacheAccess
]

{ #category : #accessing }
SoilCachedObjectSegment >> weight: anInteger [ 
	"as before the record cache: at most anInteger records, each one counting for one. The
	meta segment is set up this way too. The weight of a record in bytes is a #cache
	computeWeight: away"
	cache
		computeWeight: [ :each | 1 ];
		maximumWeight: anInteger
]
