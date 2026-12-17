Extension { #name : #ClassVariable }

{ #category : #'*Soil-Serializer' }
ClassVariable >> soilRelookup [
	"a class variable is looked up in the class it belongs to, which is stored with it"
	^ (owningClass lookupVar: name) ifNil: [ self ]
]
