"
A SoilMetrics over given stand-ins for cached segments, for the tests of the sums that SoilMetrics makes over the segments of a database.
"
Class {
	#name : #SoilRecordCacheMetricsStub,
	#superclass : #SoilMetrics,
	#instVars : [
		'segments'
	],
	#category : #'Soil-Core-Tests-Cache'
}

{ #category : #'instance creation' }
SoilRecordCacheMetricsStub class >> segments: aCollection [
	^ self new
		segments: aCollection;
		yourself
]

{ #category : #metrics }
SoilRecordCacheMetricsStub >> cachedSegments [
	^ segments
]

{ #category : #accessing }
SoilRecordCacheMetricsStub >> segments: aCollection [
	segments := aCollection
]
