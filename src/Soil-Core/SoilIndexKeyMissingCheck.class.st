"
A SoilIndexKeyMissingCheck is run when a transaction commits that did not find a key in a derived index that is
being built in the background, see SoilIndexedCollection>>#addIndexInBackground:. The transaction wanted to take
the key out, because it changes or removes the element that holds it, and let it be: the build had not put it into the
index yet, as far as the transaction read. If a transaction committed since has put that key into the index, the build
has been there, and the key is stale in the index after this commit. The check fails it with a
SoilIndexHasConcurrentChange; the writer repeats, finds the key and takes it out. A journal that is not there any more is
taken as a change.

Nothing is written for it, the journal keeps its format. Two checks for the same key of the same index are equal.
"
Class {
	#name : #SoilIndexKeyMissingCheck,
	#superclass : #Object,
	#instVars : [
		'indexId',
		'key'
	],
	#category : #'Soil-Core-Index-Common'
}

{ #category : #'instance creation' }
SoilIndexKeyMissingCheck class >> indexId: aString key: anIndexKey [
	"anIndexKey is the key as a journal entry holds it, see SoilDerivedIndex>>#indexKey:"
	^ self new
		setIndexId: aString key: anIndexKey;
		yourself
]

{ #category : #comparing }
SoilIndexKeyMissingCheck >> = anotherCheck [
	^ self class == anotherCheck class and: [ indexId = anotherCheck indexId and: [ key = anotherCheck key ] ]
]

{ #category : #comparing }
SoilIndexKeyMissingCheck >> hash [
	^ indexId hash bitXor: key hash
]

{ #category : #accessing }
SoilIndexKeyMissingCheck >> indexId [
	^ indexId
]

{ #category : #private }
SoilIndexKeyMissingCheck >> isChangeIn: aJournal [
	^ aJournal entries anySatisfy: [ :each |
		(each isKindOf: SoilAddKeyEntry) and: [ each id = indexId and: [ each key = key ] ] ]
]

{ #category : #accessing }
SoilIndexKeyMissingCheck >> key [
	^ key
]

{ #category : #initialization }
SoilIndexKeyMissingCheck >> setIndexId: aString key: anIndexKey [
	indexId := aString.
	key := anIndexKey
]

{ #category : #private }
SoilIndexKeyMissingCheck >> signalChange [
	^ SoilIndexHasConcurrentChange new
		indexId: indexId;
		key: key;
		signal
]

{ #category : #validating }
SoilIndexKeyMissingCheck >> validateIn: aTransaction [
	aTransaction writeVersion - 1 > aTransaction readVersion ifFalse: [ ^ self ].
	aTransaction readVersion + 1 to: aTransaction writeVersion - 1 do: [ :version | | committed |
		committed := aTransaction soil journal
			transactionJournalAt: version
			ifAbsent: [ ^ self signalChange ].
		(self isChangeIn: committed) ifTrue: [ ^ self signalChange ] ]
]
