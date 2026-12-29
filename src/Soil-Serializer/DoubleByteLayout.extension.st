Extension { #name : #DoubleByteLayout }

{ #category : #'*Soil-Serializer' }
DoubleByteLayout >> soilBasicMaterialize: aBehaviorDescription with: materializer [
	| object basicSize |
	object := aBehaviorDescription basicNew: (basicSize := materializer nextLengthEncodedInteger).
	materializer registerObject: object.

	1 to: basicSize do: [:i | object basicAt: i put: materializer nextLengthEncodedInteger].
	^ object
]

{ #category : #'*Soil-Serializer' }
DoubleByteLayout >> soilBasicSerialize: anObject with: serializer [
	| basicSize |
	basicSize := anObject basicSize.
	
	serializer 
		serializeBehaviorDescriptionFor: anObject;
		nextPutLengthEncodedInteger: basicSize.
		
	1 to: basicSize do: [:i |
		serializer nextPutLengthEncodedInteger: (anObject basicAt: i)]
]
