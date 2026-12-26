Extension { #name : #Fraction }

{ #category : #'*Soil-Serializer' }
Fraction >> soilBasicSerialize: serializer [
	"numerator and denominator are always integers, and the denominator is positive,
	see #setNumerator:denominator:"
	self class == Fraction ifFalse: [ ^ super soilBasicSerialize: serializer ].
	serializer nextPutFraction: self
]

{ #category : #'*Soil-Serializer' }
Fraction class >> soilMaterialize: materializer [

	^ materializer nextFraction: self
]
