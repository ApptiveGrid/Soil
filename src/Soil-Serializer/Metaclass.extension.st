Extension { #name : #Metaclass }

{ #category : #'*Soil-Serializer' }
Metaclass >> hasSoilTransientInstVars [ 
	^ false
]

{ #category : #'*Soil-Serializer' }
Metaclass >> soilBasicSerialize: serializer [

	serializer nextPutMetaclass: self
]

{ #category : #'*Soil-Serializer' }
Metaclass >> soilIsWrittenByValue [
	^ true
]

{ #category : #'*Soil-Serializer' }
Metaclass class >> soilMaterialize: materializer [

	^ materializer nextMetaclass
]

{ #category : #'*Soil-Serializer' }
Metaclass >> soilSerialize: serializer [
	"registration not needed, as we always return the current metaclass on read"
	self soilBasicSerialize: serializer
]
