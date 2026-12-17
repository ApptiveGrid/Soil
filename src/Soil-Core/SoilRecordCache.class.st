"
I am a store of object records with one byte budget, which any number of SoilRecordCacheAccess instances (one per segment) can share.

A record lives in a slot, an index into parallel arrays. The weight of a record is measured once when it is entered and kept at the slot, so a record that changes afterwards cannot unbalance the total. When the budget does not fit a new record, a hand runs over the slots (CLOCK): a slot with its reference bit set loses the bit, any other goes. A new entry starts without its reference bit: it earns its protection with its first hit, so a record that was read once goes first. A record heavier than #maximumEntryWeight is never taken in. A closed access gives up all its slots at once, so a closed segment holds no memory.

My lock guards every structure, the directories of the accesses included. It is held shortly and never over a read. The lock of an access is always taken before mine, never the other way round.

My lock is an owner slot, not a Mutex: a process takes it by storing itself into #lockOwner while that is nil, which no other process can interleave with (a process switch happens at a send or a backward jump only), and gives it back by storing nil. A hit takes and gives it back inline, without a block and without ensure:, which costs nothing per hit. Nothing is lost when a process is terminated inside, while it waits, or right after it took the lock: the owner is recorded by the process itself at the moment it takes the lock, there is no hand-over to a waiting process, and a waiter that finds a terminated owner takes the lock over. That is safe because a terminated owner can only come from a hit, where the only write is the reference bit, or from the gap in #critical: between taking the lock and entering the block, where nothing is written yet; a terminated #critical: gives the lock back in its unwind before the process counts as terminated. What a terminated #critical: left half done in the structures is not undone, as with a Mutex. The lock is not reentrant: a process that asks for it twice gets an error instead of a deadlock.
"
Class {
	#name : #SoilRecordCache,
	#superclass : #Object,
	#instVars : [
		'lockOwner',
		'maximumWeight',
		'maximumEntryWeight',
		'computeWeight',
		'totalWeight',
		'records',
		'owners',
		'keys',
		'weights',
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
	"answers the weight of a record in bytes, entered into the budget once"
	computeWeight := aBlockOrSymbol
]

{ #category : #locking }
SoilRecordCache >> critical: aBlock [
	"evaluate aBlock with my lock. The lock is taken before the unwind block is in place: a
	termination in between leaves a terminated owner, which the next waiter takes over"
	| me |
	me := Processor activeProcess.
	lockOwner ifNil: [ lockOwner := me ] ifNotNil: [ self waitForLock: me ].
	^ [ aBlock value ] ensure: [ lockOwner == me ifTrue: [ lockOwner := nil ] ]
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
	keys := keys , (Array new: size).
	weights := weights , (Array new: size).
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
	keys := Array new: records size.
	weights := Array new: records size.
	referenced := ByteArray new: records size
]

{ #category : #initialization }
SoilRecordCache >> initialize [
	super initialize.
	maximumWeight := 1000.
	computeWeight := [ :each | 1 ].
	totalWeight := 0.
	highWater := 0.
	hand := 0.
	freeSlots := OrderedCollection new.
	self initialCapacity: 64
]

{ #category : #accessing }
SoilRecordCache >> lockOwner [
	"the process that holds my lock, nil if it is free. Only to look at: a terminated owner is
	taken over by the next process that asks"
	^ lockOwner
]

{ #category : #accessing }
SoilRecordCache >> lookup: anIndex for: anAccess [
	"answer the record cached for anIndex or nil, and mark its slot as used. The lock is taken
	and given back inline, see the class comment: no block, no ensure:, nothing that can be
	lost. Keep it free of sends that wait, and do not add writes: a terminated owner is
	taken over on the premise that the only write in here is the reference bit"
	| me slot record |
	me := Processor activeProcess.
	lockOwner ifNil: [ lockOwner := me ] ifNotNil: [ self waitForLock: me ].
	slot := anAccess slotAt: anIndex.
	slot ifNotNil: [
		referenced at: slot put: 1.
		record := records at: slot ].
	lockOwner == me ifTrue: [ lockOwner := nil ].
	^ record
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
	(owners at: aSlot) forgetIndex: (keys at: aSlot).
	totalWeight := totalWeight - (weights at: aSlot).
	records at: aSlot put: nil.
	owners at: aSlot put: nil.
	keys at: aSlot put: nil.
	weights at: aSlot put: nil.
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

{ #category : #adding }
SoilRecordCache >> store: aRecord at: anIndex for: anAccess weight: aWeight [
	"enter aRecord for anAccess and answer whether it was taken in. The entry of the same
	index goes first, also when aRecord is refused for its weight"
	^ self critical: [ | slot |
		anAccess isClosed ifTrue: [ ^ false ].
		(anAccess slotAt: anIndex) ifNotNil: [ :old | self releaseSlot: old ].
		(self accepts: aWeight) ifFalse: [ ^ false ].
		self evictFor: aWeight.
		slot := self takeFreeSlot.
		records at: slot put: aRecord.
		owners at: slot put: anAccess.
		keys at: slot put: anIndex.
		weights at: slot put: aWeight.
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

{ #category : #locking }
SoilRecordCache >> waitForLock: me [
	"the lock is not free for me: wait until it is and take it, or take it over from an owner
	that is terminated. Polls, it does not queue: a waiter holds nothing a termination could
	lose. Yields to its own priority first, then sleeps so that a lower owner can run"
	| rounds holder |
	rounds := 0.
	[ lockOwner == me ifTrue: [ ^ self error: 'the record cache lock is not reentrant' ].
	lockOwner ifNil: [ lockOwner := me. ^ self ].
	holder := lockOwner.
	holder isTerminated ifTrue: [
		"compare and set: another waiter may have taken over while isTerminated ran"
		lockOwner == holder ifTrue: [ lockOwner := me. ^ self ] ].
	(rounds := rounds + 1) <= 3
		ifTrue: [ Processor yield ]
		ifFalse: [ (Delay forMilliseconds: 1) wait ] ] repeat
]

{ #category : #accessing }
SoilRecordCache >> weightOf: aRecord [
	^ computeWeight value: aRecord
]
