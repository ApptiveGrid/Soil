Class {
	#name : #SoilObjectRepositoryTest,
	#superclass : #TestCase,
	#instVars : [
		'soil'
	],
	#category : #'Soil-Core-Tests-Model'
}

{ #category : #helpers }
SoilObjectRepositoryTest >> keptVersionsIn: aSoil at: objectId [
	^ ((aSoil objectRepository segmentAt: objectId segment) allVersionsAt: objectId index)
		collect: [ :each | each version ]
]

{ #category : #initialization }
SoilObjectRepositoryTest >> setUp [ 
	super setUp.
	soil := (Soil new path: 'soil-tests')
		destroy; 
		initializeFilesystem;
		yourself.
]

{ #category : #running }
SoilObjectRepositoryTest >> tearDown [ 
	super tearDown.
	soil ifNotNil: [ 
		soil close ]
]

{ #category : #tests }
SoilObjectRepositoryTest >> testAddSegmentAfterOpeningFromDisk [
	"a database read back from disk has to accept a new segment just like a fresh
	one - it did not, because #loadSegments built an Array where #addNewSegment:
	expects something it can add to"

	| reopened |
	soil close.
	soil := nil.
	reopened := (Soil path: 'soil-tests') open.
	[ reopened objectRepository addNewSegment: (reopened objectRepository newSegment
			id: 2;
			yourself).
	  self assert: (reopened objectRepository segmentAt: 2) id equals: 2 ]
		ensure: [ reopened close ]
]

{ #category : #tests }
SoilObjectRepositoryTest >> testCacheObjectRecordMetrics [
	| txn root segment metrics txn2 |
	soil notificationHandler: SoilMetrics new.
	soil objectRepository cacheSegmentAt: 1 upTo: 1000. 
	txn := soil newTransaction.
	root := txn root: Object new.
	txn commit.
	txn2 := soil newTransaction.
	txn2 root.
	txn2 abort.
	segment := soil objectRepository segmentAt: 1.
	metrics := soil notificationHandler.
	self assert: metrics objectRecordCacheHits equals: 1.
	self assert: metrics objectRecordCacheHitRatio equals: 1
]

{ #category : #tests }
SoilObjectRepositoryTest >> testCacheObjectRecords [
	| txn root segment |
	soil objectRepository cacheSegmentAt: 1 upTo: 1000. 
	txn := soil newTransaction.
	root := txn root: Object new.
	txn commit.
	segment := soil objectRepository segmentAt: 1.
	self assert: segment class equals: SoilCachedObjectSegment.
	self assert: segment cache size equals: 1
]

{ #category : #tests }
SoilObjectRepositoryTest >> testCopyVersionChainUpToReadVersionKeepsAllWhenReaderIsOld [
	"readVersion 1: a reader at 1 still needs v1, so nothing is discardable."
	| oid versions target |
	oid := self threeVersionNestedObjectId.
	versions := (soil objectRepository segmentAt: oid segment) allVersionsAt: oid index.
	target := Soil createOnPath: 'soil-tests-target'.
	[ target objectRepository copyVersionChain: versions upToReadVersion: 1.
	  self assert: (self keptVersionsIn: target at: oid) asArray equals: #(3 2 1) ]
		ensure: [ target close; destroy ]
]

{ #category : #tests }
SoilObjectRepositoryTest >> testCopyVersionChainUpToReadVersionKeepsNeededSuffix [
	"readVersion 2: version 1 was superseded at db version 2, so a reader at 2 no
	longer needs it - keep {v3,v2}, drop v1, and rebuild the truncated chain (I4)."
	| oid versions target kept |
	oid := self threeVersionNestedObjectId.
	versions := (soil objectRepository segmentAt: oid segment) allVersionsAt: oid index.
	self assert: (versions collect: [ :e | e version ]) asArray equals: #(3 2 1).
	target := Soil createOnPath: 'soil-tests-target'.
	[ target objectRepository copyVersionChain: versions upToReadVersion: 2.
	  kept := (target objectRepository segmentAt: oid segment) allVersionsAt: oid index.
	  self assert: (kept collect: [ :e | e version ]) asArray equals: #(3 2).
	  self assert: kept last previousVersionPosition equals: 0.
	  self assert: kept first previousVersionPosition > 0 ]
		ensure: [ target close; destroy ]
]

{ #category : #tests }
SoilObjectRepositoryTest >> testCopyVersionChainUpToReadVersionNilKeepsOnlyCurrent [
	"nil (no open transactions): keep only the current version."
	| oid versions target kept |
	oid := self threeVersionNestedObjectId.
	versions := (soil objectRepository segmentAt: oid segment) allVersionsAt: oid index.
	target := Soil createOnPath: 'soil-tests-target'.
	[ target objectRepository copyVersionChain: versions upToReadVersion: nil.
	  kept := (target objectRepository segmentAt: oid segment) allVersionsAt: oid index.
	  self assert: (kept collect: [ :e | e version ]) asArray equals: #(3).
	  self assert: kept last previousVersionPosition equals: 0 ]
		ensure: [ target close; destroy ]
]

{ #category : #tests }
SoilObjectRepositoryTest >> testFirstSegment [ 
	self assert: soil objectRepository firstSegment id equals: 1
]

{ #category : #tests }
SoilObjectRepositoryTest >> testFlushCachedObjectRecords [
	| txn root segment |
	soil objectRepository cacheSegmentAt: 1 upTo: 1000. 
	txn := soil newTransaction.
	root := txn root: Object new.
	txn commit.
	segment := soil objectRepository segmentAt: 1.
	self assert: segment class equals: SoilCachedObjectSegment.
	self assert: segment cache size equals: 1.
	segment flushCachedObjectRecords.
	self assert: segment cache size equals: 0.
	
]

{ #category : #tests }
SoilObjectRepositoryTest >> testSegmentCreation [	
	soil objectRepository addNewSegment.
	self assert: ('soil-tests' asFileReference / #segments / '2') exists.
	self assert: soil objectRepository segments size equals: 2.

]

{ #category : #tests }
SoilObjectRepositoryTest >> testSegmentIdsMayHaveGaps [
	"segment ids are part of object identity - a SoilObjectId names the segment it
	lives in - so they can never be renumbered, and a segment that is removed has to
	leave its id vacant. A database with a gap therefore has to open and work."

	| reopened |
	('soil-tests' asFileReference / #segments / '3') ensureCreateDirectory.
	soil close.
	soil := nil.
	reopened := (Soil path: 'soil-tests') open.
	[ self assert: (reopened objectRepository segments collect: [ :each | each id ]) asArray equals: #( 1 3 ).
	  self assert: (reopened objectRepository segmentAt: 3) id equals: 3.
	  self should: [ reopened objectRepository segmentAt: 2 ] raise: SoilInvalidSegmentIndex ]
		ensure: [ reopened close ]
]

{ #category : #tests }
SoilObjectRepositoryTest >> testSegmentInitializationFromDisk [ 
	"read the segments back on a database that is not already open. Forcing a
	reload under a live one opens every segment file a second time, which Windows
	refuses - and the failure then only showed up as a nil in tearDown"

	| reopened |
	('soil-tests' asFileReference / #segments / '2') ensureCreateDirectory.
	('soil-tests' asFileReference / #segments / '3') ensureCreateDirectory.
	soil close.
	soil := nil.
	reopened := (Soil path: 'soil-tests') open.
	[ self assert: reopened objectRepository segments size equals: 3 ]
		ensure: [ reopened close ]
]

{ #category : #tests }
SoilObjectRepositoryTest >> testSegmentLevelCopyVersionChainIntoClone [
	"the segment-level copy writes a gated chain into a detached makeGCClone - what the
	vacuum needs and what the repository-level copyVersionChain: cannot do (it routes by
	objectId segment to the repository's own segments)."
	| oid segment clone |
	oid := self threeVersionNestedObjectId.
	segment := soil objectRepository firstSegment.
	self assert: (segment allVersionsAt: oid index) size equals: 3.
	clone := segment makeGCClone.
	[ clone copyVersionChain: (segment allVersionsAt: oid index) upToReadVersion: nil.
	  self assert: (clone allVersionsAt: oid index) size equals: 1 ]
		ensure: [ clone close. clone path ensureDeleteAll ]
]

{ #category : #tests }
SoilObjectRepositoryTest >> testSegmentReplaceCurtailedLeavesOriginalIntact [
	"documented caller pattern: build clone, fail before the swap, ifCurtailed deletes
	the orphan clone and the original segment is untouched."
	| tx segment clone clonePath |
	tx := soil newTransaction.
	tx root: (SoilTestGraphRoot new nested: (SoilTestNestedObject new label: #kept)).
	tx makeRoot: tx root nested.
	tx commit.
	soil checkpoint.
	segment := soil objectRepository firstSegment.
	clonePath := segment path, #gc.
	[ [ clone := self verbatimCloneOf: segment.
	    Error signal: 'boom before replace' ]
		ifCurtailed: [ clone ifNotNil: [ clone close ]. clonePath ensureDeleteAll ] ]
		on: Error do: [ :e | ].
	self deny: clonePath exists.
	tx := soil newTransaction.
	[ self assert: tx root nested label equals: #kept ] ensure: [ tx abort ]
]

{ #category : #tests }
SoilObjectRepositoryTest >> testSegmentReplacePreservesIndexes [
	"the clone carries the whole segment directory, indexes included; an indexed
	dictionary must still resolve after the swap (the old copy helper dropped indexes)."
	| tx dict segment clone |
	tx := soil newTransaction.
	dict := (SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself.
	tx root: dict.
	dict at: #foo put: (SoilTestNestedObject new label: #indexed).
	tx commit.
	soil checkpoint.
	segment := soil objectRepository firstSegment.
	clone := self verbatimCloneOf: segment.
	segment replaceWith: clone.
	tx := soil newTransaction.
	[ self assert: (tx root at: #foo) label equals: #indexed ] ensure: [ tx abort ]
]

{ #category : #tests }
SoilObjectRepositoryTest >> testSegmentReplaceKeepsCacheCounters [
	"a garbage collection swaps the files and opens the segment again; the record cache counters
	go on, only the cached records (positions of the old files) are gone"
	| tx segment clone statistics |
	tx := soil newTransaction.
	tx root: (SoilTestGraphRoot new nested: (SoilTestNestedObject new label: #kept)).
	tx commit.
	soil checkpoint.
	segment := soil objectRepository firstSegment.
	segment flushCachedObjectRecords.
	segment at: 1.
	segment at: 1.
	statistics := segment cache statistics.
	self assert: statistics misses equals: 1.
	self assert: statistics hits equals: 1.
	self assert: segment cache size equals: 1.
	clone := self verbatimCloneOf: segment.
	segment replaceWith: clone.
	statistics := segment cache statistics.
	self assert: statistics misses equals: 1.
	self assert: statistics hits equals: 1.
	self assert: statistics missDurations equals: 1.
	self assert: segment cache size equals: 0
]

{ #category : #tests }
SoilObjectRepositoryTest >> testSegmentReplaceRoundtrip [
	"replaceWith: swaps in a fully written clone, leaves the DB logically identical,
	and removes the clone directory (no leftover .gc copy - moveTo: would leak it)."
	| tx segment clone clonePath |
	tx := soil newTransaction.
	tx root: (SoilTestGraphRoot new nested: (SoilTestNestedObject new label: #kept)).
	tx makeRoot: tx root nested.
	tx commit.
	soil checkpoint.
	segment := soil objectRepository firstSegment.
	clonePath := segment path, #gc.
	clone := self verbatimCloneOf: segment.
	segment replaceWith: clone.
	self deny: clonePath exists.
	tx := soil newTransaction.
	[ self assert: tx root nested label equals: #kept ] ensure: [ tx abort ]
]

{ #category : #tests }
SoilObjectRepositoryTest >> testWritingACollectionOfRootsDoesNotReadThemAll [
	"Adding one element to a collection of five hundred cluster roots read all five hundred
	of them. The collection comes back from disk as proxies, and every path into the
	serializer resolved a proxy before writing it: reading the cluster behind it,
	materializing the object, and then writing the id that was in the proxy all along.

	Counted with Soils own metrics rather than by instrumenting - #objectRecordsRead is
	what a commit costs in reads. Against the code before this, it counts five hundred."

	| reopened txn newOne metrics |
	txn := soil newTransaction.
	txn root: OrderedCollection new.
	1 to: 500 do: [ :i |
		| each |
		each := SoilTestGraphRoot new nested: 'element ' , i printString; yourself.
		txn makeRoot: each.
		txn root add: each ].
	txn markDirty: txn root.
	txn commit.
	soil close.
	soil := nil.

	"reopened, so the elements are proxies and nothing is materialized yet"
	reopened := (Soil path: 'soil-tests') open.
	[ txn := reopened newTransaction.
	  self assert: txn root size equals: 500.
	  reopened notificationHandler: SoilMetrics new.
	  newOne := SoilTestGraphRoot new nested: 'one more'; yourself.
	  txn makeRoot: newOne.
	  txn root add: newOne.
	  txn markDirty: txn root.
	  txn commit.
	  metrics := reopened notificationHandler.
	  self assert: metrics objectRecordsRead equals: 0.
	  self assert: metrics objectRecordsWritten equals: 2 ]
		ensure: [ reopened close ]
]

{ #category : #helpers }
SoilObjectRepositoryTest >> threeVersionNestedObjectId [
	"commit versions #v1/#v2/#v3 (db versions 1/2/3) of a nested object; answer its objectId"
	| tx tx2 tx3 oid |
	tx := soil newTransaction.
	tx root: (SoilTestGraphRoot new nested: (SoilTestNestedObject new label: #v1)).
	tx makeRoot: tx root nested.
	tx commit.
	tx2 := soil newTransaction.
	tx2 root nested label: #v2.
	tx2 markDirty: tx2 root nested.
	tx2 commit.
	tx3 := soil newTransaction.
	tx3 root nested label: #v3.
	tx3 markDirty: tx3 root nested.
	tx3 commit.
	tx := soil newTransaction.
	oid := tx objectIdOf: tx root nested.
	tx abort.
	^ oid
]

{ #category : #helpers }
SoilObjectRepositoryTest >> verbatimCloneOf: aSourceSegment [
	"A complete on-disk copy of the segment (objects + index + indexes) at the .gc path -
	the trivially valid clone a swap test needs, without faking any vacuum logic. The
	caller has flushed the source to disk (soil checkpoint) beforehand."
	| clonePath |
	clonePath := aSourceSegment path, #gc.
	clonePath ensureDeleteAll.
	aSourceSegment path copyAllTo: clonePath.
	^ SoilObjectSegment new
		id: aSourceSegment id;
		objectRepository: soil objectRepository;
		path: clonePath;
		open;
		yourself
]
