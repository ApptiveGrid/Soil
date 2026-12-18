"
I am the cache of one segment: the way into a SoilRecordCache, which may be shared with other accesses. Together with an object index I stand for an object id; my directory maps the index to a slot of the cache.

What the cache does with my records is counted in my SoilRecordCacheAccessStatistics (#statistics); I hold nothing else of it. The weight I hold is carried along when a record enters and leaves, never summed up. Next to it #storeWeight answers the weight of the whole store, which is mine only as long as the store is not shared.

A hit takes the lock of the cache only. A miss, a write-through, #removeAll and #close take my own lock first, and the lock of the cache inside it, never the other way round. #close gives all my slots back at once; a closed access caches nothing and passes misses and writes through. My lock is held over the read of a miss, so a write-through of the same index waits for it and enters its record after the reader's.
"
Class {
	#name : #SoilRecordCacheAccess,
	#superclass : #Object,
	#instVars : [
		'cache',
		'name',
		'mutex',
		'directory',
		'closed',
		'statistics',
		'weight'
	],
	#category : #'Soil-Core-Cache'
}

{ #category : #'instance creation' }
SoilRecordCacheAccess class >> cache: aSoilRecordCache name: aString [
	^ self new
		setCache: aSoilRecordCache name: aString;
		yourself
]

{ #category : #accessing }
SoilRecordCacheAccess >> at: anIndex ifAbsentPut: aBlock [
	"A hit answers the cached record. A miss evaluates aBlock with anIndex, under my lock and
	after a second look, and enters its answer (nil is not entered)"
	^ (cache lookup: anIndex for: self) ifNil: [
		mutex critical: [
			(cache lookup: anIndex for: self) ifNil: [ self load: anIndex with: aBlock ] ] ]
]

{ #category : #accessing }
SoilRecordCacheAccess >> at: anIndex put: aRecord [
	"write through. aRecord replaces the entry of anIndex, and is not kept if it is too heavy"
	mutex critical: [
		statistics countWrite.
		cache store: aRecord at: anIndex for: self weight: (cache weightOf: aRecord) ].
	^ aRecord
]

{ #category : #accessing }
SoilRecordCacheAccess >> cache [
	^ cache
]

{ #category : #private }
SoilRecordCacheAccess >> checkStoreIsMine [
	"a store that is marked shared (#beShared) belongs to the embedder: its weight and budget
	are set on the store itself, and the access of one database refuses to change them for all.
	Any other store is set through its access as before"
	cache isShared ifTrue: [
		^ self error: 'the weight and the budget belong to the shared store, set them there' ]
]

{ #category : #closing }
SoilRecordCacheAccess >> close [
	"give all my slots back at once. Waits for a read in progress; closing twice is harmless"
	mutex critical: [ cache closeAccess: self ]
]

{ #category : #'accessing - store' }
SoilRecordCacheAccess >> computeWeight [
	^ cache computeWeight
]

{ #category : #'accessing - store' }
SoilRecordCacheAccess >> computeWeight: aBlockOrSymbol [
	"set how a record is weighed, for an embedder that sets up the cache of a segment. The
	store takes a new weight only while it is empty, so what I hold goes first. A weight that
	is the one in use changes nothing and keeps the records. A store that other accesses
	share cannot be emptied from here and refuses, as it does itself"
	self checkStoreIsMine.
	mutex critical: [
		cache computeWeight = aBlockOrSymbol ifFalse: [
			cache removeAllOf: self.
			cache computeWeight: aBlockOrSymbol ] ]
]

{ #category : #private }
SoilRecordCacheAccess >> forgetIndex: anIndex weight: aWeight [
	"only with the lock of the cache"
	directory removeKey: anIndex ifAbsent: [ ^ self ].
	weight := weight - aWeight
]

{ #category : #'accessing - counters' }
SoilRecordCacheAccess >> hitRatio [
	^ statistics hitRatio
]

{ #category : #'accessing - counters' }
SoilRecordCacheAccess >> hits [
	^ statistics hits
]

{ #category : #testing }
SoilRecordCacheAccess >> includesKey: anIndex [
	^ (cache critical: [ self slotAt: anIndex ]) notNil
]

{ #category : #testing }
SoilRecordCacheAccess >> isClosed [
	^ closed
]

{ #category : #private }
SoilRecordCacheAccess >> load: anIndex with: aBlock [
	"only with my lock: evaluate the block, count the miss and the time it took, enter the record"
	| start record |
	statistics countMiss.
	start := Time microsecondClockValue.
	record := aBlock cull: anIndex.
	statistics countMissDuration: Time microsecondClockValue - start.
	record ifNotNil: [
		cache store: record at: anIndex for: self weight: (cache weightOf: record) ].
	^ record
]

{ #category : #private }
SoilRecordCacheAccess >> markClosed [
	"only with the lock of the cache, after the slots are released"
	closed := true
]

{ #category : #'accessing - store' }
SoilRecordCacheAccess >> maximumEntryWeight [
	^ cache maximumEntryWeight
]

{ #category : #'accessing - store' }
SoilRecordCacheAccess >> maximumEntryWeight: anInteger [
	"the heaviest record taken in, see SoilRecordCache>>#maximumEntryWeight:"
	self checkStoreIsMine.
	cache maximumEntryWeight: anInteger
]

{ #category : #'accessing - store' }
SoilRecordCacheAccess >> maximumWeight [
	^ cache maximumWeight
]

{ #category : #'accessing - store' }
SoilRecordCacheAccess >> maximumWeight: anInteger [
	"the budget, in the unit of #computeWeight:. Takes effect with the next record entered"
	self checkStoreIsMine.
	cache maximumWeight: anInteger
]

{ #category : #'accessing - counters' }
SoilRecordCacheAccess >> misses [
	^ statistics misses
]

{ #category : #accessing }
SoilRecordCacheAccess >> name [
	^ name
]

{ #category : #removing }
SoilRecordCacheAccess >> removeAll [
	mutex critical: [ cache removeAllOf: self ]
]

{ #category : #initialization }
SoilRecordCacheAccess >> setCache: aSoilRecordCache name: aString [
	cache := aSoilRecordCache.
	name := aString.
	mutex := Mutex new.
	directory := Dictionary new.
	closed := false.
	statistics := SoilRecordCacheAccessStatistics new.
	weight := 0
]

{ #category : #accessing }
SoilRecordCacheAccess >> size [
	"the number of records held for me"
	^ cache critical: [ directory size ]
]

{ #category : #private }
SoilRecordCacheAccess >> slotAt: anIndex [
	"only with the lock of the cache"
	^ directory at: anIndex ifAbsent: [ nil ]
]

{ #category : #private }
SoilRecordCacheAccess >> slotAt: anIndex put: aSlot weight: aWeight [
	"only with the lock of the cache"
	directory at: anIndex put: aSlot.
	weight := weight + aWeight
]

{ #category : #private }
SoilRecordCacheAccess >> slots [
	"only with the lock of the cache"
	^ directory values
]

{ #category : #'accessing - counters' }
SoilRecordCacheAccess >> statistics [
	"what the cache counted for me, live: copy it for numbers that belong together"
	^ statistics
]

{ #category : #'accessing - store' }
SoilRecordCacheAccess >> storeWeight [
	"the weight held by the whole store: mine and that of every other access at it"
	^ cache totalWeight
]

{ #category : #'accessing - store' }
SoilRecordCacheAccess >> weight [
	"the weight of my records, carried along as they enter and leave"
	^ weight
]
