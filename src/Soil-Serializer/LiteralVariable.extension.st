Extension { #name : #LiteralVariable }

{ #category : #'*Soil-Serializer' }
LiteralVariable >> soilRelookup [
	"my value is not stored (see LiteralVariable class>>#soilTransientInstVars), so a
	materialized variable is only a name: answer the variable of that name in the
	image, or myself if there is none"
	^ (Smalltalk globals lookupVar: name) ifNil: [ self ]
]

{ #category : #'*Soil-Serializer' }
LiteralVariable class >> soilTransientInstVars [
	"We store LiteralVariables, but without the value. This way materialization can re-lookup by name"
	^ #(value)
]
