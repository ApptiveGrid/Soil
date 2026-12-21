Class {
	#name : #SoilManualTrackingStrategy,
	#superclass : #SoilReadWriteStrategy,
	#category : #'Soil-Core-Model'
}

{ #category : #public }
SoilManualTrackingStrategy >> markDirty: anObject [ 
	transaction addObjectToBeCommited: anObject 
]

{ #category : #strategy }
SoilManualTrackingStrategy >> prepareCommit [ 
	self serializeObjects 
]
