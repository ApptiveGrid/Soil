Extension { #name : #FixedLayout }

{ #category : #'*Soil-Serializer' }
FixedLayout >> soilBasicMaterialize: aBehaviorDescription with: materializer [
	| object |
	object := aBehaviorDescription basicNew.
	materializer registerObject: object.

	self updateIvars: aBehaviorDescription with: materializer for: object.
	^ object
]

{ #category : #'*Soil-Serializer' }
FixedLayout >> updateIvars: aBehaviorDescription with: materializer for: object [
	| basicSize |
	"if we read an object that was stored with a variable layout, there is a size written"
	basicSize := aBehaviorDescription isVariableLayout
		ifTrue: [ materializer nextLengthEncodedInteger ]
		ifFalse: [ 0 ].

	super updateIvars: aBehaviorDescription with: materializer for: object.

	"we have no place for the elements, but they follow the ivars: read but ignore"
	basicSize timesRepeat: [ materializer nextSoilObject ]
]
