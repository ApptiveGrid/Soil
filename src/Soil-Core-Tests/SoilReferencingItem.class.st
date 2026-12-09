"
An element for the tests of the keys of a derived index that contain the id of another object: an item that refers to
other items. #targetKeys are the keys of its entries in an index with several keys, one SoilCompositeKey for each target:
the part of the target, see SoilTransaction>>#keyPartOf:, and the field it is referred by. An item that is new in a transaction
has to be told the transaction to ask for the part of a target, as the cell of an entity does: #current:, which the test sets
for the transaction it works in.
"
Class {
	#name : #SoilReferencingItem,
	#superclass : #Object,
	#instVars : [
		'id',
		'targets'
	],
	#classInstVars : [
		'current'
	],
	#category : #'Soil-Core-Tests'
}

{ #category : #accessing }
SoilReferencingItem class >> current [
	"the transaction the items ask for the part of their targets"
	^ current
]

{ #category : #accessing }
SoilReferencingItem class >> current: aTransaction [
	current := aTransaction
]

{ #category : #'instance creation' }
SoilReferencingItem class >> id: anId [
	^ self id: anId targets: #()
]

{ #category : #'instance creation' }
SoilReferencingItem class >> id: anId targets: someTargets [
	^ self new
		id: anId;
		targets: someTargets;
		yourself
]

{ #category : #accessing }
SoilReferencingItem >> field [
	^ #[0 0 0 0 0 0 0 7]
]

{ #category : #accessing }
SoilReferencingItem >> id [
	^ id
]

{ #category : #accessing }
SoilReferencingItem >> id: aString [
	id := aString
]

{ #category : #accessing }
SoilReferencingItem >> targetKeys [
	^ targets collect: [ :each | SoilCompositeKey parts: { self class current keyPartOf: each. self field } ]
]

{ #category : #accessing }
SoilReferencingItem >> targets [
	^ targets
]

{ #category : #accessing }
SoilReferencingItem >> targets: someTargets [
	targets := someTargets asOrderedCollection
]
