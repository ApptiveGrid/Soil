"
A SoilCompositeKey is the attribute of a derived index that is put together from several parts: the id of another object and the
id of a field, for instance. The key of the index entry holds the bytes of the parts one after the other, left aligned in the
attribute like a byte array, see SoilKeyEncoding.

A part is a byte array, the id of an object that is stored, or a SoilNewObjectKeyPart. SoilTransaction>>#keyPartOf: answers the
second or the third for an object, whichever it is. The id of an object that is new in the transaction has no index yet and no
bytes: a raw SoilObjectId of it is no part, the composite key refuses it. A key with a SoilNewObjectKeyPart has no bytes until the
transaction commits: the encoding makes a SoilLateKey of it, see SoilKeyEncoding>>#encode:width:.

Two composite keys are equal when their parts are, as SoilObjectId compares them.
"
Class {
	#name : #SoilCompositeKey,
	#superclass : #Object,
	#instVars : [
		'parts'
	],
	#category : #'Soil-Core-Index-Common'
}

{ #category : #'instance creation' }
SoilCompositeKey class >> parts: aCollection [
	^ self new
		setParts: aCollection;
		yourself
]

{ #category : #comparing }
SoilCompositeKey >> = anObject [
	^ self class == anObject class and: [ parts = anObject parts ]
]

{ #category : #converting }
SoilCompositeKey >> asByteArray [
	"the bytes of the parts one after the other. A part that is a new object has no bytes yet"
	^ ByteArray streamContents: [ :stream |
		parts do: [ :each | stream nextPutAll: each keyBytes ] ]
]

{ #category : #testing }
SoilCompositeKey >> hasKeyBytes [
	^ parts allSatisfy: [ :each | each hasKeyBytes ]
]

{ #category : #comparing }
SoilCompositeKey >> hash [
	^ parts hash
]

{ #category : #accessing }
SoilCompositeKey >> keyByteSize [
	"the number of bytes of the parts together, also of those that have none yet"
	^ parts inject: 0 into: [ :sum :each | sum + each keyByteSize ]
]

{ #category : #accessing }
SoilCompositeKey >> parts [
	^ parts
]

{ #category : #printing }
SoilCompositeKey >> printOn: aStream [
	super printOn: aStream.
	aStream << ' ' << parts asArray printString
]

{ #category : #initialization }
SoilCompositeKey >> setParts: aCollection [
	aCollection do: [ :each |
		each isSoilKeyPart ifFalse: [
			^ SoilUnsupportedError signal: (each isObjectId
				ifTrue: [
					each printString , ' has no index yet and no temporary number. Ask the transaction for the part of the object,'
					, ' SoilTransaction>>#keyPartOf:' ]
				ifFalse: [
					each printString , ' cannot be a part of a composite key, only a byte array and what'
					, ' SoilTransaction>>#keyPartOf: answers can be' ]) ] ].
	parts := aCollection asArray
]
