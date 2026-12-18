Extension { #name : #LiteralVariable }

{ #category : #'*Soil-Serializer' }
LiteralVariable >> soilRelookup [
	"my value is not stored (see LiteralVariable class>>#soilTransientInstVars), so a
	materialized variable is only a name: answer the variable of that name in the
	image. If there is none, the variable is undeclared, as the compiler would have it:
	when it is defined later, it is that variable"
	^ (Smalltalk globals lookupVar: name) ifNil: [
		UndeclaredVariable registeredWithName: name ]
]

{ #category : #'*Soil-Serializer' }
LiteralVariable class >> soilTransientInstVars [
	"We store LiteralVariables, but without the value. This way materialization can re-lookup by name"
	^ #(value)
]
