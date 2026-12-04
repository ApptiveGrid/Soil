"
A SoilDeferredKey is the key of an entry of a derived index whose attribute holds the object id of an object that is
new in the transaction. Such an id has no index until the transaction commits, so the key has no bytes yet: it holds what
the bytes are made of, the attribute and the primary key, and makes them when the ids are set, see #resolve.

The entry of a deferred key is not written to the index and not to the journal before that. The index holds it back
under the key itself, see SoilDerivedIndex>>#holdBack:objectId:, the transaction asks it to write it when it builds
its journal, see SoilTransaction>>#flushDeferredKeys, and a later removal of the same entry in the transaction takes
it back. A deferred key never goes into the skip list or the journal, only its bytes do.

Two deferred keys are equal when they are keys of the same index and their attributes and primary keys are, as
SoilObjectId compares them: an id that has no index yet is equal to itself only, so two new objects are two keys. The
hash of such an id changes when the transaction sets it, so a deferred key makes its own hash when it is made and keeps
it: it can be kept in a hashed collection that outlives the setting of the ids, as the one of the index and the
record of the written keys of a collection.
"
Class {
	#name : #SoilDeferredKey,
	#superclass : #Object,
	#instVars : [
		'index',
		'attribute',
		'primaryKey',
		'hashValue'
	],
	#category : #'Soil-Core-Index-Common'
}

{ #category : #'instance creation' }
SoilDeferredKey class >> index: aDerivedIndex attribute: aValue primaryKey: aByteArray [
	^ self new
		setIndex: aDerivedIndex attribute: aValue primaryKey: aByteArray;
		yourself
]

{ #category : #comparing }
SoilDeferredKey >> = anObject [
	^ self class == anObject class
		and: [ index id = anObject index id
			and: [ attribute = anObject attribute and: [ primaryKey = anObject primaryKey ] ] ]
]

{ #category : #converting }
SoilDeferredKey >> asByteArrayOfSize: anInteger [
	"for the error of a key that is not there: the bytes if the ids are set, else zeros, as the key has none yet"
	^ [ self resolve ]
		on: SoilUnsupportedError
		do: [ :error | ByteArray new: anInteger ]
]

{ #category : #accessing }
SoilDeferredKey >> attribute [
	^ attribute
]

{ #category : #comparing }
SoilDeferredKey >> hash [
	^ hashValue
]

{ #category : #accessing }
SoilDeferredKey >> index [
	^ index
]

{ #category : #accessing }
SoilDeferredKey >> primaryKey [
	^ primaryKey
]

{ #category : #printing }
SoilDeferredKey >> printOn: aStream [
	super printOn: aStream.
	aStream << ' on #' << index selector asString << ' ' << attribute printString
]

{ #category : #converting }
SoilDeferredKey >> resolve [
	"the key as the index holds it, a ByteArray of the whole key size, once the ids are set. An id
	that is not set by then is an error: the object was not committed"
	^ index encodedKeyForValue: attribute primaryKey: primaryKey
]

{ #category : #initialization }
SoilDeferredKey >> setIndex: aDerivedIndex attribute: aValue primaryKey: aByteArray [
	index := aDerivedIndex.
	attribute := aValue.
	primaryKey := aByteArray.
	hashValue := aValue hash bitXor: aByteArray hash
]
