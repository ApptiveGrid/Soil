Class {
	#name : #SoilReadOnlyDatabaseTest,
	#superclass : #TestCase,
	#instVars : [
		'soil',
		'readOnly'
	],
	#category : #'Soil-Core-Tests-Model'
}

{ #category : #helper }
SoilReadOnlyDatabaseTest class >> classUnderTest [

	^ Soil
]

{ #category : #running }
SoilReadOnlyDatabaseTest >> damageJournal [
	"cut the tail off the last journal fragment, so the entries after the last
	checkpoint cannot be read to their end"

	| fragment bytes |
	fragment := ((soil path / 'journal') children select: [ :each | each isFile ]) last.
	bytes := fragment binaryReadStream upToEnd.
	fragment delete.
	fragment binaryWriteStreamDo: [ :out |
		out nextPutAll: (bytes first: bytes size - 12) ]
]

{ #category : #running }
SoilReadOnlyDatabaseTest >> fileSizes [
	"the size of every file on disk, so a test can show that nothing was written"

	^ self fileSizesIn: soil path
]

{ #category : #running }
SoilReadOnlyDatabaseTest >> fileSizesIn: aFileReference [

	^ (aFileReference allChildren
		select: [ :each | each isFile ])
			inject: Dictionary new
			into: [ :sizes :each | sizes at: each fullName put: each size; yourself ]
]

{ #category : #running }
SoilReadOnlyDatabaseTest >> makeFilesReadOnly [
	"what a copy owned by another user looks like to this one: every file may be read,
	none may be written"

	self setPermissionsOfFilesTo: 8r444
]

{ #category : #running }
SoilReadOnlyDatabaseTest >> makeFilesWritable [

	self setPermissionsOfFilesTo: 8r644
]

{ #category : #running }
SoilReadOnlyDatabaseTest >> openReadOnly [
	"open the same database again, this time for reading only. #basicOpen and not
	#open: recovery is a separate decision and would write."

	readOnly := Soil path: 'soil-tests'.
	readOnly readOnly: true.
	readOnly basicOpen.
	^ readOnly
]

{ #category : #running }
SoilReadOnlyDatabaseTest >> readerWithItsRecordNotWrittenYet [
	"a reader whose index already points at the record of a commit whose bytes are not
	in the objects file yet: the file cut back to its size before the commit. What the
	reader of a database on NFS sees when the writer's index pages reached the server
	before its records. Answers the bytes the file should have"
	| objectFile indexFile objectsPath before full |
	self openReadOnly.
	objectFile := readOnly objectRepository firstSegment instVarNamed: #objectFile.
	indexFile := readOnly objectRepository firstSegment instVarNamed: #indexFile.
	objectsPath := objectFile path.
	before := objectsPath size.
	self writeSecondTransaction.
	soil close.
	full := objectsPath binaryReadStreamDo: [ :in | in upToEnd ].
	"the reader lets go of its files first: replacing the objects file deletes it, which
	Windows refuses while a stream is open on it"
	objectFile stream close.
	indexFile stream close.
	self replace: objectsPath with: (full first: before).
	objectFile stream: objectsPath binaryReadStream.
	indexFile stream: indexFile path binaryReadStream.
	^ full
]

{ #category : #running }
SoilReadOnlyDatabaseTest >> replace: aFileReference with: aByteArray [
	"in one step, as a reader opening the file in between must not find it missing or
	half written"
	| next |
	next := aFileReference parent / (aFileReference basename, '-next').
	next ensureDelete.
	next binaryWriteStreamDo: [ :out | out nextPutAll: aByteArray ].
	aFileReference ensureDelete.
	next renameTo: aFileReference basename
]

{ #category : #running }
SoilReadOnlyDatabaseTest >> setPermissionsOfFilesTo: anInteger [

	(soil path allChildren select: [ :each | each isFile ]) do: [ :each |
		each permissions: (FileSystemPermission posixPermissions: anInteger) ]
]

{ #category : #running }
SoilReadOnlyDatabaseTest >> setUp [

	super setUp.
	soil := (Soil path: 'soil-tests')
		destroy;
		initializeFilesystem;
		close;
		open.
	self writeRoot
]

{ #category : #running }
SoilReadOnlyDatabaseTest >> tearDown [

	readOnly ifNotNil: [ readOnly close ].
	soil ifNotNil: [ soil close ].
	super tearDown
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testAReaderOpensPastACommitThatIsNotCheckpointed [
	"entries past the last checkpoint are what a writer leaves between its journal and its
	checkpoint, on every commit. A reader cannot tell that from a writer that broke off, and
	refusing them failed the open of a database being written whenever it came in between.
	The reader opens, writes nothing, and reads the database as it is on disk"

	| before txn |
	self writeSecondTransactionWithoutItsCheckpoint.
	soil close.
	before := self fileSizes.
	readOnly := Soil path: 'soil-tests'.
	readOnly readOnly: true.
	readOnly open.
	txn := readOnly newReadOnlyTransaction.
	self assert: txn root equals: (OrderedCollection with: #first with: #second with: #third).
	txn abort.
	self assert: self fileSizes equals: before
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testAReaderReadsARecordAppendedAfterItsStreamKnewTheFile [
	"the metabase check reads a database the base keeps appending to. Over NFS the
	stream of its objects file knows the file as long as the client last cached it.
	The index already pointed to a newer version of 1:2199, 174 KB past that size, and
	the read ended the check with 'receiver of < is nil'. Here the stream of the
	reader is one on the objects file as it was before the other instance committed:
	a stream that has not seen the file grow. Its index is opened anew after the
	commit, as the index pages of a large database are read from disk when they are
	needed - a small one is held in the buffer of the stream from the start"

	| objectFile indexFile stale visitor tracker counter |
	self openReadOnly.
	objectFile := readOnly objectRepository firstSegment instVarNamed: #objectFile.
	indexFile := readOnly objectRepository firstSegment instVarNamed: #indexFile.
	stale := soil path asFileReference parent / 'soil-tests-stale-objects'.
	stale ensureDelete.
	objectFile path copyTo: stale.
	[ objectFile stream close.
	objectFile stream: stale binaryReadStream.
	visitor := SoilTrackingVisitor new soil: readOnly; yourself.
	tracker := visitor addTracker: SoilDatabaseConsistencyTracker new.
	counter := visitor addTracker: SoilTestCountingTracker new.
	self writeSecondTransaction.
	indexFile stream close.
	indexFile stream: indexFile path binaryReadStream.
	self assert: (readOnly objectRepository firstSegment heapPositionAt: 1) >= objectFile size.
	visitor visitRecordAt: SoilObjectId root.
	self assert: tracker findings isEmpty.
	self assert: (counter clusters includes: SoilObjectId root) ]
		ensure: [ stale ensureDelete ]
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testAReaderWaitsForARecordWhoseBytesAreNotWrittenYet [
	"the writer's index can reach the NFS server before its records: the check of
	674726be, with the objects file opened anew, found 1:2168 340 KB past its end.
	Here the record arrives while the check waits. Not on Windows: the test replaces
	the objects file a second time in a forked process while the reader has it open
	and reads from it. That is what it is about, and Windows refuses to delete a file
	that is open"

	| visitor tracker counter full objectsPath |
	OSPlatform current isWindows ifTrue: [ ^ self ].
	full := self readerWithItsRecordNotWrittenYet.
	visitor := SoilTrackingVisitor new
		soil: readOnly;
		rereadDelays: #( 0 50 100 200 400 800 );
		yourself.
	tracker := visitor addTracker: SoilDatabaseConsistencyTracker new.
	counter := visitor addTracker: SoilTestCountingTracker new.
	objectsPath := (readOnly objectRepository firstSegment instVarNamed: #objectFile) path.
	[ (Delay forMilliseconds: 120) wait.
	self replace: objectsPath with: full ] fork.
	visitor visitRecordAt: SoilObjectId root.
	self assert: tracker findings isEmpty.
	self assert: (counter clusters includes: SoilObjectId root)
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testARecordThatDoesNotArriveIsUnreadableAfterTheWait [

	| visitor tracker finding |
	self readerWithItsRecordNotWrittenYet.
	visitor := SoilTrackingVisitor new
		soil: readOnly;
		rereadDelays: #( 0 10 20 );
		yourself.
	tracker := visitor addTracker: SoilDatabaseConsistencyTracker new.
	visitor visitRecordAt: SoilObjectId root.
	self assert: tracker findings size equals: 1.
	finding := tracker findings first.
	self assert: finding kind equals: #unreadableRecord.
	self assert: finding position >= finding fileSize
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testAWriteThroughARecordIsNamedLikeEveryOther [
	"#markDirty: and #prepareCommit answer a write attempt by the same rule - ignore it,
	or name it. #addRecord: used to answer with a doesNotUnderstand, so a caller that had
	asked for errors learned the name of a missing method instead of what it had done."

	| strategy record |
	strategy := SoilReadOnlyStrategy new.
	record := SoilNewClusterVersion new object: Object new; yourself.
	strategy addRecord: record.
	strategy errorOnWriteAttempts.
	self
		should: [ strategy addRecord: record ]
		raise: SoilWriteOnReadOnlyTransaction
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testCanRecoverIsFalseWhenReadOnly [
	"the two reasons not to recover are independent: the flag, and the medium"

	soil close.
	self openReadOnly.
	self deny: readOnly canRecover.
	self assert: soil canRecover
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testCommitLeavesEveryFileUntouched [
	"the seam sits at the file, not at a Soil-side check: a transaction that still
	believes it may write gets as far as the stream and no further"

	| before txn |
	soil close.
	self openReadOnly.
	before := self fileSizes.
	txn := readOnly newTransaction.
	txn root: (OrderedCollection with: #third).
	self should: [ txn commit ] raise: Error.
	self assert: self fileSizes equals: before
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testControlAndMetadataOpenNonWritable [

	soil close.
	self openReadOnly.
	self deny: readOnly control stream class equals: SoilLockableStream.
	self deny: readOnly metadata stream class equals: SoilLockableStream
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testDamagedDatabaseSignalsRatherThanWriting [
	"recovery writes, so a reader that may not write has to be told - and told
	before anything is written, not from inside a failing write"

	| before |
	self writeSecondTransaction.
	soil close.
	self damageJournal.
	before := self fileSizes.
	readOnly := Soil path: 'soil-tests'.
	readOnly readOnly: true.
	self should: [ readOnly open ] raise: SoilDatabaseNeedsRecovery.
	self assert: self fileSizes equals: before
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testFreshlyCreatedDatabaseOpensWithoutWriting [
	"a database created and never committed to is complete as it stands - it used
	to have an empty journal, which the first open filled in by writing one,
	read-only or not"

	| path fresh before |
	path := 'soil-tests-fresh' asFileReference.
	(Soil path: path)
		destroy;
		initializeFilesystem;
		close.
	before := self fileSizesIn: path.
	fresh := Soil path: path.
	fresh readOnly: true.
	[
	fresh open.
	self assert: (self fileSizesIn: path) equals: before ]
		ensure: [ fresh close ]
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testHealthyDatabaseOpensThroughFullOpen [
	"a database closed cleanly has nothing past its last checkpoint, so recovery is
	a no-op and even the full #open touches no file"

	| before txn |
	soil close.
	before := self fileSizes.
	readOnly := Soil path: 'soil-tests'.
	readOnly readOnly: true.
	readOnly open.
	txn := readOnly newReadOnlyTransaction.
	self assert: txn root equals: (OrderedCollection with: #first with: #second).
	txn abort.
	self assert: self fileSizes equals: before
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testIndexFilesHaveASmallReadBuffer [
	"a read-only database reads its index files through another stream class"

	| txn segmentIndex |
	self writeIndex.
	soil close.
	self openReadOnly.
	txn := readOnly newReadOnlyTransaction.
	self assert: ((txn root at: #rows) at: 1) equals: 'first'.
	txn abort.
	segmentIndex := (readOnly objectRepository segmentAt: 1) indexManager indexes anyOne.
	{ readOnly behaviorRegistry index. segmentIndex } do: [ :each |
		self 
			assert: (each store stream instVarNamed: #buffer) size 
			equals: each store filePageSize ]
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testIndexFilesOpenNonWritable [
	"an index file gets its stream where every other file of the database gets it, the
	behavior index when the database opens and a segment index when it is first read"

	| txn |
	self writeIndex.
	soil close.
	self openReadOnly.
	txn := readOnly newReadOnlyTransaction.
	(txn root at: #rows) at: 1.
	txn abort.
	self deny: readOnly behaviorRegistry index store stream class equals: SoilLockableStream.
	self deny: ((readOnly objectRepository segmentAt: 1) indexManager indexes anyOne store stream class) equals: SoilLockableStream
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testNormalDatabaseStillUsesLockableStreams [
	"guard for the ordinary case: the flag defaults to false and changes nothing"

	self deny: soil readOnly.
	self assert: soil control stream class equals: SoilLockableStream.
	self assert: soil metadata stream class equals: SoilLockableStream.
	self assert: soil behaviorRegistry index store stream class equals: SoilLockableStream
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testReadsAnIndexFromFilesNobodyMayWrite [
	"a copy or a backup whose files may not be written can still be read. The index
	files used to open read-write whatever the flag said, and the behavior index,
	opened with the database, stopped it before anything was read"

	| txn |
	"files without write permission are a POSIX notion, Windows has no such permissions"
	OSPlatform current isWindows ifTrue: [ ^ self ].
	self writeIndex.
	soil close.
	self makeFilesReadOnly.
	[
	self openReadOnly.
	txn := readOnly newReadOnlyTransaction.
	self assert: ((txn root at: #rows) at: 1) equals: 'first'.
	self assert: ((txn root at: #rows) at: 2) equals: 'second'.
	txn abort ]
		ensure: [ self makeFilesWritable ]
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testReadsBackWhatWasWritten [
	"reading has to reach the segment files, not just the control file"

	| txn |
	soil close.
	self openReadOnly.
	txn := readOnly newReadOnlyTransaction.
	self assert: txn root equals: (OrderedCollection with: #first with: #second).
	txn abort
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testRepairingWithWriteAccessThenReopeningReadOnly [
	"the repair is the caller's to make, step by step: open writable so recovery
	runs, close, come back read-only"

	| txn |
	self writeSecondTransaction.
	soil close.
	self damageJournal.
	readOnly := Soil path: 'soil-tests'.
	readOnly open.
	readOnly close.
	readOnly readOnly: true.
	readOnly open.
	self assert: readOnly readOnly.
	self deny: readOnly control stream class equals: SoilLockableStream.
	txn := readOnly newReadOnlyTransaction.
	self assert: txn root equals: (OrderedCollection with: #first with: #second with: #third).
	txn abort
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testTheCheckLetsAHealthyDatabasePass [

	soil close.
	readOnly := Soil path: 'soil-tests'.
	readOnly readOnly: true.
	readOnly open.
	self shouldnt: [ readOnly checkForRecovery ] raise: SoilDatabaseNeedsRecovery
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testTheCheckRefusesWhatTheOpenReadPast [
	"a reader that must not take an unreplayed journal for the database - a backup would
	preserve it - asks after the open, and is refused the way the open used to refuse"

	| error |
	self writeSecondTransactionWithoutItsCheckpoint.
	soil close.
	readOnly := Soil path: 'soil-tests'.
	readOnly readOnly: true.
	readOnly open.
	error := [ readOnly checkForRecovery. nil ]
		on: SoilDatabaseNeedsRecovery
		do: [ :each | each ].
	self assert: error notNil.
	self assert: (error reason includesSubstring: 'past the last checkpoint')
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testTheRefusalSaysWhyRecoveryIsNeeded [
	"'needs recovery' alone does not say enough to decide anything. Three different
	states answer yes - the journal runs past the checkpoint, the checkpoint does not
	read back, its fragment file is gone - and they call for different repairs, so the
	one that was found is in the message. #open refuses the last two; the first is
	refused by Soil>>checkForRecovery"

	| error |
	self writeSecondTransaction.
	soil close.
	self damageJournal.
	readOnly := Soil path: 'soil-tests'.
	readOnly readOnly: true.
	error := [ readOnly open. nil ]
		on: SoilDatabaseNeedsRecovery
		do: [ :each | each ].
	self assert: error notNil.
	self assert: error reason notNil.
	self assert: (error messageText endsWith: error reason)
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testWritableDatabaseStillRecovers [
	"the ordinary path is untouched: with write access #open recovers as before"

	| recovered txn |
	self writeSecondTransaction.
	soil close.
	self damageJournal.
	recovered := Soil path: 'soil-tests'.
	recovered open.
	txn := recovered newTransaction.
	self assert: txn root equals: (OrderedCollection with: #first with: #second with: #third).
	txn abort.
	recovered close
]

{ #category : #tests }
SoilReadOnlyDatabaseTest >> testWriteOnAReadOnlyFileFails [

	soil close.
	self openReadOnly.
	self should: [ readOnly control stream nextPutAll: #[ 1 2 3 ] ] raise: Error
]

{ #category : #running }
SoilReadOnlyDatabaseTest >> writeIndex [
	"a root that keeps its entries in an index of its own, in a file of its own"

	| txn |
	txn := soil newTransaction.
	txn root: SoilPersistentDictionary new.
	txn root at: #rows put: (SoilSkipListDictionary new
		keySize: 10;
		maxLevel: 8;
		yourself).
	(txn root at: #rows)
		at: 1 put: 'first';
		at: 2 put: 'second'.
	txn commit
]

{ #category : #running }
SoilReadOnlyDatabaseTest >> writeRoot [

	| txn |
	txn := soil newTransaction.
	txn root: (OrderedCollection with: #first with: #second).
	txn commit
]

{ #category : #running }
SoilReadOnlyDatabaseTest >> writeSecondTransaction [
	"a second commit, so the journal has entries after the first checkpoint"

	| txn |
	txn := soil newTransaction.
	txn root add: #third.
	txn markDirty: txn root.
	txn commit
]

{ #category : #running }
SoilReadOnlyDatabaseTest >> writeSecondTransactionWithoutItsCheckpoint [
	"a second commit that stops where every commit is for a moment, and where a writer
	that broke off stays: its journal and its heap written, its checkpoint not"

	| txn |
	txn := soil newTransaction.
	txn root add: #third.
	txn markDirty: txn root.
	txn basicCommit.
	txn abort
]
