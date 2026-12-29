"
A binary read/write stream on a file that can lock ranges of it. Soil uses it for the files of a database that is open for writing.

Reading, writing and positioning are forwarded to the wrapped, buffered fileStream.

```
stream := SoilLockableStream path: 'myfile'.
lock := stream lockFrom: 0 length: 8 for: transaction.
""... read and write ...""
lock release.
stream close
```

A range is locked for a context, see SoilRangeLock. If the range is already locked by another context, SoilAlreadyLocked is signalled. There are two kinds of locks, by default both are taken:

- imageLocked: in memory in the SoilFileLockRegistry of the file, against others in this image
- fileLocked: in the file by the operating system, against other processes

The default can be changed for all streams on the class side (#defaultImageLocked:, #defaultFileLocked:), and for one stream with #lockOnlyInImage or #lockInImageAndInFile.

To give back a lock, send #release to it. #unlock: and #unlockFrom:to:for: only unlock the file, they do not remove the lock from the registry. Closing the stream releases all its locks, and a stream that is garbage collected closes itself.

#flush writes the buffer to the file, #sync asks the operating system to write the file to disk.
"
Class {
	#name : #SoilLockableStream,
	#superclass : #Object,
	#instVars : [
		'imageLocked',
		'fileLocked',
		'fileStream',
		'lockRegistry',
		'locks'
	],
	#classInstVars : [
		'defaultImageLocked',
		'defaultFileLocked'
	],
	#category : #'Soil-File'
}

{ #category : #accessing }
SoilLockableStream class >> defaultFileLocked [
	^ defaultFileLocked ifNil: [ true ]
]

{ #category : #accessing }
SoilLockableStream class >> defaultFileLocked: aBoolean [ 
	defaultFileLocked := aBoolean 
]

{ #category : #accessing }
SoilLockableStream class >> defaultImageLocked [
	^ defaultImageLocked ifNil: [ true ]
]

{ #category : #accessing }
SoilLockableStream class >> defaultImageLocked: aBoolean [ 
	defaultImageLocked := aBoolean 
]

{ #category : #'instance creation' }
SoilLockableStream class >> path: aStringOrFileReference [ 
	^ self new 
		initializePath: aStringOrFileReference;
		yourself
]

{ #category : #accessing }
SoilLockableStream >> atEnd [
	^ fileStream atEnd
]

{ #category : #'open/close' }
SoilLockableStream >> close [
	self releaseAllLocks.
	fileStream ifNotNil: [  
		fileStream closed 
			ifFalse: [ fileStream close ] ].
	lockRegistry := nil 

]

{ #category : #accessing }
SoilLockableStream >> defaultFileLocked [
	^ self class defaultFileLocked 
]

{ #category : #accessing }
SoilLockableStream >> defaultImageLocked [
	^ self class defaultImageLocked 
]

{ #category : #accessing }
SoilLockableStream >> fileLocked [ 
	^ fileLocked ifNil: [ 
		fileLocked := self defaultFileLocked  ]
]

{ #category : #accessing }
SoilLockableStream >> fileStream [
	^ fileStream fileStream
]

{ #category : #finalization }
SoilLockableStream >> finalize [ 
	self close
]

{ #category : #writing }
SoilLockableStream >> flush [
	^ fileStream flush
]

{ #category : #accessing }
SoilLockableStream >> imageLocked [ 
	^ imageLocked ifNil: [ 
		imageLocked := self defaultImageLocked  ]
]

{ #category : #initialization }
SoilLockableStream >> initialize [ 
	super initialize.
	locks := OrderedCollection new.
	self class finalizationRegistry add: self
]

{ #category : #initialization }
SoilLockableStream >> initializePath: aStringOrFileReference [ 
	fileStream := aStringOrFileReference asFileReference binaryReadWriteStream.
	lockRegistry := SoilFileLockRegistry forPath: aStringOrFileReference asFileReference 
]

{ #category : #testing }
SoilLockableStream >> isOpen [
	^fileStream closed not
]

{ #category : #locking }
SoilLockableStream >> lockAppendingFor: lockContext [
	^ self lockWholeFileFor: lockContext

]

{ #category : #locking }
SoilLockableStream >> lockClass [
	^ SoilRangeLock 
]

{ #category : #locking }
SoilLockableStream >> lockFrom: from length: length for: lockContext [ 
	
	^ self registerLock: (self lockClass from: from length: length context: lockContext)

]

{ #category : #locking }
SoilLockableStream >> lockFrom: from to: to for: lockContext [ 

	^ self registerLock: (self lockClass from: from to: to context: lockContext)

]

{ #category : #initialization }
SoilLockableStream >> lockInImageAndInFile [
	"whatever the class defaults say: for a lock that is wrong without either"
	imageLocked := true.
	fileLocked := true
]

{ #category : #initialization }
SoilLockableStream >> lockOnlyInImage [
	imageLocked := true.
	fileLocked := false.
]

{ #category : #locking }
SoilLockableStream >> lockWholeFileFor: lockContext [
	"the whole file and beyond, which covers appending as well"
	^ self registerLock: (self lockClass wholeFileContext: lockContext)
]

{ #category : #accessing }
SoilLockableStream >> locks [
	^ locks
]

{ #category : #reading }
SoilLockableStream >> next [
	^ fileStream next 
]

{ #category : #reading }
SoilLockableStream >> next: anInteger [ 
	^ fileStream next: anInteger 
]

{ #category : #'reading - basic' }
SoilLockableStream >> nextLengthEncodedInteger [
	| value |
	value := self next.
	(value < 128) ifTrue: [ ^ value ].
	^ (self nextLengthEncodedInteger bitShift: 7) bitOr: (value bitAnd: 127)
]

{ #category : #writing }
SoilLockableStream >> nextPut: anInteger [ 
	fileStream nextPut: anInteger
]

{ #category : #writing }
SoilLockableStream >> nextPutAll: aString [ 
	fileStream nextPutAll: aString 
]

{ #category : #'writing - basic' }
SoilLockableStream >> nextPutLengthEncodedInteger: anInteger [ 
	fileStream nextPutLengthEncodedInteger: anInteger 
]

{ #category : #accessing }
SoilLockableStream >> peek [
	^ fileStream  peek
]

{ #category : #positioning }
SoilLockableStream >> position [
	^ fileStream position
]

{ #category : #positioning }
SoilLockableStream >> position: anInteger [ 
	fileStream position: anInteger 
]

{ #category : #accessing }
SoilLockableStream >> readInto: aCollection startingAt: startIndex count: count [ 
	^ fileStream readInto: aCollection startingAt: startIndex count: count 
]

{ #category : #locking }
SoilLockableStream >> registerLock: lock [
	
	self imageLocked ifTrue: [ 
		lock lockInMemory: lockRegistry ].
	
	self fileLocked ifTrue: [ 
		"a lock that the file refuses is not kept in memory either: it would stay in
		the registry for good and refuse everybody else who asks for that range"
		[ lock lockOn: self ]
			on: SoilAlreadyLocked
			do: [ :error |
				lock withdraw.
				error pass ] ].
	
	^ locks add: lock
	
]

{ #category : #finalization }
SoilLockableStream >> releaseAllLocks [
	locks copy do: [ :lock | 
		lock release ].
	locks := OrderedCollection new
]

{ #category : #initialization }
SoilLockableStream >> setToEnd [
	fileStream setToEnd 
]

{ #category : #accessing }
SoilLockableStream >> size [ 
	^ fileStream size
]

{ #category : #accessing }
SoilLockableStream >> sizeReadBuffer: anInteger [
	fileStream sizeReadBuffer: anInteger
]

{ #category : #public }
SoilLockableStream >> sync [
	fileStream wrappedStream fsync 
]

{ #category : #writing }
SoilLockableStream >> truncate: anInteger [
	fileStream truncate: anInteger
]

{ #category : #locking }
SoilLockableStream >> unlock: aLock [
	"give back in the file what the lock took there, with the same length.
	A closed file has no lock left to give back: the operating system dropped it with
	the file. It happens when the file stream finalizes itself before me in the same
	garbage collection, and my #finalize then releases the locks on a closed file"
	fileStream wrappedStream closed ifFalse: [
		fileStream wrappedStream unlockAt: aLock from length: aLock fileLockLength ].
	locks remove: aLock
]

{ #category : #locking }
SoilLockableStream >> unlockFrom: from to: to for: lockContext [ 
	
	self unlock: (locks 
		detect: [ :each | 
			(each from = from) and: [ (each to = to) and: [ each context = lockContext ] ] ]
		ifNone: [ NotFound signal: 'cannot find lock' ])
]

{ #category : #reading }
SoilLockableStream >> upToEnd [
	^ fileStream upToEnd
]
