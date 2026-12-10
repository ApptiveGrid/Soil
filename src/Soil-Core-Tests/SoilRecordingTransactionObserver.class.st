"
I write down what a transaction tells its observers, in the order it is told.
Given a block for a message I run it when that message comes, which is how a test
makes an observer write or fail. As the notification handler of a database I
write down the transaction that is said to be aborted.
"
Class {
	#name : #SoilRecordingTransactionObserver,
	#superclass : #SoilNotificationHandler,
	#instVars : [
		'received',
		'transactions',
		'actions'
	],
	#category : #'Soil-Core-Tests-Transaction'
}

{ #category : #observing }
SoilRecordingTransactionObserver >> aborted: aTransaction [
	self record: #aborted: of: aTransaction
]

{ #category : #observing }
SoilRecordingTransactionObserver >> aboutToCommit: aTransaction [
	self record: #aboutToCommit: of: aTransaction
]

{ #category : #observing }
SoilRecordingTransactionObserver >> committed: aTransaction [
	self record: #committed: of: aTransaction
]

{ #category : #initialization }
SoilRecordingTransactionObserver >> initialize [
	super initialize.
	received := OrderedCollection new.
	transactions := OrderedCollection new.
	actions := Dictionary new
]

{ #category : #accessing }
SoilRecordingTransactionObserver >> on: aSelector do: aBlock [
	actions at: aSelector put: aBlock
]

{ #category : #accessing }
SoilRecordingTransactionObserver >> received [
	^ received asArray
]

{ #category : #private }
SoilRecordingTransactionObserver >> record: aSelector of: aTransaction [
	received add: aSelector.
	transactions add: aTransaction.
	(actions at: aSelector ifAbsent: [ ^ self ]) value: aTransaction
]

{ #category : #events }
SoilRecordingTransactionObserver >> transactionAborted: aSoilTransaction [
	self record: #transactionAborted: of: aSoilTransaction
]

{ #category : #accessing }
SoilRecordingTransactionObserver >> transactions [
	^ transactions asArray
]
