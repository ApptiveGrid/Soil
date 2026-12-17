Class {
	#name : #SoilRangeLock,
	#superclass : #Object,
	#instVars : [
		'from',
		'to',
		'context',
		'stream',
		'registry',
		'wholeFile'
	],
	#category : #'Soil-File'
}

{ #category : #'instance creation' }
SoilRangeLock class >> from: from length: length context: lockContext [ 
	^ self new 
		from: from;
		to: from + length - 1;
		context: lockContext 
]

{ #category : #'instance creation' }
SoilRangeLock class >> from: from to: to context: lockContext [ 
	^ self new 
		from: from;
		to: to;
		context: lockContext 
]

{ #category : #'instance creation' }
SoilRangeLock class >> wholeFileContext: lockContext [
	"a lock over the whole file and beyond, so appending is covered too. In the file
	system it is length 0 from 0. In memory it stays the range 0 to 0, as it always
	was: it conflicts there only with locks on the first byte"
	^ (self from: 0 to: 0 context: lockContext)
		beWholeFile;
		yourself
]

{ #category : #initialization }
SoilRangeLock >> beWholeFile [
	wholeFile := true
]

{ #category : #testing }
SoilRangeLock >> conflictsFrom: aFrom to: aTo context: contextObject [ 
	"conflicts if ranges overlap but only for different contexts"
	^  context ~~ contextObject and: [ self intersectsFrom: aFrom to: aTo]
]

{ #category : #testing }
SoilRangeLock >> conflictsWith: aSORangeLock [ 
	^ aSORangeLock conflictsFrom: from to: to context: context
]

{ #category : #accessing }
SoilRangeLock >> context [

	^ context
]

{ #category : #accessing }
SoilRangeLock >> context: anObject [

	context := anObject
]

{ #category : #locking }
SoilRangeLock >> fileLockLength [
	"the number of bytes to lock in the file. The range is inclusive, from and to are
	both in it, so it is one longer than to - from. Taking one byte less left a gap
	between neighbouring locks: the operating system cannot merge locks with gaps,
	and taking one got slower with every lock held, see issue #632.
	A lock over the whole file is the exception: length 0 asks the file system for the
	whole file and beyond, see class>>#wholeFileContext:. It is said so explicitly and
	not read from the range, because the range 0 to 0 is also a lock of the first byte"

	self isWholeFile ifTrue: [ ^ 0 ].
	^ to - from + 1
]

{ #category : #accessing }
SoilRangeLock >> from [

	^ from
]

{ #category : #accessing }
SoilRangeLock >> from: anObject [

	from := anObject
]

{ #category : #testing }
SoilRangeLock >> intersectsFrom: otherFrom to: otherTo [ 
	"other range is before"
	(otherTo < from) ifTrue: [ ^ false ].
	"other range is after"
	(to < otherFrom) ifTrue: [ ^ false ].
	^ true
]

{ #category : #testing }
SoilRangeLock >> isFrom: aFrom to: aTo for: contextObject [

	^ from = aFrom and: [ to = aTo and: [ context = contextObject ] ]
]

{ #category : #testing }
SoilRangeLock >> isWholeFile [
	^ wholeFile == true
]

{ #category : #locking }
SoilRangeLock >> lockInMemory: aLockRegistry [ 
	aLockRegistry addLock: self 
	 
]

{ #category : #locking }
SoilRangeLock >> lockOn: aStream [ 
	stream := aStream.
	(stream fileStream lockAt: from length: self fileLockLength) ifFalse: [ 
		SoilAlreadyLocked signal: 'cannot file lock <', self asString, '> because there is a file lock present on disk'
	]
]

{ #category : #printing }
SoilRangeLock >> printOn: aStream [ 
	| path |
	aStream << 'range lock  ' 
		<< from asString << ' - ' << to asString.
	path := registry ifNotNil: [ registry path pathString ].
	stream ifNotNil: [ 
		path := stream fileStream name asString ].
	aStream << ' @ ' << path.
	aStream << ' -> '.
	context printOn: aStream 
]

{ #category : #accessing }
SoilRangeLock >> registry [

	^ registry
]

{ #category : #accessing }
SoilRangeLock >> registry: anObject [

	registry := anObject
]

{ #category : #initialization }
SoilRangeLock >> release [ 
	stream ifNotNil: [ 
		stream unlock: self.
		stream := nil ].
	registry ifNotNil: [ 
		registry removeLock: self.
		registry := nil ]
]

{ #category : #accessing }
SoilRangeLock >> stream [

	^ stream
]

{ #category : #accessing }
SoilRangeLock >> stream: anObject [

	stream := anObject
]

{ #category : #accessing }
SoilRangeLock >> to [

	^ to
]

{ #category : #accessing }
SoilRangeLock >> to: anObject [

	to := anObject
]

{ #category : #initialization }
SoilRangeLock >> withdraw [
	"let go of what was only taken in memory: the file did not lock, so there is
	nothing to unlock there, and the stream does not know this lock"
	stream := nil.
	registry ifNotNil: [ 
		registry removeLock: self.
		registry := nil ]
]
