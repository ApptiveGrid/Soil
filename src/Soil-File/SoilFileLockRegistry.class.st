"
Knows all the locks (SoilRangeLock) that this image holds on one file.

It is needed because the file locks of the operating system are not enough: on macOS and Linux they belong to the process, so two transactions in the same image would never conflict. The registry finds these conflicts, and #addLock: signals SoilAlreadyLocked.

There is one registry for each file, shared by all streams on it. Get it with #forPath: on the class side, which canonicalizes the path. The registries are held weakly: one goes away when no stream and no lock references it anymore.

To be fast with many locks, a lock is not compared with all others (see issue #632):

- buckets maps the index of a block of the file (#bucketSize bytes) to the locks that touch this block. A lock is only checked against those in its own buckets.
- wideLocks has the few locks that span too many buckets (see #isWideFrom:to:). These are checked against every lock.

All access to the locks is protected by a semaphore. The methods that start with basic expect that the caller already holds it.
"
Class {
	#name : #SoilFileLockRegistry,
	#superclass : #Object,
	#instVars : [
		'semaphore',
		'path',
		'buckets',
		'wideLocks',
		'numberOfLocks'
	],
	#classInstVars : [
		'registries',
		'accessSemaphore'
	],
	#category : #'Soil-File'
}

{ #category : #registry }
SoilFileLockRegistry class >> forPath: aString [ 
	^ accessSemaphore critical: [ 
		registries 
			at: aString asPath canonicalize
			ifAbsentPut: [ self new
				path: aString ] ]
]

{ #category : #initialization }
SoilFileLockRegistry class >> initialize [ 
	self reset
]

{ #category : #accessing }
SoilFileLockRegistry class >> numberOfRegistries [
	^ registries size
]

{ #category : #accessing }
SoilFileLockRegistry class >> registries [ 
	^ registries 
]

{ #category : #initialization }
SoilFileLockRegistry class >> reset [ 
	accessSemaphore := Semaphore forMutualExclusion.
	registries := WeakValueDictionary new
]

{ #category : #adding }
SoilFileLockRegistry >> addLock: aLock [
	aLock registry: self.
	^ semaphore critical: [  
		(self basicLockConflictingWith: aLock ifNone: [ nil ]) ifNotNil: [ :lock | 
			SoilAlreadyLocked signal: 'cannot memory lock <', aLock printString, '> because is locked by  <', lock printString,'>'  ].
		self basicAdd: aLock ]
]

{ #category : #private }
SoilFileLockRegistry >> basicAdd: aLock [
	(self isWideFrom: aLock from to: aLock to)
		ifTrue: [ wideLocks add: aLock ]
		ifFalse: [
			self bucketIndexesFrom: aLock from to: aLock to do: [ :index |
				(buckets at: index ifAbsentPut: [ OrderedCollection new ]) add: aLock ] ].
	numberOfLocks := numberOfLocks + 1.
	^ aLock
]

{ #category : #private }
SoilFileLockRegistry >> basicLockConflictingWith: aLock ifNone: aBlock [
	"two ranges that intersect have a byte in common, and both are in the bucket of that
	byte - unless one is wide: the wide locks are always checked, and a wide lock asking
	is checked against all"
	wideLocks do: [ :lock | (lock conflictsWith: aLock) ifTrue: [ ^ lock ] ].
	(self isWideFrom: aLock from to: aLock to)
		ifTrue: [
			buckets do: [ :bucket |
				bucket do: [ :lock | (lock conflictsWith: aLock) ifTrue: [ ^ lock ] ] ] ]
		ifFalse: [
			self bucketIndexesFrom: aLock from to: aLock to do: [ :index |
				(buckets at: index ifAbsent: nil) ifNotNil: [ :bucket |
					bucket do: [ :lock | (lock conflictsWith: aLock) ifTrue: [ ^ lock ] ] ] ] ].
	^ aBlock value
]

{ #category : #private }
SoilFileLockRegistry >> basicLockFrom: from to: to for: contextObject ifNone: aBlock [
	"a lock of exactly this range is in the bucket where the range starts, or with the
	wide locks"
	| candidates |
	candidates := (self isWideFrom: from to: to)
		ifTrue: [ wideLocks ]
		ifFalse: [ buckets at: (from min: to) // self bucketSize ifAbsent: [ ^ aBlock value ] ].
	^ candidates
		detect: [ :each | each isFrom: from to: to for: contextObject ]
		ifNone: aBlock
]

{ #category : #private }
SoilFileLockRegistry >> basicRemove: aLock [
	"a lock that is not here is an error, as #remove: of a collection makes it"
	(self isWideFrom: aLock from to: aLock to)
		ifTrue: [ wideLocks remove: aLock ]
		ifFalse: [
			self bucketIndexesFrom: aLock from to: aLock to do: [ :index | | bucket |
				bucket := buckets at: index ifAbsent: [ ^ NotFound signalFor: aLock ].
				bucket remove: aLock.
				bucket isEmpty ifTrue: [ buckets removeKey: index ] ] ].
	numberOfLocks := numberOfLocks - 1.
	^ aLock
]

{ #category : #private }
SoilFileLockRegistry >> bucketIndexesFrom: from to: to do: aBlock [
	"from and to are taken whichever way round they come: a lock of length 0 has
	to one before from"
	(from min: to) // self bucketSize to: (from max: to) // self bucketSize do: aBlock
]

{ #category : #private }
SoilFileLockRegistry >> bucketSize [
	"the locks are kept in buckets of this many bytes of the file, so that a lock is only
	checked against the locks near it, not against all of them, see issue #632. An object
	index slot is 8 bytes, a bucket holds 8 of them"
	^ 64
]

{ #category : #initialization }
SoilFileLockRegistry >> initialize [ 
	super initialize.
	buckets := Dictionary new.
	wideLocks := OrderedCollection new.
	numberOfLocks := 0.
	semaphore := Semaphore forMutualExclusion
]

{ #category : #private }
SoilFileLockRegistry >> isWideFrom: from to: to [
	^ ((from max: to) // self bucketSize) - ((from min: to) // self bucketSize) >= self maxBucketsOfALock
]

{ #category : #accessing }
SoilFileLockRegistry >> lockConflictingWith: aLock ifNone: aBlock [
	"the lock that aLock would run into, without taking aLock"
	^ semaphore critical: [
		self basicLockConflictingWith: aLock ifNone: aBlock ]
]

{ #category : #locking }
SoilFileLockRegistry >> lockFrom: from to: to for: currentLockingObject [ 
	^ self addLock: (SoilRangeLock from: from to: to context: currentLockingObject)
]

{ #category : #private }
SoilFileLockRegistry >> maxBucketsOfALock [
	"a lock over this many buckets or more is kept apart, in wideLocks, and checked
	against every lock: it is rare, and putting it into all its buckets would cost more"
	^ 16
]

{ #category : #accessing }
SoilFileLockRegistry >> numberOfLocks [
	^ numberOfLocks
]

{ #category : #accessing }
SoilFileLockRegistry >> path [

	^ path
]

{ #category : #accessing }
SoilFileLockRegistry >> path: aStringOrFileReference [

	path := aStringOrFileReference asFileReference 
]

{ #category : #printing }
SoilFileLockRegistry >> printOn: aStream [ 
	super printOn: aStream.
	aStream << ' locks=' << numberOfLocks asString << ',path: ' << path asString
]

{ #category : #removing }
SoilFileLockRegistry >> removeLock: aSORangeLock [ 
	semaphore critical: [ 
		self basicRemove: aSORangeLock ]
]

{ #category : #locking }
SoilFileLockRegistry >> unlockFrom: from to: to for: contextObject [ 
	| lock |
	^ semaphore critical: [  
		lock := self
			basicLockFrom: from to: to for: contextObject
			ifNone: [ SoilLockNotFound signal: 'cannot find lock from ', from asString, ' to ', to asString , ' for ', contextObject asString ].
		self basicRemove: lock ]
]
