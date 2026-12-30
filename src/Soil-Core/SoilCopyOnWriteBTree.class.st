Class {
	#name : #SoilCopyOnWriteBTree,
	#superclass : #SoilBasicBTree,
	#instVars : [
		'wrapped'
	],
	#category : #'Soil-Core-Index-BTree'
}

{ #category : #testing }
SoilCopyOnWriteBTree >> isPresentOnDisk [
	^ wrapped isPresentOnDisk
]

{ #category : #accessing }
SoilCopyOnWriteBTree >> persistentIndex [
	^ wrapped persistentIndex 
]

{ #category : #committing }
SoilCopyOnWriteBTree >> publishPages [
	"put the pages I changed in place of the ones of the wrapped index. From then on
	they are its pages, so I must not be used again"
	wrapped store replacePages: dirtyPages values
]

{ #category : #converting }
SoilCopyOnWriteBTree >> thePersistentInstance [
	^ wrapped
]

{ #category : #accessing }
SoilCopyOnWriteBTree >> wrapped [

	^ wrapped
]

{ #category : #accessing }
SoilCopyOnWriteBTree >> wrapped: anObject [

	wrapped := anObject.
	self store: wrapped store asCopyOnWriteStore 
]
