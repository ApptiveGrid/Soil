Extension { #name : #WeakLayout }

{ #category : #'*Soil-Serializer' }
WeakLayout >> soilBasicMaterialize: aBehaviorDescription with: materializer [
	| object basicSize |
	"this method is the same as in VariableLayout, because in Pharo 11 WeakLayout
	is not a subclass of VariableLayout"

	"if we read an object that was stored with a fixed layout, there is no size written"
	basicSize := aBehaviorDescription isFixedLayout
		ifTrue: [ 0 ]
		ifFalse: [ materializer nextLengthEncodedInteger ].
	object := aBehaviorDescription basicNew: basicSize.
	materializer registerObject: object.

	self updateIvars: aBehaviorDescription with: materializer for: object.
	1 to: basicSize do: [:i | object basicAt: i put: materializer nextSoilObject ].
	^ object
]

{ #category : #'*Soil-Serializer' }
WeakLayout >> soilBasicSerialize: anObject with: serializer [
	| description basicSize|

	description := serializer serializeBehaviorDescriptionFor: anObject.
	basicSize := anObject basicSize.

	serializer nextPutLengthEncodedInteger: basicSize.
	host hasSoilTransientInstVars 
		ifFalse: [1 to: host instSize do: [:index | (anObject instVarAt: index)  soilSerialize: serializer] ]
		ifTrue: [description instVarNames do: [:ivarName | ((host slotNamed: ivarName) read: anObject) soilSerialize: serializer ] ].
	1 to: basicSize do: [:i | (anObject basicAt: i) soilSerialize: serializer ]
]
