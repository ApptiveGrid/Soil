"
A stand-in for a SoilPersistentClusterVersion in the tests of SoilRecordCache: it has an object id and a weight, nothing else.
"
Class {
	#name : #SoilRecordCacheTestRecord,
	#superclass : #Object,
	#instVars : [
		'objectId',
		'weight'
	],
	#category : #'Soil-Core-Tests-Cache'
}

{ #category : #'instance creation' }
SoilRecordCacheTestRecord class >> weight: anInteger index: anotherInteger [
	^ self new
		weight: anInteger;
		objectId: (SoilObjectId segment: 1 index: anotherInteger);
		yourself
]

{ #category : #accessing }
SoilRecordCacheTestRecord >> cacheWeight [
	^ weight
]

{ #category : #accessing }
SoilRecordCacheTestRecord >> objectId [
	^ objectId
]

{ #category : #accessing }
SoilRecordCacheTestRecord >> objectId: aSoilObjectId [
	objectId := aSoilObjectId
]

{ #category : #accessing }
SoilRecordCacheTestRecord >> weight: anInteger [
	weight := anInteger
]
