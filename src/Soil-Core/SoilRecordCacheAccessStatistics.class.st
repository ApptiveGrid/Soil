"
I count what happens at one SoilRecordCacheAccess: hits, misses, evictions of its records, refusals of its records for their weight, write-throughs, and the time its miss loads took. The access holds me and nothing else of what it counts; weight and entries are not mine, they follow its directory.

Who writes what, and under which lock (the fields are different, so no two processes write the same one):
- #countHit, #countEviction and #countRejection are written under the lock of the SoilRecordCache, which is held at those places anyway. A hit therefore pays for no lock of its own, and no allocation.
- #countMiss, #countMissDuration: and #countWrite are written under the lock of the access.

A reader that wants numbers that belong together takes a #copy while it holds the lock of the cache (SoilRecordCache>>#critical:). To start from zero, put a new instance in my place. #+ adds two of me up, for an embedder that sums over the segments of a database.
"
Class {
	#name : #SoilRecordCacheAccessStatistics,
	#superclass : #Object,
	#instVars : [
		'hits',
		'misses',
		'evictions',
		'rejections',
		'writes',
		'missDurations',
		'missMicroseconds'
	],
	#category : #'Soil-Core-Cache'
}

{ #category : #arithmetic }
SoilRecordCacheAccessStatistics >> + aStatistics [
	"a new one with the counts of both added"
	^ self class new
		setHits: hits + aStatistics hits
		misses: misses + aStatistics misses
		evictions: evictions + aStatistics evictions
		rejections: rejections + aStatistics rejections
		writes: writes + aStatistics writes
		missDurations: missDurations + aStatistics missDurations
		missMicroseconds: missMicroseconds + aStatistics missMicroseconds
]

{ #category : #counting }
SoilRecordCacheAccessStatistics >> countEviction [
	"under the lock of the cache: the hand took a record of this access"
	evictions := evictions + 1
]

{ #category : #counting }
SoilRecordCacheAccessStatistics >> countHit [
	"under the lock of the cache"
	hits := hits + 1
]

{ #category : #counting }
SoilRecordCacheAccessStatistics >> countMiss [
	"under the lock of the access"
	misses := misses + 1
]

{ #category : #counting }
SoilRecordCacheAccessStatistics >> countMissDuration: aNumberOfMicroseconds [
	"under the lock of the access: a load block ran to its end and took this long"
	missDurations := missDurations + 1.
	missMicroseconds := missMicroseconds + aNumberOfMicroseconds
]

{ #category : #counting }
SoilRecordCacheAccessStatistics >> countRejection [
	"under the lock of the cache: a record was not taken in for its weight"
	rejections := rejections + 1
]

{ #category : #counting }
SoilRecordCacheAccessStatistics >> countWrite [
	"under the lock of the access: a write-through, taken in or not"
	writes := writes + 1
]

{ #category : #accessing }
SoilRecordCacheAccessStatistics >> evictions [
	"records that the hand took out, whoever it was entering for"
	^ evictions
]

{ #category : #accessing }
SoilRecordCacheAccessStatistics >> hitRatio [
	"hits per read that went through #at:ifAbsentPut:, 0 before the first one"
	| reads |
	reads := hits + misses.
	^ reads = 0
		ifTrue: [ 0 ]
		ifFalse: [ hits / reads asFloat ]
]

{ #category : #accessing }
SoilRecordCacheAccessStatistics >> hits [
	^ hits
]

{ #category : #initialization }
SoilRecordCacheAccessStatistics >> initialize [
	super initialize.
	self setHits: 0 misses: 0 evictions: 0 rejections: 0 writes: 0 missDurations: 0 missMicroseconds: 0
]

{ #category : #accessing }
SoilRecordCacheAccessStatistics >> missDurations [
	"the number of load blocks that ran to their end: the misses less those that raised"
	^ missDurations
]

{ #category : #accessing }
SoilRecordCacheAccessStatistics >> missMicroseconds [
	"the time all the load blocks took together, to be divided by #missDurations"
	^ missMicroseconds
]

{ #category : #accessing }
SoilRecordCacheAccessStatistics >> misses [
	"reads that had to be loaded"
	^ misses
]

{ #category : #accessing }
SoilRecordCacheAccessStatistics >> rejections [
	"records that were not taken in for their weight, once for each attempt"
	^ rejections
]

{ #category : #initialization }
SoilRecordCacheAccessStatistics >> setHits: aHits misses: aMisses evictions: anEvictions rejections: aRejections writes: aWrites missDurations: aDurations missMicroseconds: aMicroseconds [
	hits := aHits.
	misses := aMisses.
	evictions := anEvictions.
	rejections := aRejections.
	writes := aWrites.
	missDurations := aDurations.
	missMicroseconds := aMicroseconds
]

{ #category : #accessing }
SoilRecordCacheAccessStatistics >> writes [
	"write-throughs, taken in or not"
	^ writes
]
