"
A SoilObjectId is the unique ID of a cluster (a subgraph, identified by its root object) stored in the database.

Object IDs have two parts: segment and index. They are stored in 8 bytes: the segment is the 16 upper bits, the index the 48 lower bits. For now this is fixed.

Segment 0 is used for meta data (e.g. SoilBehaviorDescription), while domain objects are in Segment 1.

The index is assigned when the transaction commits. Until then it is 0 and the ID is not initialized (see #isInitialized). Such IDs are compared by identity, so two new objects never have equal IDs. As #hash changes when the index is set, do not keep a hashed collection of IDs across that point without a rehash.

There are two special IDs: removed and root

- The removed ID is 0:0. It marks removed entries in an index. It is created as an instance of SoilRemovedObjectId, with the ID of the removed value as additional state, but when loaded from disk it is a normal SoilObjectId 0:0
- The ID of the root object is 1:1. #root and #segment:index: always return the same instance for it
"
Class {
	#name : #SoilObjectId,
	#superclass : #Object,
	#instVars : [
		'segment',
		'index'
	],
	#classVars : [
		'RootObjectId'
	],
	#category : #'Soil-Common-Model'
}

{ #category : #examples }
SoilObjectId class >> example [
	<sampleInstance>

	^ self segment: 1 index: 3
]

{ #category : #'instance creation' }
SoilObjectId class >> readFrom: stream [ 
	"for now fix the segment id to be the 16 upper bits and the index be 48 lower bits
	If this is changed, please update the optimization in ByteArray>>#isRemoved"
	
	| segment index |
	segment := (stream next: 2) asInteger.
	index := (stream next: 6) asInteger.
	^ self segment: segment index: index
]

{ #category : #'instance creation' }
SoilObjectId class >> root [
	^ RootObjectId ifNil: [ RootObjectId := self new segment: 1; index: 1 ]
]

{ #category : #'instance creation' }
SoilObjectId class >> segment: segmentId index: index [
	(segmentId == 1 and: [ index == 1 ]) ifTrue: [ ^ self root ].
	^ self basicNew
		segment: segmentId index: index
]

{ #category : #comparing }
SoilObjectId >> = anObjectId [ 
	(anObjectId class == self class) ifFalse: [ ^ false ].
	"object ids are generated with zero as index because the allocation of the 
	real index needs to be done on commit time"
	(index == 0) ifTrue: [ ^ self == anObjectId ].
	^ segment = anObjectId segment and: [ 
		index = anObjectId index ]
]

{ #category : #visiting }
SoilObjectId >> acceptSoil: aSoilVisitor [ 
	^ aSoilVisitor visitObjectId: self
]

{ #category : #converting }
SoilObjectId >> asByteArray [
	| bytes |
	bytes := ByteArray new: 8.
	"segment: 2 bytes, big-endian"
	bytes
		at: 1 put: ((segment bitShift: -8) bitAnd: 16rFF);
		at: 2 put: (segment bitAnd: 16rFF);
	"index: 6 bytes, big-endian"
		at: 3 put: ((index bitShift: -40) bitAnd: 16rFF);
		at: 4 put: ((index bitShift: -32) bitAnd: 16rFF);
		at: 5 put: ((index bitShift: -24) bitAnd: 16rFF);
		at: 6 put: ((index bitShift: -16) bitAnd: 16rFF);
		at: 7 put: ((index bitShift: -8) bitAnd: 16rFF);
		at: 8 put: (index bitAnd: 16rFF).
	^ bytes
]

{ #category : #converting }
SoilObjectId >> asByteArrayOfSize: anInteger [ 
	(anInteger == 8) ifFalse: [ Error signal: 'for now an objectId is of size 8' ].
	^ self asByteArray 
]

{ #category : #converting }
SoilObjectId >> asObjectIdVersion: anInteger [ 
	^ (self as: SoilVersionedObjectId)
		version: anInteger 
]

{ #category : #converting }
SoilObjectId >> asSoilObjectId [
	^ self 
]

{ #category : #testing }
SoilObjectId >> hasSameSegment: aSegment andIndex: anIndex [ 
	^ (segment == aSegment) and: [ index == anIndex ]
]

{ #category : #comparing }
SoilObjectId >> hash [ 
	"if an index is 0 we fall back to identityHash in order to
	make two uninitialized objectIds distinct"
	(index == 0) ifTrue: [ ^ self identityHash ].
	^ segment hash bitXor: index hash
]

{ #category : #accessing }
SoilObjectId >> index [
	^ index
]

{ #category : #accessing }
SoilObjectId >> index: anInteger [
	index := anInteger 
]

{ #category : #testing }
SoilObjectId >> isInitialized [
	^ index > 0
]

{ #category : #testing }
SoilObjectId >> isMeta [ 
	^ segment == 0
]

{ #category : #testing }
SoilObjectId >> isObjectId [ 
	^ true
]

{ #category : #testing }
SoilObjectId >> isRemoved [ 
	^ (segment == 0) and: [index == 0]
]

{ #category : #testing }
SoilObjectId >> isRestorable [
	^ false
]

{ #category : #testing }
SoilObjectId >> isSameObjectId: aSOObjectId [ 
	^ aSOObjectId hasSameSegment: segment andIndex: index
]

{ #category : #printing }
SoilObjectId >> printOn: aStream [ 
	aStream << 'ObjectId(' << segment asString << ':' << index asString << ')'
]

{ #category : #accessing }
SoilObjectId >> segment [
	^ segment
]

{ #category : #accessing }
SoilObjectId >> segment: anInteger [ 
	segment := anInteger  
	
]

{ #category : #accessing }
SoilObjectId >> segment: segmentNo index: segmentIndex [ 
	segment := segmentNo.
	index := segmentIndex 
]

{ #category : #accessing }
SoilObjectId >> setIndex: anInteger [ 
	index := anInteger 
]

{ #category : #'recursive hash' }
SoilObjectId >> soilRecursiveHashWith: aSet [ 
	^ (segment soilRecursiveHashWith: aSet) bitXor: (index soilRecursiveHashWith: aSet)
]

{ #category : #comparing }
SoilObjectId >> soilSizeInMemory [
	"recursive #sizeInMemory for Soil. 
	Note: only works for some objects, e.g. SoilPersistentClusterVersion"
	^ self sizeInMemory 
		+ segment sizeInMemory 
		+ index sizeInMemory 

]

{ #category : #writing }
SoilObjectId >> writeOn: aStream [ 
	"for now fix the segment id to be the 16 upper bits and the index 
	be 48 lower bits"
	aStream 
		nextPutAll: (segment asByteArrayOfSize: 2);
		nextPutAll: (index asByteArrayOfSize: 6)
]
