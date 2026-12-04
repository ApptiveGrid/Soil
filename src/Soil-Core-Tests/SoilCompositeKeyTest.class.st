"
Tests for the keys that contain object ids: SoilCompositeKey, SoilKeyEncoding for an object id and a composite key, and
the provisional ids of a transaction.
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
SoilCompositeKeyTest >> testEncodingAnObjectIdWithoutIndexIsAnError [
	self
		should: [ SoilKeyEncoding standard encode: (SoilObjectId segment: 1 index: 0) width: 8 ]
		raise: SoilUnsupportedError
]

{ #category : #tests }
SoilCompositeKeyTest >> testProvisionalIdsAreOneForEachObjectAndTheSameEachTime [
	| tx first second |
	tx := soil newTransaction.
	first := tx newObjectId.
	second := tx newObjectId.
	self deny: (tx provisionalObjectIdFor: first) = (tx provisionalObjectIdFor: second).
	self assert: (tx provisionalObjectIdFor: first) == (tx provisionalObjectIdFor: first).
	self assert: (tx provisionalObjectIdFor: first) isInitialized.
	self assert: (tx provisionalObjectIdFor: first) segment equals: 16rFFFF.
	self
		deny: (tx provisionalObjectIdFor: first) asByteArray = (tx provisionalObjectIdFor: second) asByteArray
]
