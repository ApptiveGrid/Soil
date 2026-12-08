"
PROBE (Weg d). A SoilLateKey is a key of an index that is not complete yet: some of its parts are the object id of an object
that is new in the transaction. Such an id has no index until the transaction commits, so there are no bytes to make a number of.
The key stands for itself until then, and is the number of its bytes once the ids are set: #asIndexKeyOfSize: answers one or the
other, which is all the index asks of a key, and #value does the same for the journal entries, which ask their key for its value
when they are written.

The copy of an index that a transaction reads its own writes from holds such a key as it is. There it is larger than every number,
so it stands behind the real keys on the last page, and the page compares through #- and the relational operators, which a number
hands to #adaptToInteger:andSend: when its argument is not a number. Late keys are ordered among themselves by the rank of the new
objects they hold, and then by the rest of their bytes, so the keys of one new object stand together and the order does not change
when the ids are set: a key stays where it was put. The rank of an object id is given when the first key of it is made and kept
as long as the id lives, see #rankOf:.

Two late keys are equal when they hold the same new objects, as SoilObjectId compares them, and the same bytes. The hash is made
when the key is made and does not change when the ids are set, so a late key can be kept in a hashed collection.
"
Class {
	#name : #SoilLateKey,
	#superclass : #Object,
	#instVars : [
		'parts',
		'width',
		'ranks',
		'rest',
		'hashValue'
	],
	#classVars : [
		'NextRank',
		'Ranks',
		'RanksMutex'
	],
	#category : #'Soil-Core-Index-Common'
}

{ #category : #'class initialization' }
SoilLateKey class >> initialize [
	NextRank := 0.
	Ranks := WeakIdentityKeyDictionary new.
	RanksMutex := Mutex new
]

{ #category : #'instance creation' }
SoilLateKey class >> parts: aCollection width: anInteger [
	"aCollection holds object ids and byte arrays, anInteger is the width of the key in bytes"
	^ self new
		setParts: aCollection width: anInteger;
		yourself
]

{ #category : #accessing }
SoilLateKey class >> rankOf: anObjectId [
	"the rank of an object id that has no index yet: a number that grows with the order the ids were first asked for it, and
	belongs to the id until it is gone"
	^ RanksMutex critical: [
		Ranks at: anObjectId ifAbsentPut: [ NextRank := NextRank + 1 ] ]
]

{ #category : #comparing }
SoilLateKey >> , someBytes [
	"the key with someBytes behind its own, the primary key an index puts behind the attribute"
	^ self class parts: parts , { someBytes } width: width + someBytes size
]

{ #category : #arithmetic }
SoilLateKey >> - aNumber [
	"only the sign counts, the page compares the key it looks for with the ones it holds: positive for a number, and for
	a late key what the order of the two says"
	^ self compareTo: aNumber
]

{ #category : #comparing }
SoilLateKey >> < aNumber [
	^ (self compareTo: aNumber) < 0
]

{ #category : #comparing }
SoilLateKey >> <= aNumber [
	^ (self compareTo: aNumber) <= 0
]

{ #category : #comparing }
SoilLateKey >> = anObject [
	^ self class == anObject class and: [ (self compareTo: anObject) = 0 ]
]

{ #category : #comparing }
SoilLateKey >> > aNumber [
	^ (self compareTo: aNumber) > 0
]

{ #category : #comparing }
SoilLateKey >> >= aNumber [
	^ (self compareTo: aNumber) >= 0
]

{ #category : #converting }
SoilLateKey >> adaptToInteger: anInteger andSend: aSelector [
	"a number met a late key: every late key is larger than every number"
	aSelector == #- ifTrue: [ ^ -1 ].
	aSelector == #< ifTrue: [ ^ true ].
	aSelector == #<= ifTrue: [ ^ true ].
	aSelector == #> ifTrue: [ ^ false ].
	aSelector == #>= ifTrue: [ ^ false ].
	aSelector == #= ifTrue: [ ^ false ].
	^ SoilUnsupportedError signal: 'a number and a late key cannot be combined with #' , aSelector asString
]

{ #category : #converting }
SoilLateKey >> asByteArray [
	"the bytes of the parts, once the ids are set"
	^ ByteArray streamContents: [ :stream |
		parts do: [ :each |
			(each isKindOf: SoilObjectId)
				ifTrue: [
					each isInitialized ifFalse: [
						^ SoilUnsupportedError signal: each printString , ' has no index yet, the object is not committed' ].
					stream nextPutAll: each asByteArray ]
				ifFalse: [ stream nextPutAll: each ] ] ]
]

{ #category : #converting }
SoilLateKey >> asByteArrayOfSize: anInteger [
	^ self asByteArray asByteArrayOfSize: anInteger
]

{ #category : #converting }
SoilLateKey >> asIndexKeyOfSize: anInteger [
	"the number of the bytes once the ids are set, until then the key itself"
	^ self isResolved
		ifTrue: [ (self asByteArrayOfSize: anInteger) asInteger ]
		ifFalse: [ self ]
]

{ #category : #private }
SoilLateKey >> compareBytesOf: aByteArray with: anotherByteArray [
	1 to: (aByteArray size min: anotherByteArray size) do: [ :each |
		(aByteArray at: each) = (anotherByteArray at: each) ifFalse: [
			^ (aByteArray at: each) < (anotherByteArray at: each) ifTrue: [ -1 ] ifFalse: [ 1 ] ] ].
	^ aByteArray size = anotherByteArray size
		ifTrue: [ 0 ]
		ifFalse: [ aByteArray size < anotherByteArray size ifTrue: [ -1 ] ifFalse: [ 1 ] ]
]

{ #category : #private }
SoilLateKey >> compareTo: anObject [
	"-1, 0 or 1: how this key orders against anObject. Every number is smaller than a late key"
	| theirs |
	(anObject isKindOf: SoilLateKey) ifFalse: [ ^ 1 ].
	theirs := anObject ranks.
	1 to: (ranks size min: theirs size) do: [ :each |
		(ranks at: each) = (theirs at: each) ifFalse: [
			^ (ranks at: each) < (theirs at: each) ifTrue: [ -1 ] ifFalse: [ 1 ] ] ].
	ranks size = theirs size ifFalse: [ ^ ranks size < theirs size ifTrue: [ -1 ] ifFalse: [ 1 ] ].
	^ self compareBytesOf: rest with: anObject rest
]

{ #category : #comparing }
SoilLateKey >> hash [
	^ hashValue
]

{ #category : #testing }
SoilLateKey >> isResolved [
	"whether the ids are set, so that the key has its bytes"
	^ parts allSatisfy: [ :each | (each isKindOf: SoilObjectId) not or: [ each isInitialized ] ]
]

{ #category : #printing }
SoilLateKey >> printOn: aStream [
	super printOn: aStream.
	aStream << ' ' << parts asArray printString
]

{ #category : #accessing }
SoilLateKey >> ranks [
	^ ranks
]

{ #category : #accessing }
SoilLateKey >> rest [
	^ rest
]

{ #category : #initialization }
SoilLateKey >> setParts: aCollection width: anInteger [
	parts := aCollection asArray.
	width := anInteger.
	ranks := (parts select: [ :each | (each isKindOf: SoilObjectId) and: [ each isInitialized not ] ])
		collect: [ :each | self class rankOf: each ].
	rest := ByteArray streamContents: [ :stream |
		parts do: [ :each |
			(each isKindOf: SoilObjectId)
				ifTrue: [ each isInitialized ifTrue: [ stream nextPutAll: each asByteArray ] ]
				ifFalse: [ stream nextPutAll: each ] ] ].
	hashValue := ranks hash bitXor: rest hash
]

{ #category : #accessing }
SoilLateKey >> value [
	"what the journal entry asks its key for when it is written: the number once the ids are set, until then the key itself"
	^ self asIndexKeyOfSize: width
]

{ #category : #accessing }
SoilLateKey >> width [
	^ width
]
