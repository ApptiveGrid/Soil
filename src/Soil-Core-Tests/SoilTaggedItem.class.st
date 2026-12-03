"
An element with a collection of values for the tests of a multi key index: the tags of an item.
"
Class {
	#name : #SoilTaggedItem,
	#superclass : #Object,
	#instVars : [
		'id',
		'tags'
	],
	#category : #'Soil-Core-Tests'
}

{ #category : #'instance creation' }
SoilTaggedItem class >> id: anId tags: someTags [
	^ self new
		id: anId;
		tags: someTags;
		yourself
]

{ #category : #accessing }
SoilTaggedItem >> id [
	^ id
]

{ #category : #accessing }
SoilTaggedItem >> id: aString [
	id := aString
]

{ #category : #accessing }
SoilTaggedItem >> tags [
	^ tags
]

{ #category : #accessing }
SoilTaggedItem >> tags: aCollection [
	tags := aCollection
]
