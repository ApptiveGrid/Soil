"
I am the cache of one segment: the way into a SoilRecordCache, which may be shared with other accesses. Together with an object index I stand for an object id; my directory maps the index to a slot of the cache.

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
		'closed'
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
			(cache lookup: anIndex for: self) ifNil: [ | record |
				record := aBlock cull: anIndex.
				record ifNotNil: [
					cache store: record at: anIndex for: self weight: (cache weightOf: record) ].
				record ] ] ]
]

{ #category : #accessing }
SoilRecordCacheAccess >> at: anIndex put: aRecord [
	"write through. aRecord replaces the entry of anIndex, and is not kept if it is too heavy"
	mutex critical: [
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

{ #category : #private }
SoilRecordCacheAccess >> forgetIndex: anIndex [
	"only with the lock of the cache"
	directory removeKey: anIndex ifAbsent: [ nil ]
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
SoilRecordCacheAccess >> markClosed [
	"only with the lock of the cache, after the slots are released"
	closed := true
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
	closed := false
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
SoilRecordCacheAccess >> slotAt: anIndex put: aSlot [
	"only with the lock of the cache"
	directory at: anIndex put: aSlot
]

{ #category : #private }
SoilRecordCacheAccess >> slots [
	"only with the lock of the cache"
	^ directory values
]
