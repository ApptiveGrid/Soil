"
I run real Soil records through a SoilRecordCache, so that the cache can be followed on what it will hold later: records read from the objects file of a database.

setUp creates two Soil databases, a and b, and commits the same set of objects into each: three small ones, one with many references, and a large one. The labels differ, so the same object index stands for different records in the two. A cache is shared by one access per database. A record is read from the file through the segment without its own cache (#basicAt:) and enters the cache through #at:ifAbsentPut:, as SoilCachedObjectSegment will do it. #fileReads counts these reads.
"
Class {
	#name : #SoilRecordCacheWithRecordsTest,
	#superclass : #TestCase,
	#instVars : [
		'soilA',
		'soilB',
		'cache',
		'accessA',
		'accessB',
		'indices',
		'fileReads'
	],
	#category : #'Soil-Core-Tests-Cache'
}

{ #category : #helpers }
SoilRecordCacheWithRecordsTest >> bigIndex [
	^ indices at: #big
]

{ #category : #helpers }
SoilRecordCacheWithRecordsTest >> commitObjectsLabelled: aString into: aSoil [
	"three small objects, one that refers to thirty others, and a large one. Each is a record of its own"
	| smalls children many big tx |
	smalls := (1 to: 3) collect: [ :each |
		SoilTestNestedObject new label: aString , ' small ' , each printString ].
	children := (1 to: 30) collect: [ :each | SoilTestNestedObject new label: each printString ].
	many := SoilTestObject new reference: children asArray.
	big := SoilTestNestedObject new label: aString , (String new: 60000 withAll: $x).
	tx := aSoil newTransaction.
	tx root: (SoilTestGraphRoot new nested: smalls asArray , { many . big }).
	smalls , children , { many . big } do: [ :each | tx makeRoot: each ].
	tx commit
]

{ #category : #helpers }
SoilRecordCacheWithRecordsTest >> fetch: anIndex of: aSoil through: anAccess [
	"what the segment will do: a miss reads the record from the file"
	^ anAccess at: anIndex ifAbsentPut: [
		fileReads add: anIndex.
		self recordIn: aSoil at: anIndex ]
]

{ #category : #running }
SoilRecordCacheWithRecordsTest >> freshSoilAt: aString [
	^ (Soil new path: aString)
		destroy;
		initializeFilesystem;
		yourself
]

{ #category : #helpers }
SoilRecordCacheWithRecordsTest >> fromA: anIndex [
	^ self fetch: anIndex of: soilA through: accessA
]

{ #category : #helpers }
SoilRecordCacheWithRecordsTest >> fromB: anIndex [
	^ self fetch: anIndex of: soilB through: accessB
]

{ #category : #helpers }
SoilRecordCacheWithRecordsTest >> indicesIn: aSoil [
	"the object indexes of the committed objects, found through the root"
	| tx objects |
	tx := aSoil newTransaction.
	objects := tx root nested.
	^ [ Dictionary new
		at: #small put: (tx objectIdOf: objects first) index;
		at: #otherSmall put: (tx objectIdOf: objects second) index;
		at: #many put: (tx objectIdOf: objects fourth) index;
		at: #big put: (tx objectIdOf: objects fifth) index;
		yourself ] ensure: [ tx abort ]
]

{ #category : #helpers }
SoilRecordCacheWithRecordsTest >> manyIndex [
	^ indices at: #many
]

{ #category : #helpers }
SoilRecordCacheWithRecordsTest >> otherSmallIndex [
	^ indices at: #otherSmall
]

{ #category : #helpers }
SoilRecordCacheWithRecordsTest >> recordIn: aSoil at: anIndex [
	"the newest record of the object, read from the file and not from the cache of the segment"
	^ aSoil objectRepository firstSegment basicAt: anIndex
]

{ #category : #helpers }
SoilRecordCacheWithRecordsTest >> relabel: anIndex in: aSoil as: aString [
	"a commit that changes the object at anIndex. markDirty is not needed"
	| tx |
	tx := aSoil newTransaction.
	(tx root nested detect: [ :each | (tx objectIdOf: each) index = anIndex ]) label: aString.
	tx commit
]

{ #category : #running }
SoilRecordCacheWithRecordsTest >> setUp [
	super setUp.
	soilA := self freshSoilAt: 'soil-record-cache-a'.
	soilB := self freshSoilAt: 'soil-record-cache-b'.
	self commitObjectsLabelled: 'a' into: soilA.
	self commitObjectsLabelled: 'b' into: soilB.
	indices := self indicesIn: soilA.
	self assert: (self indicesIn: soilB) equals: indices.
	cache := SoilRecordCache new
		maximumWeight: 10000000;
		yourself.
	accessA := cache newAccessNamed: 'a'.
	accessB := cache newAccessNamed: 'b'.
	fileReads := OrderedCollection new
]

{ #category : #helpers }
SoilRecordCacheWithRecordsTest >> smallIndex [
	^ indices at: #small
]

{ #category : #running }
SoilRecordCacheWithRecordsTest >> tearDown [
	super tearDown.
	soilA ifNotNil: [ soilA close ].
	soilB ifNotNil: [ soilB close ]
]

{ #category : #tests }
SoilRecordCacheWithRecordsTest >> testAClosedAccessGivesBackItsWeightAndSlotsAtOnce [
	| fromB |
	self fromA: self smallIndex.
	self fromA: self manyIndex.
	fromB := self fromB: self smallIndex.
	accessA close.
	self assert: accessA size equals: 0.
	self assert: cache size equals: 1.
	self assert: cache totalWeight equals: fromB cacheWeight.
	self assert: (self fromB: self smallIndex) identicalTo: fromB.
	self assert: fileReads size equals: 3
]

{ #category : #tests }
SoilRecordCacheWithRecordsTest >> testACommitThatChangesAnObjectWritesTheNewRecordThrough [
	| old new |
	old := self fromA: self smallIndex.
	self relabel: self smallIndex in: soilA as: (String new: 2000 withAll: $y).
	new := self writtenThroughRecordIn: soilA at: self smallIndex.
	accessA at: self smallIndex put: new.
	self assert: new version > old version.
	self assert: (self fromA: self smallIndex) identicalTo: new.
	self assert: fileReads size equals: 1.
	self assert: cache totalWeight equals: new cacheWeight.
	self assert: new cacheWeight > old cacheWeight
]

{ #category : #tests }
SoilRecordCacheWithRecordsTest >> testARecordAboveTheMaximumEntryWeightIsDeliveredButNotKept [
	| weightBefore record |
	cache maximumEntryWeight: (self weightOf: self bigIndex in: soilA) - 1.
	self fromA: self smallIndex.
	weightBefore := cache totalWeight.
	record := self fromA: self bigIndex.
	self assert: record objectId index equals: self bigIndex.
	self deny: (accessA includesKey: self bigIndex).
	self assert: cache totalWeight equals: weightBefore.
	self fromA: self bigIndex.
	self assert: fileReads size equals: 3
]

{ #category : #tests }
SoilRecordCacheWithRecordsTest >> testASecondReadIsAHitAndDoesNotReadTheFile [
	| first second |
	first := self fromA: self smallIndex.
	self assert: fileReads asArray equals: { self smallIndex }.
	self assert: (accessA includesKey: self smallIndex).
	second := self fromA: self smallIndex.
	self assert: fileReads size equals: 1.
	self assert: second identicalTo: first
]

{ #category : #tests }
SoilRecordCacheWithRecordsTest >> testATightBudgetEvictsTheRecordOfTheOtherDatabaseThatWasNotReadAgain [
	| unread read |
	unread := self smallIndex.
	read := self otherSmallIndex.
	cache maximumWeight: (self weightOf: unread in: soilA) + (self weightOf: read in: soilA) + (self weightOf: self manyIndex in: soilB) - 1.
	self fromA: unread.
	self fromA: read.
	self fromA: read.
	self fromB: self manyIndex.
	self deny: (accessA includesKey: unread).
	self assert: (accessA includesKey: read).
	self assert: (accessB includesKey: self manyIndex).
	self fromA: unread.
	self assert: fileReads size equals: 4
]

{ #category : #tests }
SoilRecordCacheWithRecordsTest >> testTheSameObjectIndexInTwoDatabasesIsTwoEntries [
	| fromA fromB |
	fromA := self fromA: self smallIndex.
	fromB := self fromB: self smallIndex.
	self assert: fromA objectId index equals: fromB objectId index.
	self deny: fromA bytes = fromB bytes.
	self assert: cache size equals: 2.
	self assert: (self fromA: self smallIndex) identicalTo: fromA.
	self assert: (self fromB: self smallIndex) identicalTo: fromB.
	self assert: fileReads size equals: 2
]

{ #category : #tests }
SoilRecordCacheWithRecordsTest >> testTheWeightInTheCacheIsTheSumOfTheEnteredRecords [
	| records |
	records := { self fromA: self smallIndex. self fromA: self manyIndex. self fromB: self bigIndex }.
	self assert: cache totalWeight equals: (records inject: 0 into: [ :sum :each | sum + each cacheWeight ]).
	self assert: cache size equals: 3
]

{ #category : #tests }
SoilRecordCacheWithRecordsTest >> testTheWeightOfARecordStaysNearItsSizeInMemory [
	"small, many references and large: the weight is a few percent off what the record takes in memory, and it counts the references"
	{ self smallIndex. self manyIndex. self bigIndex } do: [ :each | | record |
		record := self recordIn: soilA at: each.
		self
			assert: (record cacheWeight - record soilSizeInMemory) abs / record soilSizeInMemory <= 0.1
			description: 'length ' , record length printString , ', cacheWeight ' , record cacheWeight printString , ', soilSizeInMemory ' , record soilSizeInMemory printString.
		self assert: record cacheWeight > record length ].
	self assert: (self recordIn: soilA at: self manyIndex) references size equals: 30.
	self assert: (self recordIn: soilA at: self bigIndex) length > 60000
]

{ #category : #helpers }
SoilRecordCacheWithRecordsTest >> weightOf: anIndex in: aSoil [
	^ (self recordIn: aSoil at: anIndex) cacheWeight
]

{ #category : #helpers }
SoilRecordCacheWithRecordsTest >> writtenThroughRecordIn: aSoil at: anIndex [
	"the record as SoilCachedObjectSegment>>#at:putBytes: builds it from the bytes it writes"
	| segment record bytes |
	segment := aSoil objectRepository firstSegment.
	record := self recordIn: aSoil at: anIndex.
	bytes := record serialize.
	^ (SoilPersistentClusterVersion readFrom: bytes readStream)
		objectId: (SoilObjectId segment: segment id index: anIndex);
		position: record position;
		yourself
]
