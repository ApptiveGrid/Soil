"
I am signalled when a read-only transaction is asked to write.

#makeRoot: with a new object always signals me. When an object is marked as dirty, or was changed at commit, it depends on the SoilReadOnlyStrategy: by default it ignores that, with #errorOnWriteAttempts it signals me.

#object is the object that was to be written.
"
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
