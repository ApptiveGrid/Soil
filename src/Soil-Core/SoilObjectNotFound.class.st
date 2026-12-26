"
I am signalled by SoilBehaviorRegistry when it can not find a version of a behavior description. #segment is always 0, the segment of the behavior descriptions, #index is the index of the description there.

For other objects see SoilIndexOutOfRange and SoilUnreadableRecord.
"
Class {
	#name : #SoilObjectNotFound,
	#superclass : #SoilError,
	#instVars : [
		'segment',
		'index'
	],
	#category : #'Soil-Core-Error'
}

{ #category : #accessing }
SoilObjectNotFound >> index [

	^ index
]

{ #category : #accessing }
SoilObjectNotFound >> index: anObject [

	index := anObject
]

{ #category : #accessing }
SoilObjectNotFound >> segment [

	^ segment
]

{ #category : #accessing }
SoilObjectNotFound >> segment: anObject [

	segment := anObject
]
