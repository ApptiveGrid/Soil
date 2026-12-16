"
Tracks objects encountered during serialization, assigning each a unique integer index based on insertion order. 
Used to detect and handle object sharing: if an object is added a second time, its existing index is returned rather than a new one being allocated. Lookup is by identity, not equality.

It is an open-addressing hash table of its own rather than an IdentityDictionary: the serializer looks up and adds every object it writes, and two plain arrays need no Association per object and find a slot with one probe sequence, about twice as fast. A free slot in keys holds the table itself, so that nil can be a key like any other. Capacities come from HashTableSizes, which are primes: identityHash is shifted left by 8 bits, and any power of two as capacity would put every object in the same slot.

API:

add: anObject
	registers the object and returns its index. If already present, returns the existing index.

addNew: anObject
	registers an object known not to be present yet, and returns its index.

identityIndexOf: anObject
	 returns the index of the object, or 0 if not present. The zero return can therefore be used as a membership test.
"
Class {
	#name : #SoilObjectTable,
	#superclass : #Object,
	#instVars : [
		'keys',
		'indexes',
		'tally'
	],
	#category : #'Soil-Serializer-Base'
}

{ #category : #api }
SoilObjectTable >> add: anObject [
	| slot |
	slot := self slotOf: anObject.
	(keys at: slot) == self ifFalse: [ ^ indexes at: slot ].
	^ self add: anObject at: slot
]

{ #category : #private }
SoilObjectTable >> add: anObject at: slot [
	tally := tally + 1.
	keys at: slot put: anObject.
	indexes at: slot put: tally.
	"grow at three quarters full, as HashedCollection does"
	tally * 4 > (keys size * 3) ifTrue: [ self grow ].
	^ tally
]

{ #category : #api }
SoilObjectTable >> addNew: anObject [
	"register anObject, which must not be in the table yet, and return its index.
	For a caller that has just asked #identityIndexOf:, this saves the check #add: makes
	to find out whether anObject is there already"

	^ self add: anObject at: (self slotOf: anObject)
]

{ #category : #private }
SoilObjectTable >> grow [
	| oldKeys oldIndexes |
	oldKeys := keys.
	oldIndexes := indexes.
	self newCapacity: (HashTableSizes atLeast: oldKeys size * 2).
	1 to: oldKeys size do: [ :oldSlot |
		| key slot |
		key := oldKeys at: oldSlot.
		key == self ifFalse: [
			slot := self slotOf: key.
			keys at: slot put: key.
			indexes at: slot put: (oldIndexes at: oldSlot) ] ]
]

{ #category : #api }
SoilObjectTable >> identityIndexOf: anObject [
	| slot |
	slot := self slotOf: anObject.
	^ (keys at: slot) == self
		ifTrue: [ 0 ]
		ifFalse: [ indexes at: slot ]
]

{ #category : #initialization }
SoilObjectTable >> initialize [
	tally := 0.
	self newCapacity: (HashTableSizes atLeast: 7)
]

{ #category : #testing }
SoilObjectTable >> isEmpty [
	^ tally = 0
]

{ #category : #private }
SoilObjectTable >> newCapacity: anInteger [
	"a free slot holds the table itself, so that nil can be a key"
	keys := Array new: anInteger withAll: self.
	indexes := Array new: anInteger
]

{ #category : #accessing }
SoilObjectTable >> size [
	^ tally
]

{ #category : #private }
SoilObjectTable >> slotOf: anObject [
	"answer the slot that holds anObject or, if it is not in the table, the free slot
	where it goes. The table is never full, so the search ends"
	| capacity slot key |
	capacity := keys size.
	slot := anObject identityHash \\ capacity + 1.
	[ (key := keys at: slot) == anObject or: [ key == self ] ]
		whileFalse: [ slot := slot \\ capacity + 1 ].
	^ slot
]
