"
A SoilWrittenElementKeys is what a SoilWrittenIndexKeys knows of the keys of one element in one index: the
keys this transaction added and has not taken out again, and the keys it took out. They are what the entries of the
journal of the transaction add up to, in their order: an add puts a key into the added keys, a removal of a key that is
there takes it out again, and a removal of any other key is one of the removed keys.

The keys the index holds the element under now are the keys it held at the start of the transaction without
the removed ones, and the added keys. The keys at the start are not known here, #keysResolving: is given a block
that answers them, and keeps the answer: it is asked for once. A caller that knows all keys the index holds the
element under says so with #keys:, nothing is asked for then.
"
Class {
	#name : #SoilWrittenElementKeys,
	#superclass : #Object,
	#instVars : [
		'added',
		'removed',
		'keys'
	],
	#category : #'Soil-Core-Index-Common'
}

{ #category : #adding }
SoilWrittenElementKeys >> addKey: aKey [
	removed remove: aKey ifAbsent: [ ].
	added add: aKey.
	keys ifNotNil: [ keys add: aKey ]
]

{ #category : #accessing }
SoilWrittenElementKeys >> added [
	"the keys added by this transaction and not removed since"
	^ added
]

{ #category : #initialization }
SoilWrittenElementKeys >> initialize [
	super initialize.
	added := Set new.
	removed := Set new
]

{ #category : #accessing }
SoilWrittenElementKeys >> keys: aCollection [
	"all keys the index holds the element under now, as the caller knows them"
	keys := aCollection asSet
]

{ #category : #accessing }
SoilWrittenElementKeys >> keysResolving: aBlock [
	"all keys the index holds the element under now. aBlock answers the keys it held at the start of the
	transaction, a collection, it is only evaluated when the keys are not known yet"
	^ keys ifNil: [
		keys := aBlock value asSet.
		keys removeAll: removed.
		keys addAll: added.
		keys ]
]

{ #category : #accessing }
SoilWrittenElementKeys >> removeKey: aKey [
	(added includes: aKey)
		ifTrue: [ added remove: aKey ]
		ifFalse: [ removed add: aKey ].
	keys ifNotNil: [ keys remove: aKey ifAbsent: [ ] ]
]

{ #category : #accessing }
SoilWrittenElementKeys >> removed [
	"the keys taken out by this transaction that it did not add itself"
	^ removed
]
