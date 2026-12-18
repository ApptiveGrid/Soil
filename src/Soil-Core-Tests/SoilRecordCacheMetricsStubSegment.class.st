"
Stands in for a SoilCachedObjectSegment where SoilMetrics asks for its #cache and #recordCache.
"
Class {
	#name : #SoilRecordCacheMetricsStubSegment,
	#superclass : #Object,
	#instVars : [
		'cache'
	],
	#category : #'Soil-Core-Tests-Cache'
}

{ #category : #'instance creation' }
SoilRecordCacheMetricsStubSegment class >> cache: aSoilRecordCacheAccess [
	^ self new
		setCache: aSoilRecordCacheAccess;
		yourself
]

{ #category : #accessing }
SoilRecordCacheMetricsStubSegment >> cache [
	^ cache
]

{ #category : #accessing }
SoilRecordCacheMetricsStubSegment >> recordCache [
	^ cache cache
]

{ #category : #initialization }
SoilRecordCacheMetricsStubSegment >> setCache: aSoilRecordCacheAccess [
	cache := aSoilRecordCacheAccess
]
