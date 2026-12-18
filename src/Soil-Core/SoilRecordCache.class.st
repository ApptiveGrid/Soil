"
I am a store of object records with one byte budget, which any number of SoilRecordCacheAccess instances (one per segment) can share.

A record lives in a slot, an index into parallel arrays. A slot holds the record and its access only: the index of a record is its own #objectId index, its weight is asked of #computeWeight: (by default the record's #cacheWeight) when it is entered and again when it leaves. Both have to be the same, which holds because a cached record is replaced, never changed, and because the weight can only be set while the cache is empty. When the budget does not fit a new record, a hand runs over the slots (CLOCK): a slot with its reference bit set loses the bit, any other goes. A new entry starts without its reference bit: it earns its protection with its first hit, so a record that was read once goes first. A record heavier than #maximumEntryWeight is never taken in. A closed access gives up all its slots at once, so a closed segment holds no memory.

My lock guards every structure, the directories of the accesses included. It is held shortly and never over a read. The lock of an access is always taken before mine, never the other way round.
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
		'highWater',
		'freeSlots',
		'hand'
	],
	#category : #'Soil-Core-Cache'
}

{ #category : #testing }
SoilRecordCache >> accepts: aWeight [
	^ aWeight <= maximumWeight and: [ aWeight <= self maximumEntryWeight ]
]

{ #category : #private }
SoilRecordCache >> advanceHand [
	hand := hand \\ highWater + 1.
	(records at: hand) ifNil: [ ^ self ].
	(referenced at: hand) = 0 ifTrue: [ ^ self releaseSlot: hand ].
	referenced at: hand put: 0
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
	mutex critical: [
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
	^ mutex critical: aBlock
]

{ #category : #private }
SoilRecordCache >> evictFor: aWeight [
	[ totalWeight + aWeight > maximumWeight ] whileTrue: [ self advanceHand ]
]

{ #category : #private }
SoilRecordCache >> grow [
	| size |
	size := records size.
	records := records , (Array new: size).
	owners := owners , (Array new: size).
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
	referenced := ByteArray new: records size
]

{ #category : #initialization }
SoilRecordCache >> initialize [
	super initialize.
	mutex := Mutex new.
	maximumWeight := 1000.
	computeWeight := #cacheWeight.
	totalWeight := 0.
	highWater := 0.
	hand := 0.
	freeSlots := OrderedCollection new.
	self initialCapacity: 64
]

{ #category : #testing }
SoilRecordCache >> isEmpty [
	^ self size = 0
]

{ #category : #accessing }
SoilRecordCache >> lookup: anIndex for: anAccess [
	"answer the record cached for anIndex or nil, and mark its slot as used"
	^ mutex critical: [ | slot |
		slot := anAccess slotAt: anIndex.
		slot ifNotNil: [
			referenced at: slot put: 1.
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

{ #category : #private }
SoilRecordCache >> releaseSlot: aSlot [
	| record |
	record := records at: aSlot.
	(owners at: aSlot) forgetIndex: record objectId index.
	totalWeight := totalWeight - (self weightOf: record).
	records at: aSlot put: nil.
	owners at: aSlot put: nil.
	freeSlots add: aSlot
]

{ #category : #removing }
SoilRecordCache >> removeAllOf: anAccess [
	mutex critical: [ anAccess slots do: [ :each | self releaseSlot: each ] ]
]

{ #category : #accessing }
SoilRecordCache >> size [
	"the number of slots in use"
	^ mutex critical: [ highWater - freeSlots size ]
]

{ #category : #adding }
SoilRecordCache >> store: aRecord at: anIndex for: anAccess weight: aWeight [
	"enter aRecord for anAccess and answer whether it was taken in. The entry of the same
	index goes first, also when aRecord is refused for its weight"
	self checkIndex: anIndex of: aRecord.
	^ mutex critical: [ | slot |
		anAccess isClosed ifTrue: [ ^ false ].
		(anAccess slotAt: anIndex) ifNotNil: [ :old | self releaseSlot: old ].
		(self accepts: aWeight) ifFalse: [ ^ false ].
		self evictFor: aWeight.
		slot := self takeFreeSlot.
		records at: slot put: aRecord.
		owners at: slot put: anAccess.
		referenced at: slot put: 0.
		anAccess slotAt: anIndex put: slot.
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
