"
I am signalled by an observer of a transaction in #aboutToCommit: when the commit must not go through (see SoilTransaction>>addObserver:). The commit stops before it has done anything: nothing is written, the transaction is not aborted, and the observers after the one that refused are not told. The caller gets me as it gets any failed commit, and can abort the transaction or try again.

Signalled in #committed: or #aborted: I am too late: there I am only said, like any error of an observer. #cause is the error that made the observer refuse, if there was one.
"
Class {
	#name : #SoilCommitRefused,
	#superclass : #SoilCommitError,
	#instVars : [
		'cause'
	],
	#category : #'Soil-Core-Error'
}

{ #category : #accessing }
SoilCommitRefused >> cause [
	^ cause
]

{ #category : #accessing }
SoilCommitRefused >> cause: anError [
	cause := anError
]
