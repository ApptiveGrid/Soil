"
Tests for the keys that contain object ids: SoilCompositeKey and SoilKeyEncoding for a composite key. For the part of an object that is
new, the id of which has no index yet, the encoding gives a SoilLateKey, see SoilLateKeyTest. The parts of the new objects are made by
hand here, with the number a transaction would give them, see SoilKeyPartTest.
"
Class {
	#name : #SoilCompositeKeyTest,
	#superclass : #TestCase,
	#category : #'Soil-Core-Tests-Index'
}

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
SoilCompositeKeyTest >> testACompositeKeyOfANewObjectHasNoBytes [
	| key |
	key := SoilCompositeKey parts: { SoilNewObjectKeyPart objectId: (SoilObjectId segment: 1 index: 0) number: 1. #[ 1 ] }.
	self deny: key hasKeyBytes.
	self assert: key keyByteSize equals: 9.
	self should: [ key asByteArray ] raise: SoilUnsupportedError
]

{ #category : #tests }
SoilCompositeKeyTest >> testACompositeKeyRefusesTheRawIdOfAnObjectWithoutIndexAndNamesTheCallThatGivesThePart [
	| error |
	error := [ SoilCompositeKey parts: { SoilObjectId segment: 1 index: 0. #[ 1 ] }. nil ]
		on: SoilUnsupportedError
		do: [ :each | each return: each ].
	self assert: error notNil.
	self assert: (error messageText includesSubstring: 'keyPartOf:')
]

{ #category : #tests }
SoilCompositeKeyTest >> testACompositeKeyTakesByteArraysIdsAndPartsOfNewObjectsOnly [
	self should: [ SoilCompositeKey parts: { 'abc' } ] raise: SoilUnsupportedError.
	self should: [ SoilCompositeKey parts: { 7 } ] raise: SoilUnsupportedError.
	self should: [ SoilCompositeKey parts: { nil } ] raise: SoilUnsupportedError
]

{ #category : #tests }
SoilCompositeKeyTest >> testEncodingACompositeKeyOfANewObjectGivesALateKeyOfTheWidth [
	| key |
	key := SoilKeyEncoding standard
		encode: (SoilCompositeKey parts: { SoilNewObjectKeyPart objectId: (SoilObjectId segment: 1 index: 0) number: 1. #[ 7 8 ] })
		width: 12.
	self assert: key class equals: SoilLateKey.
	self assert: key width equals: 12.
	self deny: key isResolved
]

{ #category : #tests }
SoilCompositeKeyTest >> testEncodingACompositeKeyPutsItsPartsOneAfterTheOther [
	| key |
	key := SoilCompositeKey parts: { SoilObjectId segment: 1 index: 5. #[ 7 8 ] }.
	self
		assert: (SoilKeyEncoding standard encode: key width: 12)
		equals: #[ 0 1 0 0 0 0 0 5 7 8 0 0 ].
	self should: [ SoilKeyEncoding standard encode: key width: 9 ] raise: SoilUnsupportedError
]

{ #category : #tests }
SoilCompositeKeyTest >> testEncodingAKeyOfAnIdOnceItIsSetGivesItsBytes [
	| part key |
	"the part was made before the commit gave the id its index: it has the bytes of the id now"
	part := SoilNewObjectKeyPart objectId: (SoilObjectId segment: 1 index: 0) number: 1.
	key := SoilCompositeKey parts: { part. #[ 7 8 ] }.
	part objectId index: 5.
	self
		assert: (SoilKeyEncoding standard encode: key width: 12)
		equals: #[ 0 1 0 0 0 0 0 5 7 8 0 0 ]
]

{ #category : #tests }
SoilCompositeKeyTest >> testTheValuesThatAreIndexedTodayDoNotMeetTheCompositeKeyInTheEncoding [
	| encoding |
	encoding := SoilKeyEncoding standard.
	self assert: (encoding encode: 'ab' width: 4) equals: #[ 97 98 0 0 ].
	self assert: (encoding encode: #[ 1 2 ] width: 4) equals: #[ 1 2 0 0 ].
	self assert: (encoding encode: 258 width: 4) equals: #[ 0 0 1 2 ].
	self should: [ encoding encode: nil width: 4 ] raise: SoilUnsupportedError.
	self should: [ encoding encode: Object new width: 4 ] raise: SoilUnsupportedError.
	self should: [ encoding encode: (SoilObjectId segment: 1 index: 5) width: 8 ] raise: SoilUnsupportedError
]
