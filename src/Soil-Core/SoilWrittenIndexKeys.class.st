"
A SoilWrittenIndexKeys is what a SoilIndexedCollection remembers of the keys it wrote in one transaction: for
every index and every element a SoilWrittenElementKeys, the keys added and the keys taken out. #update: asks it for
the keys an index holds an element under, which it used to find by searching the journal of the transaction
backwards for the last add. The search grows with the journal, a transaction that changes many keys spent its time
in it; the written keys answer from a dictionary.

An element has several keys in an index that is multi key, and one in any other. Once the collection has
written an element it says which keys the index holds it under, see #at:objectId:put:, and the next change finds
them without reading the committed version of the element. Entries that a journal holds when the written keys
are made, see SoilIndexedCollection>>#newWrittenKeysFor:, are only added and removed keys: the keys the index held
before are asked for when they are needed.

An element is told apart by its object id. An element that is new has no object id yet, and every new
object has the same: SoilObjectId compares and hashes those by identity, so they are told apart by the instance
the entries were made with, as the journal search did.

The written keys belong to one journal of the transaction, the one it was made for, see
SoilIndexedCollection>>#writtenKeys. It is never stored.
"
Class {
	#name : #SoilWrittenIndexKeys,
	#superclass : #Object,
	#instVars : [
		'journal',
		'keys'
	],
	#category : #'Soil-Core-Index-Common'
}

{ #category : #'instance creation' }
SoilWrittenIndexKeys class >> journal: aTransactionJournal [
	^ self new
		journal: aTransactionJournal;
		yourself
]

{ #category : #accessing }
SoilWrittenIndexKeys >> addKey: aKey at: anIndexId objectId: anObjectId [
	"the entry for aKey was added to the index for the element"
	(self elementKeysAt: anIndexId objectId: anObjectId) addKey: aKey
]

{ #category : #accessing }
SoilWrittenIndexKeys >> at: anIndexId objectId: anObjectId ifAbsent: aBlock [
	"the keys of the entries added to the index for the element, that this transaction did not take out
	again, a Set. The entries of the journal, added up in their order"
	^ (self elementKeysAt: anIndexId objectId: anObjectId ifAbsent: [ ^ aBlock value ]) added
]

{ #category : #accessing }
SoilWrittenIndexKeys >> at: anIndexId objectId: anObjectId put: aCollection [
	"the index holds the element under the keys in aCollection now, whatever it did before"
	(self elementKeysAt: anIndexId objectId: anObjectId) keys: aCollection
]

{ #category : #private }
SoilWrittenIndexKeys >> elementKeysAt: anIndexId objectId: anObjectId [
	^ (keys at: anIndexId ifAbsentPut: [ Dictionary new ])
		at: anObjectId
		ifAbsentPut: [ SoilWrittenElementKeys new ]
]

{ #category : #private }
SoilWrittenIndexKeys >> elementKeysAt: anIndexId objectId: anObjectId ifAbsent: aBlock [
	^ (keys at: anIndexId ifAbsent: [ ^ aBlock value ])
		at: anObjectId
		ifAbsent: aBlock
]

{ #category : #initialization }
SoilWrittenIndexKeys >> initialize [
	super initialize.
	keys := Dictionary new
]

{ #category : #accessing }
SoilWrittenIndexKeys >> journal [
	^ journal
]

{ #category : #accessing }
SoilWrittenIndexKeys >> journal: aTransactionJournal [
	journal := aTransactionJournal
]

{ #category : #accessing }
SoilWrittenIndexKeys >> keysAt: anIndexId objectId: anObjectId resolving: aBlock [
	"all keys the index holds the element under now. When the written keys know nothing of the element
	aBlock answers them, a collection: the keys the committed version of the element is held under. Likewise
	when they know only the entries this transaction added and took out"
	^ (self elementKeysAt: anIndexId objectId: anObjectId ifAbsent: [ ^ aBlock value ])
		keysResolving: aBlock
]

{ #category : #accessing }
SoilWrittenIndexKeys >> removeKey: aKey at: anIndexId objectId: anObjectId [
	"the entry for aKey was taken out of the index for the element"
	(self elementKeysAt: anIndexId objectId: anObjectId) removeKey: aKey
]
