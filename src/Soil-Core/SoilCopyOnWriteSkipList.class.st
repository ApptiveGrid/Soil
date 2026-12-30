Class {
	#name : #SoilCopyOnWriteSkipList,
	#superclass : #SoilBasicSkipList,
	#instVars : [
		'wrapped'
	],
	#category : #'Soil-Core-Index-SkipList'
}

{ #category : #testing }
SoilCopyOnWriteSkipList >> isPresentOnDisk [
	^ wrapped isPresentOnDisk
]

{ #category : #accessing }
SoilCopyOnWriteSkipList >> persistentIndex [
	^ wrapped persistentIndex 
]

{ #category : #committing }
SoilCopyOnWriteSkipList >> publishPages [
	"put the pages I changed in place of the ones of the wrapped index. From then on
	they are its pages, so I must not be used again"
	wrapped store replacePages: dirtyPages values
]

{ #category : #converting }
SoilCopyOnWriteSkipList >> thePersistentInstance [
	^ wrapped
]

{ #category : #converting }
SoilCopyOnWriteSkipList >> wrapped [
	^ wrapped
]

{ #category : #accessing }
SoilCopyOnWriteSkipList >> wrapped: anObject [

	wrapped := anObject.
	self store: wrapped store asCopyOnWriteStore 
]
