Class {
	#name : #SoilBTree,
	#superclass : #SoilBasicBTree,
	#instVars : [
		'path',
		'keySize',
		'valueSize'
	],
	#category : #'Soil-Core-Index-BTree'
}

{ #category : #visiting }
SoilBTree >> acceptSoil: aSoilVisitor [ 
	^ aSoilVisitor visitBTree: self
]

{ #category : #'open/close' }
SoilBTree >> close [ 
	super close.
	keySize := nil
]

{ #category : #deleting }
SoilBTree >> destroy [
	path ensureDelete 
]

{ #category : #initialization }
SoilBTree >> initializeParametersFrom: aSoilBTree [ 
	self 
		keySize: aSoilBTree keySize;
		valueSize: aSoilBTree valueSize
]

{ #category : #testing }
SoilBTree >> isPresentOnDisk [
	^ path notNil
]

{ #category : #accessing }
SoilBTree >> keySize [
	^ keySize ifNil: [
		keySize := super keySize ]
]

{ #category : #accessing }
SoilBTree >> keySize: anInteger [
	super keySize: anInteger.
	keySize := anInteger
]

{ #category : #accessing }
SoilBTree >> path [

	^ path
]

{ #category : #accessing }
SoilBTree >> path: aStringOrFileReference [

	path := aStringOrFileReference asFileReference 
]

{ #category : #converting }
SoilBTree >> thePersistentInstance [
	^ self
]

{ #category : #accessing }
SoilBTree >> valueSize [
	^ valueSize ifNil: [ 
		valueSize := super valueSize ]
]

{ #category : #accessing }
SoilBTree >> valueSize: anInteger [ 
	super valueSize: anInteger.
	valueSize := anInteger
]
