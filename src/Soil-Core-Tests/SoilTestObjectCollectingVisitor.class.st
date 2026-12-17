"
I collect what a SoilObjectVisitor hands to #processObject:, and count the transaction journals I am shown, for SoilObjectVisitorTest.
"
Class {
	#name : #SoilTestObjectCollectingVisitor,
	#superclass : #SoilObjectVisitor,
	#instVars : [
		'objects',
		'visitedTransactionJournals'
	],
	#category : #'Soil-Core-Tests-TestData'
}

{ #category : #initialization }
SoilTestObjectCollectingVisitor >> initialize [
	super initialize.
	objects := OrderedCollection new.
	visitedTransactionJournals := 0
]

{ #category : #accessing }
SoilTestObjectCollectingVisitor >> objectsOfClass: aClass [
	^ objects select: [ :each | each class == aClass ]
]

{ #category : #processing }
SoilTestObjectCollectingVisitor >> processObject: anObject [
	objects add: anObject
]

{ #category : #visiting }
SoilTestObjectCollectingVisitor >> visitTransactionJournal: aSoilTransactionJournal [
	visitedTransactionJournals := visitedTransactionJournals + 1.
	^ super visitTransactionJournal: aSoilTransactionJournal
]

{ #category : #accessing }
SoilTestObjectCollectingVisitor >> visitedTransactionJournals [
	^ visitedTransactionJournals
]
