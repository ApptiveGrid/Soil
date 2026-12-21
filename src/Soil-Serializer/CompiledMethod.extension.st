Extension { #name : #CompiledMethod }

{ #category : #'*Soil-Serializer' }
CompiledMethod >> soilBasicSerialize: serializer [
	serializer nextPutCompiledMethod: self
]

{ #category : #'*Soil-Serializer' }
CompiledMethod >> soilCompiledBlockAtPath: aPath [
	"answer the compiled block the path of literal indexes leads to, see
	CompiledBlock>>#soilPathInMethod. An index of 0 goes from a clean block to its code.
	Answer nil if the path leads nowhere: the method can be another one than the one the
	path was made for"
	| code |
	code := self.
	aPath do: [ :index |
		code := index = 0
			ifTrue: [
				code isBlock ifFalse: [ ^ nil ].
				code compiledBlock ]
			ifFalse: [
				(code isCompiledMethod or: [ code isCompiledBlock ]) ifFalse: [ ^ nil ].
				index > code numLiterals ifTrue: [ ^ nil ].
				code literalAt: index ] ].
	^ code isCompiledBlock ifTrue: [ code ] ifFalse: [ nil ]
]

{ #category : #'*Soil-Serializer' }
CompiledMethod class >> soilMaterialize: materializer [ 
	^ materializer nextCompiledMethod: self
]
