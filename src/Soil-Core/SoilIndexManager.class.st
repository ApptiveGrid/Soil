Class {
	#name : #SoilIndexManager,
	#superclass : #Object,
	#instVars : [
		'segment',
		'indexes',
		'semaphore'
	],
	#category : #'Soil-Core-Model'
}

{ #category : #accessing }
SoilIndexManager class >> indexClassFromFile: aFileReference [ 
	| stream pageCode |
	stream := aFileReference binaryReadStream.
	pageCode := stream next.
	stream close.
	^ self indexClassWithPageCode: pageCode
]

{ #category : #accessing }
SoilIndexManager class >> indexClassWithPageCode: anInteger [
	"the header page of an index says which kind of index it is"
	^ ({ SoilSkipListHeaderPage . SoilBTreeHeaderPage } detect: [ :each | each pageCode == anInteger ]) indexClass
]

{ #category : #visiting }
SoilIndexManager >> acceptSoil: aSoilVisitor [ 
	^ aSoilVisitor visitIndexManager: self 
]

{ #category : #accessing }
SoilIndexManager >> at: indexId [ 
	^ self 
		at: indexId 
		ifAbsent: [ SoilIndexNotFound signal: 'index with id ', indexId asString, ' not found' ]
]

{ #category : #accessing }
SoilIndexManager >> at: indexId ifAbsent: aBlock [ 
	^ semaphore critical: [  
		indexes 
			at: indexId 
			ifAbsentPut: [ 
				self 
					loadIndexWithId: indexId 
					ifNone: aBlock  ] ]
		
]

{ #category : #accessing }
SoilIndexManager >> at: indexId put: aSoilIndex [
	"registered under an id, the index knows it, see #loadIndexWithId:ifNone:"
	^ semaphore critical: [  
		indexes 
			at: indexId
			put: (aSoilIndex thePersistentInstance
				id: indexId;
				yourself) ]
]

{ #category : #'open/close' }
SoilIndexManager >> close [
	"empty the register first: an index that will not close is still gone from here,
	otherwise a failed close leaves the rest of them registered as if they were open"

	| open |
	semaphore critical: [
		open := indexes values.
		indexes keys copy do: [ :id | indexes removeKey: id ] ].
	Soil closeAll: open
]

{ #category : #api }
SoilIndexManager >> createIndexWithId: indexId class: aClass [ 
	"the new index is open when it is handed out, so it is registered like every other
	open one. Without that nobody holds it: #close does not know it, and the next #at:
	for the same id opens the same file a second time. On POSIX that was a leaked handle
	and a second page cache on one file; on Windows an open file cannot be deleted, which
	is where a graph import of an index left the database undeletable."
	^ self
		at: indexId
		put: (aClass new
			path: (self pathFor: indexId);
			segment: segment;
			initializeFilesystem;
			initializeHeaderPage)
]

{ #category : #accessing }
SoilIndexManager >> dirtyIndexes [
	^ indexes select: [ :each | each hasDirtyPages ]
]

{ #category : #accessing }
SoilIndexManager >> flush [
	self dirtyIndexes copy do: [ :index | 
		index cleanUpToVersion: (self soil transactionManager smallestReadVersion) ]
]

{ #category : #flushing }
SoilIndexManager >> flushIndexes [
	indexes do: #flushCachedPages
]

{ #category : #testing }
SoilIndexManager >> hasIndexId: aString [ 
	^ (self pathFor: aString) exists
]

{ #category : #accessing }
SoilIndexManager >> indexes [

	^ indexes
]

{ #category : #initialization }
SoilIndexManager >> initialize [ 
	super initialize.
	indexes := Dictionary new.
	semaphore := Semaphore forMutualExclusion
]

{ #category : #initialization }
SoilIndexManager >> initializeFilesystem [
	self path ensureCreateDirectory 
]

{ #category : #api }
SoilIndexManager >> loadIndexWithId: indexId ifNone: aBlock [
	"the index knows the id it is loaded under. A restoring iterator finds the journal
	entries of its index by that id, and without it an iterator on the index as the
	manager hands it out answered every entry as it is now, whatever its readVersion"
	| path |
	path := self path / indexId , #index.
	^ path exists
		ifTrue: [ 
			(self class indexClassFromFile: path) new 
				path: path;
				segment: segment;
				id: indexId;
				yourself ]
		ifFalse: [ aBlock value ]
]

{ #category : #'open/close' }
SoilIndexManager >> open [
	
]

{ #category : #accessing }
SoilIndexManager >> path [ 
	^ segment path / #indexes
]

{ #category : #accessing }
SoilIndexManager >> pathFor: indexId [ 
	^ self path / indexId , #index
]

{ #category : #accessing }
SoilIndexManager >> removeIndexWithId: indexId [ 
	^ semaphore critical: [  
		(indexes 
			removeKey: indexId
			ifAbsent: [  ]) close ]
]

{ #category : #accessing }
SoilIndexManager >> segment [
	^ segment
]

{ #category : #accessing }
SoilIndexManager >> segment: aSOObjectSegment [ 
	segment := aSOObjectSegment 
]

{ #category : #accessing }
SoilIndexManager >> soil [ 
	^ segment soil 
]

{ #category : #writing }
SoilIndexManager >> writeContentsToDisk [
	segment soil setup isFsyncEnabled ifTrue: [  
		self indexes do: [ :each | each writeContentsToDisk ] ]
]
