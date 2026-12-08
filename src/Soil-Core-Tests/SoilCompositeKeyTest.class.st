"
Tests for the keys that contain object ids: SoilCompositeKey, SoilKeyEncoding for an object id and a composite key. For an id that has
no index yet the encoding gives a SoilLateKey, see SoilLateKeyTest.
"
Class {
	#name : #SoilCompositeKeyTest,
	#superclass : #TestCase,
	#instVars : [
		'soil'
	],
	#category : #'Soil-Core-Tests-Index'
}

{ #category : #running }
SoilCompositeKeyTest >> setUp [
	super setUp.
	soil := Soil path: 'soil-tests'.
	soil
		destroy;
		initializeFilesystem
]

{ #category : #running }
SoilCompositeKeyTest >> tearDown [
	soil ifNotNil: [ soil close ].
	super tearDown
]

{ #category : #tests }
SoilCompositeKeyTest >> testACompositeKeyIsEqualToOneWithTheSameParts [
	| id |
	id := SoilObjectId segment: 1 index: 5.
	self
		assert: (SoilCompositeKey parts: { id. #[ 1 2 ] })
		equals: (SoilCompositeKey parts: { SoilObjectId segment: 1 index: 5. #[ 1 2 ] }).
	self
		deny: (SoilCompositeKey parts: { id. #[ 1 2 ] }) = (SoilCompositeKey parts: { id. #[ 1 3 ] })
]

{ #category : #tests }
SoilCompositeKeyTest >> testACompositeKeyOfAnIdWithoutIndexHasNoBytes [
	| key |
	key := SoilCompositeKey parts: { SoilObjectId segment: 1 index: 0. #[ 1 ] }.
	self assert: key hasUninitializedIds.
	self should: [ key asByteArray ] raise: SoilUnsupportedError
]

{ #category : #tests }
SoilCompositeKeyTest >> testACompositeKeyTakesObjectIdsAndByteArraysOnly [
	self should: [ SoilCompositeKey parts: { 'abc' } ] raise: SoilUnsupportedError.
	self should: [ SoilCompositeKey parts: { 7 } ] raise: SoilUnsupportedError
]

{ #category : #tests }
SoilCompositeKeyTest >> testEncodingACompositeKeyPutsItsPartsOneAfterTheOther [
	| key |
	key := SoilCompositeKey parts: { SoilObjectId segment: 1 index: 5. #[ 7 8 ] }.
	self
		assert: (SoilKeyEncoding standard encode: key width: 12)
		equals: #[ 0 1 0 0 0 0 0 5 7 8 0 0 ]
]

{ #category : #tests }
SoilCompositeKeyTest >> testEncodingAnObjectIdTakesItsBytesLeftAligned [
	| encoding |
	encoding := SoilKeyEncoding standard.
	self
		assert: (encoding encode: (SoilObjectId segment: 1 index: 5) width: 10)
		equals: #[ 0 1 0 0 0 0 0 5 0 0 ].
	self should: [ encoding encode: (SoilObjectId segment: 1 index: 5) width: 4 ] raise: SoilUnsupportedError
]

{ #category : #tests }
SoilCompositeKeyTest >> testEncodingAnObjectIdWithoutIndexGivesALateKey [
	| key |
	key := SoilKeyEncoding standard encode: (SoilObjectId segment: 1 index: 0) width: 8.
	self assert: key class equals: SoilLateKey.
	self assert: key width equals: 8.
	self deny: key isResolved
]
