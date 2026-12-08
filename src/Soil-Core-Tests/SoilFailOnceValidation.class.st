"
A commit validation for tests of what a transaction does after a failed commit: it fails the first time it runs and passes
from then on, as a check does whose reason is gone when the caller tries again. See SoilTransaction>>#addCommitValidation:.
"
Class {
	#name : #SoilFailOnceValidation,
	#superclass : #Object,
	#instVars : [
		'failed'
	],
	#category : #'Soil-Core-Tests-Transaction'
}

{ #category : #initialization }
SoilFailOnceValidation >> initialize [
	super initialize.
	failed := false
]

{ #category : #validating }
SoilFailOnceValidation >> validateIn: aTransaction [
	failed ifTrue: [ ^ self ].
	failed := true.
	SoilIndexHasConcurrentChange new indexId: 'probe'; signal
]
