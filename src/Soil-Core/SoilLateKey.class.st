"
A SoilLateKey is the key of an index entry that contains the object id of an object that is new in the transaction. The id
has no index until the transaction commits, so the bytes of the key are not known before. A SoilDerivedIndex makes the key
for a SoilCompositeKey or a SoilObjectId as attribute with a number of the transaction in the place of such an id, see
SoilTransaction>>#provisionalObjectIdFor:, and writes the entry into its page with that key. The journal entries of the
transaction, the add and the removal of the key, hold this late key instead of a number: asked for its #value before the
commit it answers the number of the provisional key, which is what the page holds. At the beginning of
SoilTransaction>>#buildJournal, when the ids of all new objects are set, the entries make it final with #resolve, and
nothing but numbers is left in the journal after that.

An id that still has no index when the transaction commits belongs to an object that this commit does not write. The key
cannot be made then and the commit fails with a SoilUnsupportedError before anything is written.
"
Class {
	#name : #SoilLateKey,
	#superclass : #Object,
	#instVars : [
		'derivedIndex',
		'provisional',
		'attribute',
		'primaryKey'
	],
	#category : #'Soil-Core-Index-Common'
}

{ #category : #'instance creation' }
SoilLateKey class >> index: aDerivedIndex provisional: aNumber attribute: aValue primaryKey: aByteArray [
	^ self new
		setIndex: aDerivedIndex provisional: aNumber attribute: aValue primaryKey: aByteArray;
		yourself
]

{ #category : #testing }
SoilLateKey >> isResolvable [
	"whether the ids the key contains have their index now"
	^ (attribute isKindOf: SoilCompositeKey)
		ifTrue: [ attribute hasUninitializedIds not ]
		ifFalse: [ attribute isInitialized ]
]

{ #category : #printing }
SoilLateKey >> printOn: aStream [
	super printOn: aStream.
	aStream << ' ' << attribute printString
]

{ #category : #accessing }
SoilLateKey >> provisional [
	"the number the key has in the page of the transaction, as long as the ids are not set"
	^ provisional
]

{ #category : #resolving }
SoilLateKey >> resolve [
	"the final key: the number of the key with the ids as they are now"
	^ derivedIndex indexKey: (derivedIndex finalKeyFor: attribute primaryKey: primaryKey)
]

{ #category : #initialization }
SoilLateKey >> setIndex: aDerivedIndex provisional: aNumber attribute: aValue primaryKey: aByteArray [
	derivedIndex := aDerivedIndex.
	provisional := aNumber.
	attribute := aValue.
	primaryKey := aByteArray
]

{ #category : #evaluating }
SoilLateKey >> value [
	"the key as it is known now: the final one when the ids are set, the provisional one before"
	^ self isResolvable
		ifTrue: [ self resolve ]
		ifFalse: [ provisional ]
]
