"
I am signalled at commit when another transaction committed a new version of an object after this transaction read it. Writing the object would overwrite that change.

The commit can not succeed. Abort the transaction and do the work again in a new one, which reads the current version.

#objectId is the object that was changed. For a SoilIndexedCollection it can be the collection itself: its indexes were changed, see SoilCollectionRecordCheck.
"
Class {
	#name : #SoilObjectHasConcurrentChange,
	#superclass : #SoilCommitError,
	#instVars : [
		'objectId'
	],
	#category : #'Soil-Core-Error'
}

{ #category : #accessing }
SoilObjectHasConcurrentChange >> messageText [ 
	^ 'object id: ', objectId asString, ' has been changed by another transaction'
]

{ #category : #accessing }
SoilObjectHasConcurrentChange >> objectId [

	^ objectId
]

{ #category : #accessing }
SoilObjectHasConcurrentChange >> objectId: anObject [

	objectId := anObject
]
