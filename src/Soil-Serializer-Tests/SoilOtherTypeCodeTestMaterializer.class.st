"
I add TypeCodeOther to the table, see SoilTypeCodeMappingTest. SoilTypeCodeTestMaterializer reads the same number as something else.
"
Class {
	#name : #SoilOtherTypeCodeTestMaterializer,
	#superclass : #SoilMaterializer,
	#pools : [
		'SoilOtherTestTypeCodes'
	],
	#category : #'Soil-Serializer-Tests'
}

{ #category : #'type codes' }
SoilOtherTypeCodeTestMaterializer class >> newTypeCodeMapping [
	^ super newTypeCodeMapping
		at: TypeCodeOther put: [ :materializer | #other -> materializer nextSoilObject ];
		yourself
]
