"
I name the type code that SoilOtherTypeCodeTestMaterializer adds to the ones in SoilTypeCodes. SoilTestTypeCodes uses the same number for something else, see SoilTypeCodeMappingTest.
"
Class {
	#name : #SoilOtherTestTypeCodes,
	#superclass : #SharedPool,
	#classVars : [
		'TypeCodeOther'
	],
	#category : #'Soil-Serializer-Tests'
}

{ #category : #initialization }
SoilOtherTestTypeCodes class >> initialize [
	TypeCodeOther := 128
]
