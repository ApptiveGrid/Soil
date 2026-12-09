"
Tests for SoilLateKey alone: what the pages of an index ask of a key (#-, the relational operators, with a number on either
side), the order of late keys among themselves, equality and hash, and the number a key becomes when its ids are set. The parts
of the new objects are made by hand here, with the number a transaction would give them, see SoilKeyPartTest.
"
Class {
	#name : #SoilLateKeyTest,
	#superclass : #TestCase,
	#category : #'Soil-Core-Tests-Index'
}

{ #category : #helpers }
SoilLateKeyTest >> keyOf: aPart field: aNumber primary: aByteArray [
	^ (SoilKeyEncoding standard
		encode: (SoilCompositeKey parts: { aPart. #[ 0 0 0 0 0 0 0 0 ] copy at: 8 put: aNumber; yourself })
		width: 16) , aByteArray
]

{ #category : #helpers }
SoilLateKeyTest >> newPartNumbered: anInteger [
	"the part of an object that is new: an id that has no index yet and a number of its transaction"
	^ SoilNewObjectKeyPart objectId: (SoilObjectId segment: 1 index: 0) number: anInteger
]

{ #category : #tests }
SoilLateKeyTest >> testALateKeyAnswersItsBytesToWhoAsksForAByte [
	| part key |
	part := self newPartNumbered: 1.
	key := self keyOf: part field: 7 primary: #[ 1 2 3 4 5 6 7 8 ].
	self should: [ key at: 1 ] raise: SoilUnsupportedError.
	part objectId index: 5.
	self assert: (key at: 2) equals: 1.
	self assert: (key at: 8) equals: 5
]

{ #category : #tests }
SoilLateKeyTest >> testALateKeyIsEqualToAKeyOfTheSamePartAndBytesAndToNoOtherKey [
	| part key |
	part := self newPartNumbered: 1.
	key := self keyOf: part field: 7 primary: #[ 1 2 3 4 5 6 7 8 ].
	self assert: key equals: (self keyOf: part field: 7 primary: #[ 1 2 3 4 5 6 7 8 ]).
	self assert: key hash equals: (self keyOf: part field: 7 primary: #[ 1 2 3 4 5 6 7 8 ]) hash.
	self deny: key = (self keyOf: part field: 8 primary: #[ 1 2 3 4 5 6 7 8 ]).
	self deny: key = (self keyOf: part field: 7 primary: #[ 1 2 3 4 5 6 7 9 ]).
	"another new object is another key, though it has the same bytes"
	self deny: key = (self keyOf: (self newPartNumbered: 2) field: 7 primary: #[ 1 2 3 4 5 6 7 8 ])
]

{ #category : #tests }
SoilLateKeyTest >> testALateKeyIsItsOwnIndexKeyUntilTheIdIsSetAndTheNumberOfItsBytesAfter [
	| part key |
	part := self newPartNumbered: 1.
	key := self keyOf: part field: 7 primary: #[ 1 2 3 4 5 6 7 8 ].
	self assert: (key asIndexKeyOfSize: 24) == key.
	self assert: key value == key.
	self should: [ key asByteArray ] raise: SoilUnsupportedError.
	part objectId index: 5.
	self assert: key isResolved.
	self assert: (key asIndexKeyOfSize: 24) equals: #[ 0 1 0 0 0 0 0 5 0 0 0 0 0 0 0 7 1 2 3 4 5 6 7 8 ] asInteger.
	self assert: key value equals: (key asIndexKeyOfSize: 24).
	self assert: key asByteArray equals: #[ 0 1 0 0 0 0 0 5 0 0 0 0 0 0 0 7 1 2 3 4 5 6 7 8 ]
]

{ #category : #tests }
SoilLateKeyTest >> testALateKeyIsLargerThanEveryNumberNoMatterTheSide [
	| key |
	key := self keyOf: (self newPartNumbered: 1) field: 7 primary: #[ 1 2 3 4 5 6 7 8 ].
	#( 0 1 16rFFFFFFFF ) , { (2 raisedTo: 190). (2 raisedTo: 192) - 1 } do: [ :each |
		self assert: key - each > 0.
		self assert: each - key < 0.
		self assert: key > each.
		self assert: key >= each.
		self deny: key < each.
		self deny: key <= each.
		self assert: each < key.
		self assert: each <= key.
		self deny: each > key.
		self deny: each >= key.
		self deny: each = key.
		self deny: key = each ]
]

{ #category : #tests }
SoilLateKeyTest >> testALateKeyKeepsItsHashAndItsPlaceWhenTheIdIsSet [
	| part key other hash |
	part := self newPartNumbered: 1.
	key := self keyOf: part field: 7 primary: #[ 1 2 3 4 5 6 7 8 ].
	other := self keyOf: (self newPartNumbered: 2) field: 7 primary: #[ 1 2 3 4 5 6 7 8 ].
	hash := key hash.
	self assert: (key compareTo: other) < 0.
	part objectId index: 5.
	self assert: key hash equals: hash.
	self assert: (key compareTo: other) < 0.
	self assert: key > 16rFFFFFFFF
]

{ #category : #tests }
SoilLateKeyTest >> testLateKeysOfOneNewObjectStandTogetherInTheOrderOfTheirBytes [
	| a b keys |
	a := self newPartNumbered: 1.
	b := self newPartNumbered: 2.
	keys := {
		self keyOf: a field: 9 primary: #[ 0 0 0 0 0 0 0 1 ].
		self keyOf: b field: 1 primary: #[ 0 0 0 0 0 0 0 1 ].
		self keyOf: a field: 7 primary: #[ 0 0 0 0 0 0 0 2 ].
		self keyOf: a field: 7 primary: #[ 0 0 0 0 0 0 0 1 ] }.
	keys := keys asSortedCollection: [ :x :y | (x compareTo: y) <= 0 ].
	self
		assert: (keys collect: [ :each | each rest ]) asArray
		equals: { #[ 0 0 0 0 0 0 0 7 0 0 0 0 0 0 0 1 ]. #[ 0 0 0 0 0 0 0 7 0 0 0 0 0 0 0 2 ]. #[ 0 0 0 0 0 0 0 9 0 0 0 0 0 0 0 1 ]. #[ 0 0 0 0 0 0 0 1 0 0 0 0 0 0 0 1 ] }.
	"the keys of a come first, as a has the lower number"
	self assert: (keys collect: [ :each | each numbers ]) asArray equals: #( #( 1 ) #( 1 ) #( 1 ) #( 2 ) )
]
