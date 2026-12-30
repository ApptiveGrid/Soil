"
A SoilVersionedObjectId is an object ID together with a version. It refers to one specific version of an object, where a SoilObjectId refers to the object in general.

It is used for the behavior descriptions of a record: a record has to be read with the version of the SoilBehaviorDescription it was written with, not with the newest one (see SoilPersistentClusterVersion>>#readHeadFrom:).

Create it from an object ID with #asObjectIdVersion:, #asSoilObjectId returns the ID without the version.

Be careful when comparing:

- #= and #hash are inherited and ignore the version: two IDs that differ only in the version are equal
- A SoilVersionedObjectId is never equal to a SoilObjectId. Use #matchesObjectId: to compare just segment and index

#writeOn: and #asByteArray are inherited, too: they do not write the version.
"
Class {
	#name : #SoilVersionedObjectId,
	#superclass : #SoilObjectId,
	#instVars : [
		'version'
	],
	#category : #'Soil-Common-Model'
}

{ #category : #converting }
SoilVersionedObjectId >> asSoilObjectId [
	^ self as: SoilObjectId 
]

{ #category : #testing }
SoilVersionedObjectId >> matchesObjectId: aSoilObjectId [ 
	^ (aSoilObjectId segment == segment) and: [ 
		aSoilObjectId index == index ]
]

{ #category : #accessing }
SoilVersionedObjectId >> objectId [
	^ self
]

{ #category : #printing }
SoilVersionedObjectId >> printOn: aStream [ 
	super printOn: aStream.
	aStream << ':' << version asString 
]

{ #category : #accessing }
SoilVersionedObjectId >> version [

	^ version
]

{ #category : #accessing }
SoilVersionedObjectId >> version: anObject [

	version := anObject
]
