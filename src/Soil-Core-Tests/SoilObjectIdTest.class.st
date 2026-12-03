Class {
	#name : #SoilObjectIdTest,
	#superclass : #TestCase,
	#category : #'Soil-Core-Tests-Index'
}

{ #category : #tests }
SoilObjectIdTest >> testAsByteArray [

	self assert: SoilObjectId root asByteArray equals: #[ 0 1 0 0 0 0 0 1 ].
	self assert: SoilObjectId example asByteArray equals: #[0 1 0 0 0 0 0 3].
	self assert: (SoilObjectId segment: 0 index: 0) asByteArray equals: #[0 0 0 0 0 0 0 0 ].
]
