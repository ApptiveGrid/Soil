Class {
	#name : #SoilCopyOnWriteBTree,
	#superclass : #SoilBasicBTree,
	#instVars : [
		'wrapped'
	],
	#category : #'Soil-Core-Index-BTree'
}

{ #category : #adding }
SoilCopyOnWriteBTree >> addDirtyPage: aPage [ 
]

{ #category : #'instance creation' }
SoilCopyOnWriteBTree >> allocatePage [
	^ wrapped allocatePage 
]

{ #category : #testing }
SoilCopyOnWriteBTree >> isPresentOnDisk [
	^ wrapped isPresentOnDisk
]

{ #category : #'instance creation' }
SoilCopyOnWriteBTree >> newPage [ 
	^ wrapped allocatePage
]

{ #category : #'instance creation' }
SoilCopyOnWriteBTree >> nextPageOffset [
	"Index pages must draw their offsets from the same counter as data
	pages, which are allocated in the wrapped index"

	^ wrapped nextPageOffset
]

{ #category : #accessing }
SoilCopyOnWriteBTree >> persistentIndex [
	^ wrapped persistentIndex 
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
