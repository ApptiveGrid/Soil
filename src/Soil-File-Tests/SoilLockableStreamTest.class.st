Class {
	#name : #SoilLockableStreamTest,
	#superclass : #TestCase,
	#instVars : [
		'stream'
	],
	#category : #'Soil-File-Tests'
}

{ #category : #running }
SoilLockableStreamTest >> path [
	"not '/tmp/...': there is no /tmp on Windows, the open then fails and the test
	dies in tearDown on a stream that was never created"

	^ FileLocator temp / 'soil-lock-test'
]

{ #category : #initialization }
SoilLockableStreamTest >> setUp [ 
	super setUp.
	self path ensureDelete.
	SoilFileLockRegistry reset 
]

{ #category : #running }
SoilLockableStreamTest >> tearDown [ 
	super tearDown.
	"guarded: if the test never got as far as opening the stream, tearDown must not
	bury the real failure under a doesNotUnderstand"
	stream ifNotNil: [ stream close ].
	stream := nil.
	self path ensureDelete
]

{ #category : #tests }
SoilLockableStreamTest >> testALockTheFileRefusesIsNotKeptInMemory [
	"the file is locked by somebody else, so the lock is not taken - and it was put
	into the registry before the file was asked, where it would stay for good and
	refuse everybody who asks for that range"
	| registry lock |
	stream := SoilLockableStream path: self path.
	stream nextPutAll: 'hello world'; flush.
	registry := SoilFileLockRegistry forPath: self path.
	lock := SoilRangeLock from: 7 length: 5 context: Object new.
	lock lockInMemory: registry.
	self assert: registry numberOfLocks equals: 1.
	lock withdraw.
	self assert: registry numberOfLocks equals: 0.
	self assert: stream locks isEmpty
]

{ #category : #tests }
SoilLockableStreamTest >> testCloseAfterTheFileWasClosedReleasesTheLocks [
	"the file stream finalizes itself, and in the same garbage collection it can come
	before the lockable stream: then the locks are released on a closed file. The
	operating system dropped the file lock with the file already, what is left to undo
	is the registry. Locked in the image as well whatever the class default says, so
	that there is a registry entry to see"
	| registry |
	stream := (SoilLockableStream path: self path) lockInImageAndInFile.
	stream nextPutAll: 'hello world'; flush.
	stream lockFrom: 7 to: 12 for: Object new.
	registry := SoilFileLockRegistry forPath: self path.
	self assert: registry numberOfLocks equals: 1.
	stream fileStream close.
	stream close.
	self assert: stream locks isEmpty.
	self assert: registry numberOfLocks equals: 0
]

{ #category : #tests }
SoilLockableStreamTest >> testFileLockCoversTheWholeRange [
	"from and to are both in the range: a lock of 8 bytes locks 8 bytes in the file.
	One byte less left a gap between neighbouring locks, which the operating system
	cannot merge, and every lock taken made the next one slower, see issue #632"
	self assert: (SoilRangeLock from: 100 length: 8 context: Object new) fileLockLength equals: 8.
	self assert: (SoilRangeLock from: 7 to: 12 context: Object new) fileLockLength equals: 6
]

{ #category : #tests }
SoilLockableStreamTest >> testFileLockFromZeroToZeroIsTheWholeFile [
	"from 0 to 0 asks for the whole file and beyond, which the file system takes as
	length 0. Appending and owning a file lock it that way"
	self assert: (SoilRangeLock from: 0 to: 0 context: Object new) fileLockLength equals: 0
]

{ #category : #tests }
SoilLockableStreamTest >> testFileLockOfOneByteIsOneByte [
	"a file lock of length 0 is one over the whole file from where it starts: a lock of
	one byte must not become that"
	self assert: (SoilRangeLock from: 200 length: 1 context: Object new) fileLockLength equals: 1
]

{ #category : #tests }
SoilLockableStreamTest >> testFileUnlockGivesBackWhatWasLocked [
	"locked in the file as well: unlocking takes the same length the lock took, so the
	lock is found and let go of"
	| context |
	context := Object new.
	stream := (SoilLockableStream path: self path) lockInImageAndInFile.
	stream nextPutAll: 'hello world'; flush.
	stream lockFrom: 2 length: 8 for: context.
	stream unlockFrom: 2 to: 9 for: context.
	self assertEmpty: stream locks
]

{ #category : #tests }
SoilLockableStreamTest >> testMemoryLock [
	| objA objB registry |
	objA := Object new.
	objB := Object new.
	stream := (SoilLockableStream path: self path) lockOnlyInImage.
	stream nextPutAll: 'hello world'.
	stream lockFrom: 7 to: 12 for: objA.
	self assert: stream locks size equals: 1.
	registry := SoilFileLockRegistry forPath: self path.
	self assert: registry numberOfLocks equals: 1
]

{ #category : #tests }
SoilLockableStreamTest >> testMemoryLockConflict [
	| objA objB |
	objA := Object new.
	objB := Object new.
	stream := (SoilLockableStream path: self path) lockOnlyInImage.
	stream 
		nextPutAll: 'hello world';
		flush.
	[ stream lockFrom: 7 to: 12 for: objA.
	self 
		should: [ stream lockFrom: 7 to: 12 for: objB ]
		raise: SoilAlreadyLocked ]
		ensure: [ stream releaseAllLocks ] .
]

{ #category : #tests }
SoilLockableStreamTest >> testMemoryUnlock [
	| objA objB |
	objA := Object new.
	objB := Object new.
	stream := (SoilLockableStream path: self path) lockOnlyInImage.
	stream 
		nextPutAll: 'hello world';
		flush.
	stream lockFrom: 7 to: 12 for: objA.
	stream unlockFrom: 7 to: 12 for: objA.
	self assert: stream locks isEmpty .
]
