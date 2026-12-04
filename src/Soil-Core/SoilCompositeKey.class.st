"
A SoilCompositeKey is the attribute of a derived index that is put together from several parts, each a SoilObjectId or a byte
array: the object id of another object and the id of a field, for instance. The key of the index entry holds the bytes of
the parts one after the other, left aligned in the attribute like a byte array, see SoilKeyEncoding.

A part can be the object id of an object that is new in the transaction. Such an id has no index until the transaction
commits, and every new object has the same one. The derived index stands in for it with a number of the transaction until
then and makes the key again when the transaction commits, see SoilLateKey.

Two composite keys are equal when their parts are, as SoilObjectId compares them: an id that has no index yet is equal to
itself only.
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
	"the bytes of the parts one after the other. An object id that has no index yet has no bytes"
	^ ByteArray streamContents: [ :stream |
		parts do: [ :each |
			(each isKindOf: SoilObjectId)
				ifTrue: [
					each isInitialized ifFalse: [
						^ SoilUnsupportedError signal: each printString , ' has no index yet, the object is not committed' ].
					stream nextPutAll: each asByteArray ]
				ifFalse: [ stream nextPutAll: each ] ] ]
]

{ #category : #accessing }
SoilCompositeKey >> collectParts: aBlock [
	"a composite key of what aBlock answers for each part"
	^ self class parts: (parts collect: aBlock)
]

{ #category : #testing }
SoilCompositeKey >> hasUninitializedIds [
	"whether a part is an object id that has no index yet"
	^ parts anySatisfy: [ :each | (each isKindOf: SoilObjectId) and: [ each isInitialized not ] ]
]

{ #category : #comparing }
SoilCompositeKey >> hash [
	^ parts hash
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
		((each isKindOf: SoilObjectId) or: [ each class == ByteArray ]) ifFalse: [
			^ SoilUnsupportedError signal:
				each printString , ' cannot be a part of a composite key, only object ids and byte arrays can be' ] ].
	parts := aCollection asArray
]
