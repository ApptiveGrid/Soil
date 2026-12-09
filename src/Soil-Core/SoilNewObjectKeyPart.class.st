"
A SoilNewObjectKeyPart is what goes into a key for an object that is new in a transaction: its object id, which has no index yet, and
the temporary number the transaction gave it, see SoilTransaction>>#keyPartOf:. The index of an object id is given when the
transaction commits, so until then the part has no bytes, and a key that holds it is a SoilLateKey that orders by the number.
Once the id is set the part has the bytes of the id like any stored object, and keeps its number only for the keys that were
made before.

A part is equal to another when they are for the same id. The id itself is not asked: it compares by its index, which it does
not have, and its hash changes when the index is set.

A part answers what every part of a SoilCompositeKey answers: #isSoilKeyPart, #hasKeyBytes, #keyBytes and #keyByteSize, as a
byte array and a SoilObjectId do. #keyNumber is asked only of a part that has no bytes.
"
Class {
	#name : #SoilNewObjectKeyPart,
	#superclass : #Object,
	#instVars : [
		'objectId',
		'number'
	],
	#category : #'Soil-Core-Index-Common'
}

{ #category : #'instance creation' }
SoilNewObjectKeyPart class >> objectId: anObjectId number: anInteger [
	^ self new
		setObjectId: anObjectId number: anInteger;
		yourself
]

{ #category : #comparing }
SoilNewObjectKeyPart >> = anObject [
	^ self class == anObject class and: [ objectId == anObject objectId ]
]

{ #category : #testing }
SoilNewObjectKeyPart >> hasKeyBytes [
	"the bytes are there when the transaction has committed and the id has its index"
	^ objectId isInitialized
]

{ #category : #comparing }
SoilNewObjectKeyPart >> hash [
	^ objectId identityHash
]

{ #category : #testing }
SoilNewObjectKeyPart >> isSoilKeyPart [
	^ true
]

{ #category : #accessing }
SoilNewObjectKeyPart >> keyByteSize [
	^ 8
]

{ #category : #accessing }
SoilNewObjectKeyPart >> keyBytes [
	^ objectId isInitialized
		ifTrue: [ objectId asByteArray ]
		ifFalse: [ SoilUnsupportedError signal: objectId printString , ' has no index yet, the object is not committed' ]
]

{ #category : #accessing }
SoilNewObjectKeyPart >> keyNumber [
	"the number that stands for the id in the order of the keys while it has no bytes"
	^ number
]

{ #category : #accessing }
SoilNewObjectKeyPart >> number [
	^ number
]

{ #category : #accessing }
SoilNewObjectKeyPart >> objectId [
	^ objectId
]

{ #category : #printing }
SoilNewObjectKeyPart >> printOn: aStream [
	super printOn: aStream.
	aStream << ' ' << number printString << ' ' << objectId printString
]

{ #category : #initialization }
SoilNewObjectKeyPart >> setObjectId: anObjectId number: anInteger [
	objectId := anObjectId.
	number := anInteger
]
