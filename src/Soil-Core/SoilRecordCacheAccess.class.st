"
I am the cache of one segment: the way into a SoilRecordCache, which may be shared with other accesses. Together with an object index I stand for an object id; my directory maps the index to a slot of the cache.

I count for myself what the cache does with my records: hits, misses, evictions (records of mine that the hand took), refusals for their weight, write-throughs, the weight I hold, and the time my misses spent in their load block. The counters of a hit, an eviction and a refusal are written where the lock of the cache is held anyway, those of a miss and a write-through under my own lock, so none of them loses a count and a hit pays for nothing extra. The weight I hold is carried along when a record enters and leaves, never summed up. Next to it #storeWeight answers the weight of the whole store, which is mine only as long as the store is not shared.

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
		'hits',
		'misses',
		'evictions',
		'rejections',
		'writes',
		'weight',
		'missDurations',
		'missMicroseconds'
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
		writes := writes + 1.
		cache store: aRecord at: anIndex for: self weight: (cache weightOf: aRecord) ].
	^ aRecord
]

{ #category : #accessing }
SoilRecordCacheAccess >> cache [
	^ cache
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
	mutex critical: [
		cache computeWeight = aBlockOrSymbol ifFalse: [
			cache removeAllOf: self.
			cache computeWeight: aBlockOrSymbol ] ]
]

{ #category : #private }
SoilRecordCacheAccess >> countEviction [
	"only with the lock of the cache: the hand took a record of mine"
	evictions := evictions + 1
]

{ #category : #private }
SoilRecordCacheAccess >> countHit [
	"only with the lock of the cache"
	hits := hits + 1
]

{ #category : #private }
SoilRecordCacheAccess >> countRejection [
	"only with the lock of the cache: a record of mine was too heavy to be taken in"
	rejections := rejections + 1
]

{ #category : #'accessing - counters' }
SoilRecordCacheAccess >> evictions [
	"records of mine that the hand of the cache took out, whoever it was entering for"
	^ evictions
]

{ #category : #private }
SoilRecordCacheAccess >> forgetIndex: anIndex weight: aWeight [
	"only with the lock of the cache"
	directory removeKey: anIndex ifAbsent: [ ^ self ].
	weight := weight - aWeight
]

{ #category : #'accessing - counters' }
SoilRecordCacheAccess >> hitRatio [
	"hits per read that went through #at:ifAbsentPut:, 0 before the first one"
	| reads |
	reads := hits + misses.
	^ reads = 0
		ifTrue: [ 0 ]
		ifFalse: [ hits / reads asFloat ]
]

{ #category : #'accessing - counters' }
SoilRecordCacheAccess >> hits [
	"reads answered from the cache, counted under the lock of the cache"
	^ hits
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
	misses := misses + 1.
	start := Time microsecondClockValue.
	record := aBlock cull: anIndex.
	missMicroseconds := missMicroseconds + (Time microsecondClockValue - start).
	missDurations := missDurations + 1.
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
	cache maximumEntryWeight: anInteger
]

{ #category : #'accessing - store' }
SoilRecordCacheAccess >> maximumWeight [
	^ cache maximumWeight
]

{ #category : #'accessing - store' }
SoilRecordCacheAccess >> maximumWeight: anInteger [
	"the budget, in the unit of #computeWeight:. Takes effect with the next record entered"
	cache maximumWeight: anInteger
]

{ #category : #'accessing - counters' }
SoilRecordCacheAccess >> missDurations [
	"the number of load blocks that ran to their end, which is the number of misses less those
	that raised"
	^ missDurations
]

{ #category : #'accessing - counters' }
SoilRecordCacheAccess >> missMicroseconds [
	"the time all the load blocks took together, in microseconds (their sum, to be divided by
	#missDurations)"
	^ missMicroseconds
]

{ #category : #'accessing - counters' }
SoilRecordCacheAccess >> misses [
	"reads that had to be loaded, counted under my lock"
	^ misses
]

{ #category : #accessing }
SoilRecordCacheAccess >> name [
	^ name
]

{ #category : #'accessing - counters' }
SoilRecordCacheAccess >> rejections [
	"records of mine that were not taken in for their weight, counted once for each attempt"
	^ rejections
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
	hits := 0.
	misses := 0.
	evictions := 0.
	rejections := 0.
	writes := 0.
	weight := 0.
	missDurations := 0.
	missMicroseconds := 0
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
SoilRecordCacheAccess >> snapshot [
	"my numbers as of one hold of the lock of the cache, by name"
	^ cache critical: [
		Dictionary new
			at: #name put: name;
			at: #hits put: hits;
			at: #misses put: misses;
			at: #evictions put: evictions;
			at: #rejections put: rejections;
			at: #writes put: writes;
			at: #entries put: directory size;
			at: #weight put: weight;
			at: #missDurations put: missDurations;
			at: #missMicroseconds put: missMicroseconds;
			yourself ]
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

{ #category : #'accessing - counters' }
SoilRecordCacheAccess >> writes [
	"write-throughs, taken in or not"
	^ writes
]
