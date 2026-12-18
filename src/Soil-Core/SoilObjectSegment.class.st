Class {
	#name : #SoilObjectSegment,
	#superclass : #Object,
	#instVars : [
		'id',
		'objectRepository',
		'indexFile',
		'objectFile',
		'indexManager',
		'path'
	],
	#category : #'Soil-Core-Model'
}

{ #category : #visiting }
SoilObjectSegment >> acceptSoil: aSoilVisitor [ 
	self isMetaSegment ifTrue: [ ^ aSoilVisitor visitMetaSegment: self ].
	self isFirstSegment ifTrue: [ ^ aSoilVisitor visitFirstSegment: self ].
	^ aSoilVisitor visitObjectSegment: self
]

{ #category : #accessing }
SoilObjectSegment >> allRecords [
	^ objectFile allRecords
]

{ #category : #accessing }
SoilObjectSegment >> allVersionsAt: index [ 
	^ self 
		chainFrom: (self at: index) 
		reading: [ :position | objectFile atPosition: position ]
]

{ #category : #converting }
SoilObjectSegment >> asCachedSegment [
	^ (self as: SoilCachedObjectSegment)
		resetCache
]

{ #category : #accessing }
SoilObjectSegment >> at: anInteger [ 
	^ (self basicAt: anInteger) ifNotNil: [ :record | 
		self soil notificationHandler recordRead: record.
		record ]
]

{ #category : #accessing }
SoilObjectSegment >> at: anInteger putBytes: bytes [ 
	| position |
	position := objectFile appendBytes: bytes.
	indexFile 
		at: anInteger 
		putPosition: position.
	^ position
]

{ #category : #accessing }
SoilObjectSegment >> at: index version: version [ 
	| record |
	record := self at: index.
	[ record version <= version ] whileFalse: [ 
		record hasPreviousVersion ifFalse: [ ^ nil ].
		record := objectFile atPosition: record previousVersionPosition ].
	^ record
]

{ #category : #accessing }
SoilObjectSegment >> basicAt: anInteger [ 
	^ self 
		basicAt: anInteger 
		ifAbsent: [  
			SoilIndexOutOfRange signal: 'no entry for object at ', id asString, ':', anInteger asString ].
	
]

{ #category : #accessing }
SoilObjectSegment >> basicAt: anInteger ifAbsent: aBlock [
	| position |
	position := indexFile positionAt: anInteger.
	position == 0 ifTrue: [  ^ aBlock value ].
	^ (objectFile atPosition: position) ifNotNil: [ :record | 
		record objectId: (SoilObjectId segment: id index: anInteger).
		record ]
]

{ #category : #accessing }
SoilObjectSegment >> basicAt: anInteger length:  length [
	| position |
	position := indexFile positionAt: anInteger.
	^ objectFile basicAtPosition: position length: length
]

{ #category : #accessing }
SoilObjectSegment >> basicAt: index version: version [ 
	| record |
	record := self basicAt: index.
	[ record version <= version ] whileFalse: [ 
		record hasPreviousVersion ifFalse: [ ^ nil ].
		record := objectFile atPosition: record previousVersionPosition ].
	^ record
]

{ #category : #accessing }
SoilObjectSegment >> chainFrom: aRecord reading: aBlock [
	"aRecord and every version before it, each read by aBlock from its position.

	A chain that leads back to a position it has already been at is not a long
	history, it is a broken one - and followed to its end it never ends, because the
	zero that stops this loop is never reached. Every version passed on the way is
	kept, so what a damaged chain costs is not a slow backup but the process doing it.

	Guarded here and not in every walker: #basicAt:version: and #at:version: follow
	the same links but stop at the first version they can use, so they only circle
	when asked for a version the cycle does not contain. This one follows the chain to
	its end unconditionally."
	| obj versions objectId positions |
	obj := aRecord.
	versions := OrderedCollection new.
	versions add: obj.
	objectId := obj objectId.
	positions := Set with: obj position.
	[ obj previousVersionPosition == 0 ] whileFalse: [ 
		(positions includes: obj previousVersionPosition) ifTrue: [ 
			SoilDatabaseIsInconsistent signal: 'version chain of ' , objectId printString 
				, ' returns to position ' , obj previousVersionPosition printString ].
		positions add: obj previousVersionPosition.
		obj := aBlock value: obj previousVersionPosition.
		obj objectId: objectId.
		versions add: obj ].
	^ versions
]

{ #category : #'open/close' }
SoilObjectSegment >> close [
	Soil closeAll: { indexFile . objectFile . indexManager }
]

{ #category : #copying }
SoilObjectSegment >> copyVersionChain: aCollectionOfClusterVersions [
	"Copy a version chain (ordered newest->oldest, as allVersionsAt: returns) into this
	segment, rebuilding previousVersionPosition; returns the position of the current
	(newest) version. Unlike SoilObjectRepository>>copyVersionChain: this targets *this*
	segment directly - e.g. a detached makeGCClone the repository cannot route to - and
	does not fire notificationHandler recordWritten: (GC-internal copy)."
	| position |
	position := 0.
	aCollectionOfClusterVersions reverseDo: [ :cluster | | copy |
		copy := cluster copyResetPreviousVersion.
		copy previousVersionPosition: position.
		position := self at: cluster objectId index putBytes: copy serialize ].
	^ position
]

{ #category : #copying }
SoilObjectSegment >> copyVersionChain: aCollectionOfClusterVersions upToReadVersion: aNumberOrNil [
	^ self copyVersionChain: (self keptVersionsOf: aCollectionOfClusterVersions upToReadVersion: aNumberOrNil)
]

{ #category : #accessing }
SoilObjectSegment >> flush [
	self indexManager flush
]

{ #category : #accessing }
SoilObjectSegment >> flushCachedObjectRecords [
	
]

{ #category : #flushing }
SoilObjectSegment >> flushIndexes [
	indexManager flushIndexes
]

{ #category : #gc }
SoilObjectSegment >> gcCloneClass [
	^ self class
]

{ #category : #accessing }
SoilObjectSegment >> headAtPosition: anInteger [
	"the record at anInteger without its payload, for following a chain of versions
	without reading what the versions hold"
	^ objectFile headAtPosition: anInteger
]

{ #category : #accessing }
SoilObjectSegment >> heapPositionAt: anInteger [ 
	^ indexFile positionAt: anInteger
]

{ #category : #accessing }
SoilObjectSegment >> highestUsedObjectIndex [
	"the highest object index that has a record, which is not what #lastObjectIndex says
	where that one is behind"
	^ indexFile highestUsedIndex
]

{ #category : #accessing }
SoilObjectSegment >> id [

	^ id ifNil: [ 1 ]
]

{ #category : #accessing }
SoilObjectSegment >> id: anObject [

	id := anObject
]

{ #category : #accessing }
SoilObjectSegment >> indexAt: indexId [

	^ self
		  indexAt: indexId
		  ifAbsent: [ SoilIndexNotFound signal: 'index not found' ]
]

{ #category : #accessing }
SoilObjectSegment >> indexAt: indexId ifAbsent: aBlock [
	^ self indexManager 
		at: indexId 
		ifAbsent: aBlock
]

{ #category : #accessing }
SoilObjectSegment >> indexFile: aSOObjectIndexFile [ 
	indexFile := aSOObjectIndexFile
]

{ #category : #accessing }
SoilObjectSegment >> indexManager [ 
	^ indexManager
]

{ #category : #initialization }
SoilObjectSegment >> initializeFilesystem [
	self path ensureCreateDirectory.
	objectFile := SoilObjectFile new
		segment: self;
		initializeFilesystem.
	indexFile := SoilObjectIndexFile new
		segment: self;
		initializeFilesystem.
	indexManager := SoilIndexManager new 
		segment: self;
		initializeFilesystem;
		close
]

{ #category : #testing }
SoilObjectSegment >> isFirstSegment [
	^ id == 1
]

{ #category : #testing }
SoilObjectSegment >> isMeta [ 
	^ id == 0
]

{ #category : #testing }
SoilObjectSegment >> isMetaSegment [
	^ id == 0
]

{ #category : #copying }
SoilObjectSegment >> keptVersionsAt: index upToReadVersion: aNumberOrNil [
	"The versions of the object at index that #keptVersionsOf:upToReadVersion: keeps of
	its whole chain - newest first, each a whole record - without reading the rest of the
	chain. #allVersionsAt: reads every version with its payload, and only then is the chain
	cut: of a database with far more history than live data, that is all of the history,
	read to be thrown away. Here the chain is walked by the heads of its records,
	#headAtPosition:, and left where #needsAnOlderVersionThan:upToReadVersion: says that no
	older version is needed - with no reader open that is behind the first head. The
	payload is read for the versions kept, and for them only. What lies behind them, a
	damaged chain included, is not touched.

	The chain starts at the newest version, the one in the slot of the object, as
	#allVersionsAt: does. A change that lets a caller say where it starts - the backup
	wants the one version at its pinned database version - would take that start as a
	parameter here, and the rule would stay as it is"
	| position objectId head heads positions |
	position := indexFile positionAt: index.
	position == 0 ifTrue: [ ^ OrderedCollection new ].
	objectId := SoilObjectId segment: id index: index.
	heads := OrderedCollection new.
	positions := Set new.
	[ (positions includes: position) ifTrue: [
		SoilDatabaseIsInconsistent signal: 'version chain of ' , objectId printString
			, ' returns to position ' , position printString ].
	positions add: position.
	head := (objectFile headAtPosition: position)
		objectId: objectId;
		yourself.
	heads add: head.
	head hasPreviousVersion and: [
		self needsAnOlderVersionThan: head version upToReadVersion: aNumberOrNil ] ]
			whileTrue: [ position := head previousVersionPosition ].
	^ heads collect: [ :each |
		(objectFile atPosition: each position)
			objectId: objectId;
			yourself ]
]

{ #category : #copying }
SoilObjectSegment >> keptVersionsOf: aCollectionOfClusterVersions upToReadVersion: aNumberOrNil [
	"Return the suffix (newest->oldest) of the chain still needed by a reader at
	aNumberOrNil (nil = no open transaction): a superseded version is droppable once the
	smallest read version has reached the version that superseded it. The current version
	is always kept. Mirrors SoilIndexCleaner>>canDiscardOldState:. The rule is
	#needsAnOlderVersionThan:upToReadVersion:, the one #keptVersionsAt:upToReadVersion:
	walks a chain by."
	| kept newerVersion |
	kept := OrderedCollection new.
	newerVersion := nil.
	aCollectionOfClusterVersions do: [ :each |
		(newerVersion notNil and: [
			(self needsAnOlderVersionThan: newerVersion upToReadVersion: aNumberOrNil) not ])
				ifTrue: [ ^ kept ].
		kept add: each.
		newerVersion := each version ].
	^ kept
]

{ #category : #accessing }
SoilObjectSegment >> lastObjectIndex [ 
	^ indexFile lastObjectIndex
]

{ #category : #accessing }
SoilObjectSegment >> lastObjectIndex: anInteger [ 
	^ indexFile lastObjectIndex: anInteger 
]

{ #category : #accessing }
SoilObjectSegment >> locationsAt: index upToReadVersion: aNumberOrNil [
	"Where in the file the versions of the object at index lie that a reader at
	aNumberOrNil still needs, newest first - the same versions a copy keeps, see
	#keptVersionsOf:upToReadVersion:. Found by reading the head of each record and
	stepping over its payload. With the length in the index slot the current version
	would need no read at all; this method is the place that would change.

	It goes past the record cache on purpose, for the current version too. It is asked
	for every live object when the space in use is measured, and going through #at:
	would pull each of them into the cache and push out what the running database is
	working with. And what counts for where a record lies is the index and the file,
	not a cache that may not have caught up yet"
	| position head |
	position := indexFile positionAt: index.
	position == 0 ifTrue: [ ^ OrderedCollection new ].
	head := (objectFile headAtPosition: position)
		objectId: (SoilObjectId segment: id index: index);
		yourself.
	^ (self 
		keptVersionsOf: (self 
			chainFrom: head 
			reading: [ :each | objectFile headAtPosition: each ])
		upToReadVersion: aNumberOrNil) collect: [ :each | each location ]
]

{ #category : #locking }
SoilObjectSegment >> lockAppendingFor: lockContext [
	^ objectFile lockAppendingFor: lockContext
]

{ #category : #accessing }
SoilObjectSegment >> lockLastObjectIndexFor: lockContext [ 
	^ indexFile lockLastObjectIndexFor: lockContext 
]

{ #category : #accessing }
SoilObjectSegment >> lockObjectId: aSOObjectId for: lockContext [ 
	^ indexFile lockObjectId: aSOObjectId for: lockContext 
]

{ #category : #gc }
SoilObjectSegment >> makeGCClone [
	^ self gcCloneClass new 
		id: id;
		objectRepository: objectRepository;
		path: self path, #gc;
		initializeFilesystem 
]

{ #category : #copying }
SoilObjectSegment >> needsAnOlderVersionThan: newerVersion upToReadVersion: aNumberOrNil [
	"Whether the version before the one at newerVersion is still needed, once that one is
	kept: by a reader at aNumberOrNil (nil = no open transaction) while its version lies
	before newerVersion - it does not see newerVersion yet, but the one before. This is the
	single rule of what a copy keeps of a chain: #keptVersionsOf:upToReadVersion: asks it
	of the versions it has, #keptVersionsAt:upToReadVersion: of the heads it reads.

	This is where a later setting to keep older versions would come in. Every version that
	a reader from some database version on must still find - the last N database versions -
	is a smaller aNumberOrNil and needs nothing else. A rule per object, the last N versions
	of each, would be asked here in place of the number"
	aNumberOrNil ifNil: [ ^ false ].
	^ aNumberOrNil < newerVersion
]

{ #category : #ids }
SoilObjectSegment >> newObjectId [
	^ SoilObjectId segment: id index: 0 
]

{ #category : #accessing }
SoilObjectSegment >> objectFile: aSOObjectFile [ 
	objectFile := aSOObjectFile
]

{ #category : #accessing }
SoilObjectSegment >> objectRepository: aSOObjectRepository [ 
	objectRepository := aSOObjectRepository 
]

{ #category : #'open/close' }
SoilObjectSegment >> open [ 
	indexFile := SoilObjectIndexFile new 
			segment: self;
			open.
	objectFile := SoilObjectFile new
			segment: self;
			open.
	indexManager := SoilIndexManager new 
			segment: self;
			open
]

{ #category : #accessing }
SoilObjectSegment >> path [
	^ path ifNil: [
		path := objectRepository soil path / #segments / self id asString ]
]

{ #category : #accessing }
SoilObjectSegment >> path: anObject [

	path := anObject
]

{ #category : #printing }
SoilObjectSegment >> printOn: aStream [
	aStream << 'segment #' << id asString
]

{ #category : #accessing }
SoilObjectSegment >> putAll: aCollectionOfAssociations [
	"index -> bytes for each record, written the way #at:putBytes: writes one: the bytes
	first, all of them, then the index slots that point at them. Answers the positions in
	the order of aCollectionOfAssociations"
	| positions |
	positions := objectFile appendAllBytes: (aCollectionOfAssociations collect: [ :each | each value ]).
	indexFile putPositions: (aCollectionOfAssociations with: positions collect: [ :each :position |
		each key -> position ]).
	^ positions
]

{ #category : #accessing }
SoilObjectSegment >> recordAtPosition: anInteger [
	"the whole record at anInteger, as the version chain of an object points to it"
	^ objectFile atPosition: anInteger
]

{ #category : #gc }
SoilObjectSegment >> replaceWith: aCloneSegment [
	"Atomically swap this segment's on-disk file set (the directory .../segments/<id>)
	with a fully written clone produced by makeGCClone (.../segments/<id>.gc). Both share
	the same parent directory, so a single renameTo: is an atomic rename that also removes
	the clone directory - moveTo: would recursively COPY a directory and leave the source
	behind. Quiescent caller only; wrap build+replace in
	ifCurtailed: [ aCloneSegment path ensureDeleteAll ] so a crash before the rename leaves
	the original untouched and the clone a deletable orphan."
	| myPath |
	aCloneSegment flush; close.
	self close.
	myPath := self path.
	myPath ensureDeleteAll.
	aCloneSegment path renameTo: myPath basename.
	self open
]

{ #category : #accessing }
SoilObjectSegment >> soil [
	^ objectRepository soil
]

{ #category : #accessing }
SoilObjectSegment >> updateLastObjectIndex: anInteger [ 
	^ indexFile updateLastObjectIndex: anInteger 
]

{ #category : #validating }
SoilObjectSegment >> validateLastObjectIndex: anInteger [ 
	indexFile validateLastObjectIndex: anInteger
]

{ #category : #writing }
SoilObjectSegment >> writeContentsToDisk [
	self soil setup isFsyncEnabled ifTrue: [  
		indexFile writeContentsToDisk.
		objectFile writeContentsToDisk.
		self indexManager writeContentsToDisk ]
]
