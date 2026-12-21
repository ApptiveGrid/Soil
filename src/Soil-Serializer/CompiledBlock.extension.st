Extension { #name : #CompiledBlock }

{ #category : #'*Soil-Serializer' }
CompiledBlock >> soilBasicSerialize: serializer [
	serializer nextPutCompiledBlock: self
]

{ #category : #'*Soil-Serializer' }
CompiledBlock >> soilHasSameCodeAs: aCompiledBlock [
	"compare everything but the outer code. #= is not enough: it compares clean blocks in
	the literals by identity, but a materialized one is a new object. Its compiled block is
	the one of the image if that code did not change"
	(self header = aCompiledBlock header and: [
		 self bytecodes = aCompiledBlock bytecodes ]) ifFalse: [ ^ false ].
	^ (1 to: self numLiterals - 1) allSatisfy: [ :index | | mine other |
		mine := self literalAt: index.
		other := aCompiledBlock literalAt: index.
		(mine isBlock and: [ other isBlock ])
			ifTrue: [ mine compiledBlock == other compiledBlock ]
			ifFalse: [ mine == other or: [ mine literalEqual: other ] ] ]
]

{ #category : #'*Soil-Serializer' }
CompiledBlock class >> soilMaterialize: materializer [ 
	^ materializer nextCompiledBlock: self
]

{ #category : #'*Soil-Serializer' }
CompiledBlock >> soilPathInMethod [
	"answer the path of literal indexes that leads from the method to me, or nil if I can not
	be found again that way: I have no outer code, or the method is not installed (a DoIt,
	or it was changed since). The path holds bytes, so it can not name a literal above 255"
	<ignoreNotImplementedSelectors: #(pathOfLiteralIndexes)>
	| code |
	"#pathOfLiteralIndexes exists from Pharo 13 on"
	SystemVersion current major < 13 ifTrue: [ ^ nil ].
	code := self.
	[ code isCompiledBlock ] whileTrue: [
		code := code outerCode.
		(code isNil or: [ code numLiterals > 255 ]) ifTrue: [ ^ nil ] ].
	code isInstalled ifFalse: [ ^ nil ].
	^ self pathOfLiteralIndexes
]
