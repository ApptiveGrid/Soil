"
PROBE (Weg d). Tests for SoilLateKey alone: what the pages of an index ask of a key (#-, the relational operators, with a number
on either side), the order of late keys among themselves, equality and hash, and the number a key becomes when its ids are set.
"
Class {
	#name : #SoilLateKeyTest,
	#superclass : #TestCase,
	#category : #'Soil-Core-Tests-Index'
}

{ #category : #helpers }
SoilLateKeyTest >> keyOf: anId field: aNumber primary: aByteArray [
	^ (SoilKeyEncoding standard
		encode: (SoilCompositeKey parts: { anId. #[ 0 0 0 0 0 0 0 0 ] copy at: 8 put: aNumber; yourself })
		width: 16) , aByteArray
]

{ #category : #helpers }
SoilLateKeyTest >> newId [
	^ SoilObjectId segment: 1 index: 0
]

{ #category : #tests }
SoilLateKeyTest >> testALateKeyIsEqualToAKeyOfTheSameIdAndBytesAndToNoOtherKey [
	| id key |
	id := self newId.
	key := self keyOf: id field: 7 primary: #[ 1 2 3 4 5 6 7 8 ].
	self assert: key equals: (self keyOf: id field: 7 primary: #[ 1 2 3 4 5 6 7 8 ]).
	self assert: key hash equals: (self keyOf: id field: 7 primary: #[ 1 2 3 4 5 6 7 8 ]) hash.
	self deny: key = (self keyOf: id field: 8 primary: #[ 1 2 3 4 5 6 7 8 ]).
	self deny: key = (self keyOf: id field: 7 primary: #[ 1 2 3 4 5 6 7 9 ]).
	"another new object is another key, though it has the same bytes"
	self deny: key = (self keyOf: self newId field: 7 primary: #[ 1 2 3 4 5 6 7 8 ])
]

{ #category : #tests }
SoilLateKeyTest >> testALateKeyIsItsOwnIndexKeyUntilTheIdIsSetAndTheNumberOfItsBytesAfter [
	| id key |
	id := self newId.
	key := self keyOf: id field: 7 primary: #[ 1 2 3 4 5 6 7 8 ].
	self assert: (key asIndexKeyOfSize: 24) == key.
	self assert: key value == key.
	self should: [ key asByteArray ] raise: SoilUnsupportedError.
	id index: 5.
	self assert: key isResolved.
	self assert: (key asIndexKeyOfSize: 24) equals: #[ 0 1 0 0 0 0 0 5 0 0 0 0 0 0 0 7 1 2 3 4 5 6 7 8 ] asInteger.
	self assert: key value equals: (key asIndexKeyOfSize: 24).
	self assert: key asByteArray equals: #[ 0 1 0 0 0 0 0 5 0 0 0 0 0 0 0 7 1 2 3 4 5 6 7 8 ]
]

{ #category : #tests }
SoilLateKeyTest >> testALateKeyIsLargerThanEveryNumberNoMatterTheSide [
	| key |
	key := self keyOf: self newId field: 7 primary: #[ 1 2 3 4 5 6 7 8 ].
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
	| id key other hash |
	id := self newId.
	key := self keyOf: id field: 7 primary: #[ 1 2 3 4 5 6 7 8 ].
	other := self keyOf: self newId field: 7 primary: #[ 1 2 3 4 5 6 7 8 ].
	hash := key hash.
	self assert: (key compareTo: other) < 0.
	id index: 5.
	self assert: key hash equals: hash.
	self assert: (key compareTo: other) < 0.
	self assert: key > 16rFFFFFFFF
]

{ #category : #tests }
SoilLateKeyTest >> testLateKeysOfOneNewObjectStandTogetherInTheOrderOfTheirBytes [
	| a b keys |
	a := self newId.
	b := self newId.
	keys := {
		self keyOf: a field: 9 primary: #[ 0 0 0 0 0 0 0 1 ].
		self keyOf: b field: 1 primary: #[ 0 0 0 0 0 0 0 1 ].
		self keyOf: a field: 7 primary: #[ 0 0 0 0 0 0 0 2 ].
		self keyOf: a field: 7 primary: #[ 0 0 0 0 0 0 0 1 ] }.
	keys := keys asSortedCollection: [ :x :y | (x compareTo: y) <= 0 ].
	self
		assert: (keys collect: [ :each | each rest ]) asArray
		equals: { #[ 0 0 0 0 0 0 0 7 0 0 0 0 0 0 0 1 ]. #[ 0 0 0 0 0 0 0 7 0 0 0 0 0 0 0 2 ]. #[ 0 0 0 0 0 0 0 9 0 0 0 0 0 0 0 1 ]. #[ 0 0 0 0 0 0 0 1 0 0 0 0 0 0 0 1 ] }.
	"the keys of a come first, as a was asked for its rank first"
	self assert: (keys collect: [ :each | each ranks ]) asArray equals: { keys first ranks. keys first ranks. keys first ranks. keys last ranks }.
	self assert: keys first ranks first < keys last ranks first
]

{ #category : #tests }
SoilLateKeyTest >> testTheRankOfAnIdIsTheSameEachTimeAndGrows [
	| a b |
	a := self newId.
	b := self newId.
	self assert: (SoilLateKey rankOf: a) equals: (SoilLateKey rankOf: a).
	self assert: (SoilLateKey rankOf: a) < (SoilLateKey rankOf: b)
]
