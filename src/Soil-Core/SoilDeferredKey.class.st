"
A SoilDeferredKey is the key of an entry of a derived index whose attribute holds the object id of an object that is
new in the transaction. Such an id has no index until the transaction commits, so the key has no bytes yet: it holds what
the bytes are made of, the attribute and the primary key, and makes them when the ids are set, see #resolve.

The entry of a deferred key is not written to the index and not to the journal before that. The collection hands it to
the transaction, which writes it when it builds its journal, see SoilTransaction>>#flushDeferredKeys, and a later removal
of the same entry in the transaction takes it back. A deferred key never goes into the index or the journal: the index
refuses it, see SoilDerivedIndex>>#addKey:objectId:.

Two deferred keys are equal when they are keys of the same index and their attributes and primary keys are, as
SoilObjectId compares them: an id that has no index yet is equal to itself only, so two new objects are two keys. The
hash of such an id changes when the transaction sets it, so no deferred key is kept in a hashed collection that
outlives that.
"
Class {
	#name : #SoilDeferredKey,
	#superclass : #Object,
	#instVars : [
		'index',
		'attribute',
		'primaryKey'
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

{ #category : #accessing }
SoilDeferredKey >> attribute [
	^ attribute
]

{ #category : #comparing }
SoilDeferredKey >> hash [
	^ attribute hash bitXor: primaryKey hash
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
	primaryKey := aByteArray
]
