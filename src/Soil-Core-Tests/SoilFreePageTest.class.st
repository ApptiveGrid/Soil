Class {
	#name : #SoilFreePageTest,
	#superclass : #TestCase,
	#category : #'Soil-Core-Tests-Index'
}

{ #category : #helpers }
SoilFreePageTest >> fullPageOfSize: anInteger [
	| page |
	page := SoilFreePage new
		offset: 3;
		pageSize: anInteger;
		yourself.
	[ page hasRoom ] whileTrue: [
		page addPage: (SoilFreePage new offset: page pageIndexes size + 100; yourself) ].
	^ page
]

{ #category : #tests }
SoilFreePageTest >> testAFullPageFitsItsPageSize [
	#( 4096 512 ) do: [ :pageSize | | page bytes |
		page := self fullPageOfSize: pageSize.
		bytes := ByteArray streamContents: [ :stream | page writeOn: stream ].
		self assert: bytes size <= pageSize ]
]

{ #category : #tests }
SoilFreePageTest >> testAFullPageIsFilled [
	"a page index more would not fit: what is written of a full page, and the 4 bytes
	of one more page index, are more than the page size. Measured on the written
	bytes, so the test does not repeat the formula of #hasRoom"
	#( 4096 512 ) do: [ :pageSize | | page bytes |
		page := self fullPageOfSize: pageSize.
		bytes := ByteArray streamContents: [ :stream | page writeOn: stream ].
		self assert: bytes size + 4 > pageSize ]
]

{ #category : #tests }
SoilFreePageTest >> testAFullPageReadsBack [
	| page bytes stream read |
	page := self fullPageOfSize: 4096.
	page next: 42.
	bytes := ByteArray streamContents: [ :aStream | page writeOn: aStream ].
	stream := bytes readStream.
	self assert: (SoilIndexPage readPageClassFrom: stream) equals: SoilFreePage.
	read := SoilFreePage new
		offset: 3;
		pageSize: 4096;
		readFrom: stream;
		yourself.
	self assert: read next equals: 42.
	self assert: read pageIndexes asArray equals: page pageIndexes asArray
]
