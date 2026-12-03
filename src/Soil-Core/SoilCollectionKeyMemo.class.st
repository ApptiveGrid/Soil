"
A SoilCollectionKeyMemo is what a SoilIndexedCollection remembers of the keys it added in one transaction: for
every index and every element the key of the last entry the collection added for it. #update: asks it for the
key an index holds an element under, which it used to find by searching the journal of the transaction
backwards for the last add. The search grows with the journal, a transaction that changes many keys spent its time
in it; the memo answers from a dictionary.

An element is told apart by its object id. An element that is new has no object id yet, and every new
object has the same: SoilObjectId compares and hashes those by identity, so they are told apart by the instance
the entries were made with, as the journal search did. A removal is not remembered, as the search did not look at it.

The memo belongs to one journal of the transaction, the one it was made for, see
SoilIndexedCollection>>#keyMemo. It is never stored.
"
Class {
	#name : #SoilCollectionKeyMemo,
	#superclass : #Object,
	#instVars : [
		'journal',
		'keys'
	],
	#category : #'Soil-Core-Index-Common'
}

{ #category : #'instance creation' }
SoilCollectionKeyMemo class >> journal: aTransactionJournal [
	^ self new
		journal: aTransactionJournal;
		yourself
]

{ #category : #accessing }
SoilCollectionKeyMemo >> at: anIndexId objectId: anObjectId ifAbsent: aBlock [
	"the key of the last entry added to the index for the element"
	^ (keys at: anIndexId ifAbsent: [ ^ aBlock value ])
		at: anObjectId
		ifAbsent: aBlock
]

{ #category : #accessing }
SoilCollectionKeyMemo >> at: anIndexId objectId: anObjectId put: aKey [
	(keys at: anIndexId ifAbsentPut: [ Dictionary new ]) at: anObjectId put: aKey
]

{ #category : #initialization }
SoilCollectionKeyMemo >> initialize [
	super initialize.
	keys := Dictionary new
]

{ #category : #accessing }
SoilCollectionKeyMemo >> journal [
	^ journal
]

{ #category : #accessing }
SoilCollectionKeyMemo >> journal: aTransactionJournal [
	journal := aTransactionJournal
]
