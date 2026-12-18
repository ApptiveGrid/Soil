Extension { #name : #ClassVariable }

{ #category : #'*Soil-Serializer' }
ClassVariable >> soilRelookup [
	"a class variable is looked up in the class it belongs to, which is stored with it.
	If that class is gone, or does not have it any more, it is undeclared"
	owningClass ifNil: [ ^ super soilRelookup ].
	^ (owningClass lookupVar: name) ifNil: [
		UndeclaredVariable registeredWithName: name ]
]
