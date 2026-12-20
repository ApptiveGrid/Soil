Class {
	#name : #SoilWriteOnReadOnlyTransaction,
	#superclass : #SoilCommitError,
	#instVars : [
		'object'
	],
	#category : #'Soil-Core-Error'
}

{ #category : #accessing }
SoilWriteOnReadOnlyTransaction >> messageText [ 
	^'attempt to write on ', object asString, ' while in a read-only transaction'
]

{ #category : #accessing }
SoilWriteOnReadOnlyTransaction >> object [

	^ object
]

{ #category : #accessing }
SoilWriteOnReadOnlyTransaction >> object: anObject [

	object := anObject
]
