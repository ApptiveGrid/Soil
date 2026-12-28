"
I count how often I am sent #soilMaterialized:. It should be once for each object that is read, no matter how often it is referenced.
"
Class {
	#name : #SoilMaterializedCounterTestObject,
	#superclass : #Object,
	#instVars : [
		'count'
	],
	#category : #'Soil-Serializer-Tests'
}

{ #category : #accessing }
SoilMaterializedCounterTestObject >> count [
	^ count
]

{ #category : #initialization }
SoilMaterializedCounterTestObject >> initialize [
	super initialize.
	count := 0
]

{ #category : #serialization }
SoilMaterializedCounterTestObject >> soilMaterialized: aMaterializer [
	count := count + 1
]
