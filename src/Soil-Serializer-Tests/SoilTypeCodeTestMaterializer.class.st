"
I add TypeCodeFirst to the table, see SoilTypeCodeMappingTest. SoilOtherTypeCodeTestMaterializer reads the same number as something else.
"
Class {
	#name : #SoilTypeCodeTestMaterializer,
	#superclass : #SoilMaterializer,
	#pools : [
		'SoilTestTypeCodes'
	],
	#category : #'Soil-Serializer-Tests'
}

{ #category : #'type codes' }
SoilTypeCodeTestMaterializer class >> newTypeCodeMapping [
	^ super newTypeCodeMapping
		at: TypeCodeFirst put: [ :materializer | #first -> materializer nextSoilObject ];
		yourself
]
