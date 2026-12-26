Class {
	#name : #SoilIndexJournalEntry,
	#superclass : #SoilTransactionJournalEntry,
	#instVars : [
		'segment',
		'id'
	],
	#category : #'Soil-Core-Journal'
}

{ #category : #testing }
SoilIndexJournalEntry class >> isAbstract [
	<ignoreForCoverage>
	^ self == SoilIndexJournalEntry
]

{ #category : #accessing }
SoilIndexJournalEntry >> address [
	^ self subclassResponsibility
]

{ #category : #accessing }
SoilIndexJournalEntry >> container [
	^ 'index: ', id asString
]

{ #category : #accessing }
SoilIndexJournalEntry >> id [

	^ id
]

{ #category : #accessing }
SoilIndexJournalEntry >> id: aString [ 
	id := aString
]

{ #category : #accessing }
SoilIndexJournalEntry >> indexIn: soil [
	^ (soil objectRepository segmentAt: self segment) indexAt: id
]

{ #category : #'instance creation' }
SoilIndexJournalEntry >> readFrom: aStream [ 
	| idSize |
	super readFrom: aStream.
	segment := aStream nextLengthEncodedInteger.
	idSize := aStream next.
	id := (aStream next: idSize) asString
]

{ #category : #accessing }
SoilIndexJournalEntry >> segment [

	^ segment value
]

{ #category : #accessing }
SoilIndexJournalEntry >> segment: anInteger [ 
	segment := anInteger
]

{ #category : #writing }
SoilIndexJournalEntry >> writeOn: aStream [ 
	super writeOn: aStream.
	aStream 
		nextPutLengthEncodedInteger: self segment;
		nextPut: id size; 
		nextPutAll: id asByteArray
	
]
