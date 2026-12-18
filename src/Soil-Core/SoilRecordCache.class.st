"
I am a store of object records with one byte budget, which any number of SoilRecordCacheAccess instances (one per segment) can share.

A record lives in a slot, an index into parallel arrays. A slot holds the record and its access only: the index of a record is its own #objectId index, its weight is asked of #computeWeight: (by default the record's #cacheWeight) when it is entered and again when it leaves. Both have to be the same, which holds because a cached record is replaced, never changed, and because the weight can only be set while the cache is empty. When the budget does not fit a new record, a hand runs over the slots (CLOCK): a slot with its reference bit set loses the bit, any other goes. A new entry starts without its reference bit: it earns its protection with its first hit, so a record that was read once goes first. A record heavier than #maximumEntryWeight is never taken in. A closed access gives up all its slots at once, so a closed segment holds no memory.

My lock guards every structure, the directories of the accesses included. It is held shortly and never over a read. The lock of an access is always taken before mine, never the other way round.

I count what I do in a SoilRecordCacheStatistics, and each access counts what concerns it in a SoilRecordCacheAccessStatistics. Everything is counted where my lock is held anyway, so a hit pays for no extra lock and no allocation. I also keep an epoch, which the embedder advances from outside (#advanceEpoch, about once a minute; I start no process), and each slot remembers the epoch of its last use. #ageHistogram reads that: it answers, for each access and each age class, how many records and how much weight have not been used for that long.

Entries into my lock that find it taken are counted (SoilRecordCacheStatistics>>#contendedEntries). A Mutex has no hook for that, so an entry asks #soilIsOwned first, a method that Soil adds to Mutex. That costs one send and nothing else, and it is exact for what matters: a process that finds the lock owned either waits, or the owner was preempted by a process of higher priority, which is the one case where the lock is held across a switch.
"
Class {
	#name : #SoilRecordCache,
	#superclass : #Object,
	#instVars : [
		'mutex',
		'maximumWeight',
		'maximumEntryWeight',
		'computeWeight',
		'totalWeight',
		'records',
		'owners',
		'referenced',
		'epochs',
		'epoch',
		'highWater',
		'freeSlots',
		'hand',
		'statistics',
		'shared'
	],
	#classInstVars : [
		'shared',
		'sharedLock'
	],
	#category : #'Soil-Core-Cache'
}

{ #category : #accessing }
SoilRecordCache class >> defaultChunkSize [
	"slots that an age histogram reads under one hold of the lock"
	^ 4096
]

{ #category : #'class initialization' }
SoilRecordCache class >> initialize [
	sharedLock := Semaphore forMutualExclusion
]

{ #category : #'shared store' }
SoilRecordCache class >> resetShared [
	"forget the shared store, #shared answers a new one from now on. The accesses that are
	still at the old one stay there: they keep working and counting against it, nothing
	closes them, and it is collected when the last of them is gone. For tests, and for an
	embedder that wants a new budget at a time when no database is open"
	sharedLock critical: [ shared := nil ]
]

{ #category : #'shared store' }
SoilRecordCache class >> shared [
	"the one store of the image, taken in by every segment that is set up to use it (see
	SoilSetup>>#cacheObjectRecordsIn:), made when first asked for. It weighs in bytes
	(#cacheWeight) and starts with a budget of 512 MiB and at most 64 MiB for one record; the
	embedder sets both on it, a database that is attached to it cannot"
	^ sharedLock critical: [
		shared ifNil: [
			shared := self new
				beShared;
				maximumWeight: 512 * 1024 * 1024;
				maximumEntryWeight: 64 * 1024 * 1024;
				yourself ] ]
]

{ #category : #testing }
SoilRecordCache >> accepts: aWeight [
	^ aWeight <= maximumWeight and: [ aWeight <= self maximumEntryWeight ]
]

{ #category : #accessing }
SoilRecordCache >> advanceEpoch [
	"count the epoch on, the embedder calls this from outside, about once a minute. Needs no
	lock: only the embedder writes it, and a hit that reads it a moment late uses the old epoch"
	^ epoch := epoch + 1
]

{ #category : #private }
SoilRecordCache >> advanceHand [
	statistics countHandStep.
	hand := hand \\ highWater + 1.
	(records at: hand) ifNil: [ ^ self ].
	(referenced at: hand) = 0 ifTrue: [
		(owners at: hand) statistics countEviction.
		^ self releaseSlot: hand ].
	referenced at: hand put: 0
]

{ #category : #observing }
SoilRecordCache >> ageHistogram [
	"count and weight of the records by the time since their last use, for each access and
	each age class, with the boundaries and the chunks of the defaults"
	^ self
		ageHistogramBoundaries: SoilRecordCacheAgeHistogram defaultBoundaries
		chunkSize: self class defaultChunkSize
]

{ #category : #observing }
SoilRecordCache >> ageHistogramBoundaries: anArray chunkSize: anInteger [
	"Run over the slots outside of the way in, anInteger slots under one hold of my lock, and
	give the lock back between two chunks, so that the accesses of the others wait for a chunk
	only. A slot that is released or entered between two chunks is seen or missed; the
	histogram is a picture of a moving store and not a cut through it. The age of a slot is
	the epoch now less the epoch of its last use, in epochs (see #advanceEpoch)"
	| histogram from |
	histogram := SoilRecordCacheAgeHistogram boundaries: anArray.
	from := 1.
	[ self critical: [ | last |
		last := (from + anInteger - 1) min: highWater.
		histogram epoch: epoch.
		from to: last do: [ :slot |
			(records at: slot) ifNotNil: [ :record |
				histogram
					addAccess: (owners at: slot)
					age: epoch - (epochs at: slot)
					weight: (self weightOf: record) ] ].
		from := last + 1 ].
	from <= highWater ] whileTrue.
	^ histogram
]

{ #category : #initialization }
SoilRecordCache >> beShared [
	"I am not the store of one segment: whoever got me from outside (#useCacheStore:) cannot
	change my weight or my budget through its access, see SoilRecordCacheAccess>>#maximumWeight:"
	shared := true
]

{ #category : #accessing }
SoilRecordCache >> capacity [
	^ records size
]

{ #category : #private }
SoilRecordCache >> checkIndex: anIndex of: aRecord [
	"the directory of an access is keyed by anIndex, and a slot is found again from the object
	id of its record when it is released: the two must be the same"
	aRecord objectId ifNil: [ ^ self error: 'a record without an object id cannot be cached' ].
	aRecord objectId index = anIndex
		ifFalse: [ ^ self error: 'the object id of the record does not match index ' , anIndex printString ]
]

{ #category : #closing }
SoilRecordCache >> closeAccess: anAccess [
	"release all slots of anAccess at once and mark it closed"
	self critical: [
		anAccess slots do: [ :each | self releaseSlot: each ].
		anAccess markClosed ]
]

{ #category : #accessing }
SoilRecordCache >> computeWeight [
	^ computeWeight
]

{ #category : #accessing }
SoilRecordCache >> computeWeight: aBlockOrSymbol [
	"answers the weight of a record, in the unit of #maximumWeight:. A record is weighed when
	it is entered and again when it leaves, no weight is kept at the slot, so the two must
	give the same: it can only be set while I hold nothing, and it must depend on nothing
	that changes while a record is cached"
	self assert: self isEmpty description: 'the weight can only be changed while the cache is empty'.
	computeWeight := aBlockOrSymbol
]

{ #category : #locking }
SoilRecordCache >> critical: aBlock [
	mutex soilIsOwned ifTrue: [ statistics countContendedEntry ].
	^ mutex critical: aBlock
]

{ #category : #accessing }
SoilRecordCache >> epoch [
	^ epoch
]

{ #category : #accessing }
SoilRecordCache >> epoch: anInteger [
	"set the epoch, for an embedder that starts from a stored one, and for tests"
	epoch := anInteger
]

{ #category : #private }
SoilRecordCache >> evictFor: aWeight [
	totalWeight + aWeight > maximumWeight ifFalse: [ ^ self ].
	statistics countHandRun.
	[ totalWeight + aWeight > maximumWeight ] whileTrue: [ self advanceHand ]
]

{ #category : #observing }
SoilRecordCache >> freeSlotCount [
	"slots without a record, those below the high water mark that are free again and
	those that were never used"
	^ self critical: [ records size - (highWater - freeSlots size) ]
]

{ #category : #private }
SoilRecordCache >> grow [
	| size |
	size := records size.
	records := records , (Array new: size).
	owners := owners , (Array new: size).
	epochs := epochs , (Array new: size).
	referenced := referenced , (ByteArray new: size)
]

{ #category : #accessing }
SoilRecordCache >> hand [
	^ hand
]

{ #category : #initialization }
SoilRecordCache >> initialCapacity: anInteger [
	"the number of slots to start with, they double when they run out. Only while empty"
	self assert: highWater = 0.
	records := Array new: (anInteger max: 1).
	owners := Array new: records size.
	epochs := Array new: records size.
	referenced := ByteArray new: records size
]

{ #category : #initialization }
SoilRecordCache >> initialize [
	super initialize.
	mutex := Mutex new.
	maximumWeight := 1000.
	computeWeight := #cacheWeight.
	shared := false.
	totalWeight := 0.
	epoch := 0.
	highWater := 0.
	hand := 0.
	statistics := SoilRecordCacheStatistics new.
	freeSlots := OrderedCollection new.
	self initialCapacity: 64
]

{ #category : #testing }
SoilRecordCache >> isEmpty [
	^ self size = 0
]

{ #category : #testing }
SoilRecordCache >> isShared [
	^ shared
]

{ #category : #accessing }
SoilRecordCache >> lookup: anIndex for: anAccess [
	"answer the record cached for anIndex or nil, and mark its slot as used"
	mutex soilIsOwned ifTrue: [ statistics countContendedEntry ].
	^ mutex critical: [ | slot |
		slot := anAccess slotAt: anIndex.
		slot ifNotNil: [
			referenced at: slot put: 1.
			epochs at: slot put: epoch.
			anAccess statistics countHit.
			records at: slot ] ]
]

{ #category : #accessing }
SoilRecordCache >> maximumEntryWeight [
	"the heaviest record taken in, the budget unless set"
	^ maximumEntryWeight ifNil: [ maximumWeight ]
]

{ #category : #accessing }
SoilRecordCache >> maximumEntryWeight: anInteger [
	maximumEntryWeight := anInteger
]

{ #category : #accessing }
SoilRecordCache >> maximumWeight [
	^ maximumWeight
]

{ #category : #accessing }
SoilRecordCache >> maximumWeight: anInteger [
	"the budget in the unit of #computeWeight:"
	maximumWeight := anInteger
]

{ #category : #'instance creation' }
SoilRecordCache >> newAccessNamed: aString [
	^ SoilRecordCacheAccess cache: self name: aString
]

{ #category : #observing }
SoilRecordCache >> occupiedSlots [
	^ self size
]

{ #category : #private }
SoilRecordCache >> releaseSlot: aSlot [
	| record weight |
	record := records at: aSlot.
	weight := self weightOf: record.
	(owners at: aSlot) forgetIndex: record objectId index weight: weight.
	totalWeight := totalWeight - weight.
	records at: aSlot put: nil.
	owners at: aSlot put: nil.
	freeSlots add: aSlot
]

{ #category : #removing }
SoilRecordCache >> removeAllOf: anAccess [
	self critical: [ anAccess slots do: [ :each | self releaseSlot: each ] ]
]

{ #category : #accessing }
SoilRecordCache >> size [
	"the number of slots in use"
	^ self critical: [ highWater - freeSlots size ]
]

{ #category : #observing }
SoilRecordCache >> statistics [
	"what the hand and the lock did, live: copy it for numbers that belong together"
	^ statistics
]

{ #category : #adding }
SoilRecordCache >> store: aRecord at: anIndex for: anAccess weight: aWeight [
	"enter aRecord for anAccess and answer whether it was taken in. The entry of the same
	index goes first, also when aRecord is refused for its weight"
	self checkIndex: anIndex of: aRecord.
	^ self critical: [ | slot |
		anAccess isClosed ifTrue: [ ^ false ].
		(anAccess slotAt: anIndex) ifNotNil: [ :old | self releaseSlot: old ].
		(self accepts: aWeight) ifFalse: [
			anAccess statistics countRejection.
			^ false ].
		self evictFor: aWeight.
		slot := self takeFreeSlot.
		records at: slot put: aRecord.
		owners at: slot put: anAccess.
		referenced at: slot put: 0.
		epochs at: slot put: epoch.
		anAccess slotAt: anIndex put: slot weight: aWeight.
		totalWeight := totalWeight + aWeight.
		true ]
]

{ #category : #private }
SoilRecordCache >> takeFreeSlot [
	freeSlots ifNotEmpty: [ ^ freeSlots removeLast ].
	highWater = records size ifTrue: [ self grow ].
	^ highWater := highWater + 1
]

{ #category : #accessing }
SoilRecordCache >> totalWeight [
	^ totalWeight
]

{ #category : #accessing }
SoilRecordCache >> weightOf: aRecord [
	^ computeWeight value: aRecord
]
