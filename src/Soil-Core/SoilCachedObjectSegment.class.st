Class {
	#name : #SoilCachedObjectSegment,
	#superclass : #SoilObjectSegment,
	#instVars : [
		'cache'
	],
	#category : #'Soil-Core-Model'
}

{ #category : #converting }
SoilCachedObjectSegment >> asCachedSegment [ 
	^ self
]

{ #category : #accessing }
SoilCachedObjectSegment >> at: anInteger [ 
	^ (cache 
		at: anInteger 
		ifAbsentPut: [ super at: anInteger ]) copy
]

{ #category : #accessing }
SoilCachedObjectSegment >> at: anInteger putBytes: bytes [ 
	| position |
	position := super at: anInteger putBytes: bytes.
	cache 
		at: anInteger 
		put: ((SoilPersistentClusterVersion readFrom: bytes readStream)
			objectId: (SoilObjectId segment: id index: anInteger);
			position: position;
			yourself).
	^ position
]

{ #category : #accessing }
SoilCachedObjectSegment >> cache [
	^ cache
]

{ #category : #accessing }
SoilCachedObjectSegment >> flushCachedObjectRecords [
	cache removeAll
]

{ #category : #initialization }
SoilCachedObjectSegment >> initialize [ 
	super initialize.
	self resetCache 
]

{ #category : #accessing }
SoilCachedObjectSegment >> putAll: aCollectionOfAssociations [
	| positions |
	positions := super putAll: aCollectionOfAssociations.
	aCollectionOfAssociations with: positions do: [ :each :position |
		cache 
			at: each key 
			put: ((SoilPersistentClusterVersion readFrom: each value readStream)
				objectId: (SoilObjectId segment: id index: each key);
				position: position;
				yourself) ].
	^ positions
]

{ #category : #gc }
SoilCachedObjectSegment >> replaceWith: aCloneSegment [
	"the cached records carry positions of the files that are replaced, drop them"
	super replaceWith: aCloneSegment.
	self flushCachedObjectRecords
]

{ #category : #initialization }
SoilCachedObjectSegment >> resetCache [
	cache := LRUCache new
		beThreadSafe  
]

{ #category : #accessing }
SoilCachedObjectSegment >> weight: anInteger [ 
	cache maximumWeight: anInteger 
]
