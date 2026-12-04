"
An element for the tests of the keys of a derived index that contain the id of another object: an item that refers to
other items. #targetKeys are the keys of its entries in an index with several keys, one SoilCompositeKey for each target:
the object id of the target and the field it is referred by. An item that is new in a transaction has to be told the
transaction to find the id of a target that is new, as the cell of an entity does: #current:, which the test sets
for the transaction it works in. A target that has been read is a proxy, which knows its id.
"
Class {
	#name : #SoilReferencingItem,
	#superclass : #Object,
	#instVars : [
		'id',
		'targets',
		'rawIds'
	],
	#classInstVars : [
		'current'
	],
	#category : #'Soil-Core-Tests'
}

{ #category : #accessing }
SoilReferencingItem class >> current [
	"the transaction the items look their new targets up in"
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
SoilReferencingItem >> firstTargetId [
	"the id of the first target, for an index that holds one value for an element"
	^ targets isEmpty
		ifTrue: [ SoilObjectId root ]
		ifFalse: [ self objectIdOf: targets first ]
]

{ #category : #accessing }
SoilReferencingItem >> id [
	^ id
]

{ #category : #accessing }
SoilReferencingItem >> id: aString [
	id := aString
]

{ #category : #private }
SoilReferencingItem >> objectIdOf: aTarget [
	aTarget isSoilProxy ifTrue: [ ^ aTarget objectId ].
	^ self class current objectIndex
		at: aTarget
		ifPresent: [ :record | record objectId ]
		ifAbsent: [ self error: 'the target is not in the transaction' ]
]

{ #category : #accessing }
SoilReferencingItem >> rawIds [
	^ rawIds ifNil: [ #() ]
]

{ #category : #accessing }
SoilReferencingItem >> rawIds: someObjectIds [
	"object ids that are keys of their own, whatever object they belong to"
	rawIds := someObjectIds
]

{ #category : #accessing }
SoilReferencingItem >> targetKeys [
	^ (targets collect: [ :each | SoilCompositeKey parts: { self objectIdOf: each. self field } ]) ,
		(self rawIds collect: [ :each | SoilCompositeKey parts: { each. self field } ])
]

{ #category : #accessing }
SoilReferencingItem >> targets [
	^ targets
]

{ #category : #accessing }
SoilReferencingItem >> targets: someTargets [
	targets := someTargets asOrderedCollection
]
