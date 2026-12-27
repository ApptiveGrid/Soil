"
I name the type code that SoilTypeCodeTestMaterializer adds to the ones in SoilTypeCodes. SoilOtherTestTypeCodes uses the same number for something else, see SoilTypeCodeMappingTest.
"
Class {
	#name : #SoilTestTypeCodes,
	#superclass : #SharedPool,
	#classVars : [
		'TypeCodeFirst'
	],
	#category : #'Soil-Serializer-Tests'
}

{ #category : #initialization }
SoilTestTypeCodes class >> initialize [
	TypeCodeFirst := 128
]
