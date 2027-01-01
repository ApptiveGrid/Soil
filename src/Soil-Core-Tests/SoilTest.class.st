Class {
	#name : #SoilTest,
	#superclass : #TestCase,
	#instVars : [
		'soil'
	],
	#category : #'Soil-Core-Tests-Model'
}

{ #category : #accessing }
SoilTest class >> classNamesNotUnderTest [
	"we for now ignore flock as this is platform specific"
	^ #(#SoilMacOSFileLock #SoilUnixFileLock)
]

{ #category : #accessing }
SoilTest class >> packageNamesUnderTest [
	^ #(#'Soil-Core')
]

{ #category : #accessing }
SoilTest >> path [ 
	^ 'soil-tests' asFileReference
]

{ #category : #initialization }
SoilTest >> setUp [ 
	super setUp.
	soil := Soil path: self path.
	soil 
		destroy;
		initializeFilesystem 
]

{ #category : #tests }
SoilTest >> simpleGraph [
	^ SoilTestGraphRoot new 
		nested: (SoilTestNestedObject new 
			label: 'nested under root';
			reference: (SoilTestClusterRoot new 
				nested: (SoilTestNestedObject new
					label: 'nested under cluster')))
]

{ #category : #running }
SoilTest >> tearDown [ 
	super tearDown.
	soil ifNotNil: [ 
		soil close ]
]

{ #category : #tests }
SoilTest >> testClusterWithManyReferences [
	| tx children |
	tx := soil newTransaction.
	children := (1 to: 1000) collect: [ :each | Array with: each ].
	children do: [ :each | tx makeRoot: each ].
	"each child twice: a cluster has only one reference to it"
	tx root: children , children reversed.
	tx commit.
	tx := soil newTransaction.
	self assert: (tx recordWithId: SoilObjectId root) references size equals: 1000.
	self assert: (tx root collect: [ :each | each first ]) equals: (1 to: 1000) asArray , (1000 to: 1 by: -1) asArray.
	tx abort
]

{ #category : #tests }
SoilTest >> testClusterWithManyReferencesToProxyAndObject [
	"the same target as a proxy and as the object itself is one reference"
	| tx children ids objects holder holderId |
	tx := soil newTransaction.
	children := (1 to: 100) collect: [ :each | Array with: each ].
	children do: [ :each | tx makeRoot: each ].
	tx root: children asArray.
	ids := children collect: [ :each | tx objectIdOf: each ].
	tx commit.
	tx := soil newTransaction.
	objects := ids collect: [ :each | tx objectWithId: each ].
	holder := (ids collect: [ :each | tx proxyForObjectId: each ]) asArray , objects asArray.
	tx makeRoot: holder.
	holderId := tx objectIdOf: holder.
	tx commit.
	tx := soil newTransaction.
	self assert: (tx recordWithId: holderId) references size equals: 100.
	self assert: ((tx objectWithId: holderId) collect: [ :each | each first ]) equals: (1 to: 100) asArray , (1 to: 100) asArray.
	tx abort
]

{ #category : #tests }
SoilTest >> testCachedSegment [
	| txn |
	soil setup cacheObjectRecords: 100.
	txn := soil newTransaction.
	txn root: SoilPersistentDictionary new.
	1 to: 10 do: [ :n | | v |
		v := n asString.
		txn makeRoot: v.
		txn root at: n asString put: v ].
	txn commit.
	self assert: soil objectRepository firstSegment cache hitRatio equals: 0.
	1 to: 10 do: [ :n | | tx |
		tx := soil newTransaction.
		tx root at: 10 atRandom asString.
		tx abort ].
	self assert: soil objectRepository firstSegment cache hitRatio equals: 1.

]

{ #category : #tests }
SoilTest >> testChangePathToControl [ 
	soil close.
	(self path / #control) moveTo: (self path / #settings).
	soil := Soil path: self path.
	soil open.
	self assert: soil control databaseVersion equals: 0
	 
	
]

{ #category : #tests }
SoilTest >> testCheckpointEmptyRecordsToCommit [
	| tx root skipList obj items |
	tx := soil newTransaction.
	root := SoilPersistentDictionary new.
	"N.B. Having the skip list at the root, did not trigger the error"
	tx makeRoot: root.
	tx root: root.
	tx commitAndContinue.

	skipList := (SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 32; maxLevel: 8; yourself.
	tx makeRoot: skipList.
	tx root at: 123 put: skipList.

	obj := SoilTestClass1 new one: #oneA; yourself.
	tx makeRoot: obj.
	skipList at: 'aaa' asByteArray put: obj.

	obj := SoilTestClass1 new one: #oneB; yourself.
	tx makeRoot: obj.
	skipList at: 'bbb' asByteArray put: obj.

	tx commitAndContinue.

	self
		shouldnt: [
			"Doesn't always trigger error. Try more repeats, if don't see the error"
			5 timesRepeat: [
				skipList := tx root at: 123.
				"N.B. Have to actually pull in the proxy object to trigger error"
				items := skipList values collect: [ :each | each one ].
				tx commitAndContinue ] ]
		raise: Error
]

{ #category : #tests }
SoilTest >> testCloseClosesEveryPartEvenAfterOneFails [
	"a close that stops at its first failure leaves everything behind it open - which
	is how one file that will not close becomes a handle leak, and on Windows the
	reason the next open fails"

	self assert: soil control stream isOpen.
	self assert: soil metadata stream isOpen.
	soil instVarNamed: 'objectRepository' put: Object new.
	self should: [ soil close ] raise: MessageNotUnderstood.
	self deny: soil control stream isOpen.
	self deny: soil metadata stream isOpen.
	soil := nil
]

{ #category : #tests }
SoilTest >> testCyclic [
	"This test shows that Soil has no problem to serialize cyclic structures
	In this test, both are roots and thus external references"

	| a1 a2 txn |
	a1 := Association new.
	a2 := Association new.
	a1 value: a2.
	a2 value: a1.

	txn := soil newTransaction.
	txn root: SoilPersistentDictionary new.
	txn root
		at: #a1 put: a1;
		at: #a2 put: a2.
	txn
		markDirty: txn root;
		commit.
	txn := soil newTransaction.
	self
		assert: (txn root at: #a1) value yourself identicalTo: (txn root at: #a2) yourself;
		assert: (txn root at: #a2) value yourself identicalTo: (txn root at: #a1) yourself
]

{ #category : #tests }
SoilTest >> testCyclicInternal [
	"This test shows that Soil has no problem to serialize cyclic structures
	In this test, we store a cycle that is formed by internal references"

	| a1 a2 txn |
	a1 := Association new.
	a2 := Association new.
	a1 value: a2.
	a2 value: a1.

	txn := soil newTransaction.
	txn root: Dictionary new.
	txn root
		at: #a1 put: a1;
		at: #a2 put: a2.
	txn
		markDirty: txn root;
		commit.
	txn := soil newTransaction.
	self
		assert: (txn root at: #a1) value yourself identicalTo: (txn root at: #a2) yourself;
		assert: (txn root at: #a2) value yourself identicalTo: (txn root at: #a1) yourself
]

{ #category : #tests }
SoilTest >> testCyclicProblemPharoSet [
	"While Soil has no Problem dealing with cyclic references, take care: #hash is often cyclic
	This test is here to show that problem, see this Pharo issue: https://github.com/pharo-project/pharo/issues/7724 "

	| o1 o2 txn |
	o1 := Set new.
	o2 := Set new.
	o1 add: o2.
	o2 add: o1.
	
	txn := soil newTransaction.
	txn root: SoilPersistentDictionary new.
	txn root
		at: #o1 put: o1;
		at: #o2 put: o2.
	txn
		markDirty: o1;
		markDirty: o2;
		commit.

	txn := soil newTransaction.
	"We can not read as Pharo will call #hash already when creating the set on materialize
	self
		assert: ((txn root at: #o1) includes: (txn root at: #o2));
		assert: ((txn root at: #o2) includes: (txn root at: #o1))"
]

{ #category : #tests }
SoilTest >> testDisabledFsync [
	| tx |
	soil setup disableFsync.
	tx := soil newTransaction.
	tx root: self simpleGraph.
	self 
		shouldnt: [ tx commit ]
		raise: Error
]

{ #category : #tests }
SoilTest >> testEnabledFsync [
	| tx |
	soil setup enableFsync.
	tx := soil newTransaction.
	tx root: self simpleGraph.
	self 
		shouldnt: [ tx commit ]
		raise: Error
]

{ #category : #tests }
SoilTest >> testFindRecordWithIndex [ 
	| tx skipList rec |
	tx := soil newTransaction.
	skipList := (SoilIndexedDictionary newWithBackend: SoilSkipList) 
		maxLevel: 16;
		keySize: 10.
	tx root: { Dictionary new 
		at: #skipList put: skipList;
		yourself }.
	tx makeRoot: skipList.
	tx commit.
	rec := soil findRecord: [ :record | record usesIndexId: skipList id ].
	self assert: (rec indexIds includes: skipList id)
]

{ #category : #tests }
SoilTest >> testIncompatibleDatabaseFormatVersion [ 
	soil control databaseFormatVersion: Soil databaseFormatVersion + 1.
	soil close.
	
	soil := Soil path: self path.
	self 
		should: [ soil open ]
		raise: SoilIncompatibleDatabaseFormat 
]

{ #category : #tests }
SoilTest >> testInitializeDatabase [
	self assert: (soil path / #segments / '1' / #index) exists
]

{ #category : #tests }
SoilTest >> testInitializeDatabaseFailsIfExisting [
	self 
		should: [ soil initializeFilesystem ]
		raise: Error
]

{ #category : #tests }
SoilTest >> testIsOpen [
	self assert: soil isOpen.
	soil close.
	self deny: soil isOpen
]

{ #category : #tests }
SoilTest >> testMetricsOldestReaderLag [
	| tx reader metrics |
	soil notificationHandler: SoilMetrics new.
	metrics := soil notificationHandler.
	tx := soil newTransaction.
	tx root: self simpleGraph.
	tx commit.
	self assert: metrics oldestReaderLag equals: 0.
	reader := soil newTransaction.
	1 to: 2 do: [ :n |
		tx := soil newTransaction.
		tx root nested: 'changed ', n printString.
		tx commit ].
	self assert: metrics oldestReaderLag equals: 2.
	reader abort.
	self assert: metrics oldestReaderLag equals: 0
]

{ #category : #tests }
SoilTest >> testMetricsUncached [
	| tx metrics txn2 |
	soil notificationHandler: SoilMetrics new.
	tx := soil newTransaction.
	tx root: self simpleGraph.
	tx commit.
	metrics := soil notificationHandler.
	self assert: metrics transactionsCreated equals: 1.
	self assert: metrics transactionsCommittedWrite equals: 1.
	self assert: metrics transactionsCommittedReadOnly equals: 0.
	self assert: metrics objectRecordsRead equals: 0.
	self assert: metrics objectRecordCacheHits equals: 0.
	self assert: metrics objectRecordsWritten equals: 1.
	self assert: metrics metaRecordsRead equals: 0.
	self assert: metrics metaRecordsWritten equals: 3.
	txn2 := soil newTransaction.
	txn2 root.
	txn2 commit.
	self assert: metrics transactionsCreated equals: 2.
	self assert: metrics transactionsCommittedWrite equals: 1.
	self assert: metrics transactionsCommittedReadOnly equals: 1.
	self assert: metrics objectRecordsRead equals: 1.
	self assert: metrics objectRecordCacheHits equals: 0.
	self assert: metrics objectRecordCacheHitRatio equals: 0.
	self assert: metrics objectRecordsWritten equals: 1.
	self assert: metrics metaRecordsRead equals: 3.
	self assert: metrics metaRecordCacheHits equals: 0.
	self assert: metrics metaRecordsWritten equals: 3.
	self assert: metrics metaRecordCacheHitRatio equals: 0.
	
	"test some more metrics here"
	self assert: metrics objectRecordCacheMaximumSize equals: 0.
	self assert: metrics metaRecordCacheMaximumSize equals: 0.
	self assert: metrics metaRecordCacheSize equals: 0.
	self assert: metrics objectRecordCacheSize equals: 0.
	
	self assert: metrics objectsMaterialized equals: 12.
	self assert: metrics objectsSerialized equals: 8.
	self assert: metrics transactionsAborted equals: 0
]

{ #category : #tests }
SoilTest >> testMetricsWithRecordCache [
	| tx metrics txn2 |
	soil setup cacheRecords.
	soil notificationHandler: SoilMetrics new.
	tx := soil newTransaction.
	tx root: self simpleGraph.
	tx commit.
	metrics := soil notificationHandler.
	self assert: metrics transactionsCreated equals: 1.
	self assert: metrics transactionsCommittedWrite equals: 1.
	self assert: metrics transactionsCommittedReadOnly equals: 0.
	self assert: metrics objectRecordsRead equals: 0.
	self assert: metrics objectRecordCacheHits equals: 0.
	self assert: metrics objectRecordCacheMisses equals: 0.
	self assert: metrics objectRecordCacheHitRatio equals: 0.
	self assert: metrics objectRecordsWritten equals: 1.
	self assert: metrics metaRecordsRead equals: 0.
	self assert: metrics metaRecordsWritten equals: 3.
	txn2 := soil newTransaction.
	txn2 root.
	txn2 commit.
	self assert: metrics transactionsCreated equals: 2.
	self assert: metrics transactionsCommittedWrite equals: 1.
	self assert: metrics transactionsCommittedReadOnly equals: 1.
	"written clusters are cached so there should be no reads"
	self assert: metrics objectRecordsRead equals: 0.
	"instead there is one record read for the root"
	self assert: metrics objectRecordCacheHits equals: 1.
	self assert: metrics objectRecordCacheMisses equals: 0.
	self assert: metrics objectRecordCacheHitRatio equals: 1.

	self assert: metrics objectRecordsWritten equals: 1.
	"written clusters are cached so there should be no reads"
	self assert: metrics metaRecordsRead equals: 0.
	"instead the meta cache should have three hits (three classes in root)"
	self assert: metrics metaRecordCacheHits equals: 3.
	self assert: metrics metaRecordCacheMisses equals: 0.
	self assert: metrics metaRecordCacheHitRatio equals: 1.
	self assert: metrics metaRecordsWritten equals: 3.
	
	"test some more metrics here"
	self assert: metrics objectRecordCacheMaximumSize equals: 1000.
	self assert: metrics metaRecordCacheMaximumSize equals: 1000.
	self assert: metrics metaRecordCacheSize equals: 3.
	self assert: metrics objectRecordCacheSize equals: 1.
	self assert: metrics objectRecordCacheTotalWeight equals: 1.


]

{ #category : #tests }
SoilTest >> testMigrationFull [
	| txn |
	soil fabric applicationMigrationClass: SoilTestApplicationMigrationFull.
	soil newApplicationMigration migrate.
	txn := soil newTransaction. 
	self assert: (txn root at: #four) equals: 4.
	txn abort.
]

{ #category : #tests }
SoilTest >> testMigrationHalf [
	| txn |
	soil fabric applicationMigrationClass: SoilTestApplicationMigrationHalf.
	soil newApplicationMigration migrate.
	txn := soil newTransaction. 
	self assert: (txn root at: #two) equals: 2.
	self deny: (txn root includesKey: #three).
	txn abort.
]

{ #category : #tests }
SoilTest >> testMigrationHalfForced [
	| txn |
	soil fabric applicationMigrationClass: SoilTestApplicationMigrationHalf.
	soil newApplicationMigration useAll; migrate.
	txn := soil newTransaction. 
	self assert: (txn root at: #four) equals: 4.
	txn abort.
]

{ #category : #tests }
SoilTest >> testMigrationKeepsVersionsBeforeFailingOne [
	| txn |
	soil fabric applicationMigrationClass: SoilTestApplicationMigrationFailing.
	self should: [ soil newApplicationMigration migrate ] raise: Error.
	"the versions applied before the failing one keep their commit and the
	persistent version stops right before it, so a later run resumes there"
	self assert: soil control applicationVersion equals: 2.
	txn := soil newTransaction.
	self assert: (txn root at: #two) equals: 2.
	self deny: (txn root includesKey: #three).
	txn abort.
	self assert: soil newApplicationMigration needsMigration
]

{ #category : #tests }
SoilTest >> testMigrationStopsAtNonAutoVersionAndKeepsNeedingIt [
	soil fabric applicationMigrationClass: SoilTestApplicationMigrationHalf.
	soil newApplicationMigration migrate.
	"the run stops before the version that is not applied automatically. The
	database must not look fully migrated afterwards, the target is still the
	highest version there is"
	self assert: soil control applicationVersion equals: 2.
	self assert: soil newApplicationMigration needsMigration.
	self assert: soil newApplicationMigration targetVersion equals: 4
]

{ #category : #tests }
SoilTest >> testMigrationToGivenTargetVersion [
	| migration txn |
	soil fabric applicationMigrationClass: SoilTestApplicationMigrationFull.
	migration := soil newApplicationMigration 
		targetVersion: 2; 
		yourself.
	self assert: migration maxVersion equals: 4.
	migration migrate.
	self assert: soil control applicationVersion equals: 2.
	self deny: migration needsMigration.
	txn := soil newTransaction.
	self assert: (txn root at: #two) equals: 2.
	self deny: (txn root includesKey: #three).
	txn abort
]

{ #category : #tests }
SoilTest >> testMigrationToVersionArmedOnTheClass [
	[ SoilTestApplicationMigrationFull targetVersion: 2.
	  soil fabric applicationMigrationClass: SoilTestApplicationMigrationFull.
	  self assert: soil newApplicationMigration targetVersion equals: 2.
	  "the armed version is held per class, arming one must not arm another"
	  self assert: SoilTestApplicationMigrationHalf targetVersion equals: 4.
	  soil migrateApplication.
	  self assert: soil control applicationVersion equals: 2.
	  self deny: soil newApplicationMigration needsMigration ]
		ensure: [ SoilTestApplicationMigrationFull targetVersion: nil ].
	self assert: SoilTestApplicationMigrationFull targetVersion equals: 4
]

{ #category : #tests }
SoilTest >> testMigrationVersionsAfterAppliedNonAutoVersion [
	soil fabric applicationMigrationClass: SoilTestApplicationMigrationHalf.
	soil control applicationVersion: 3.
	"version 3 is not applied automatically, but it is applied. It must not
	block the versions behind it"
	self assertCollection: soil newApplicationMigration availableVersions hasSameElements: #( 4 )
]

{ #category : #tests }
SoilTest >> testMigrationVersionsFull [
	soil fabric applicationMigrationClass: SoilTestApplicationMigrationFull.
	self assertCollection: soil newApplicationMigration availableVersions hasSameElements: #( 1 2 3 4 ).
	
	soil control applicationVersion: 2.
	self assertCollection: soil newApplicationMigration availableVersions hasSameElements: #( 3 4 ).
	

]

{ #category : #tests }
SoilTest >> testMigrationVersionsHalf [
	soil fabric applicationMigrationClass: SoilTestApplicationMigrationHalf.
	self assertCollection: soil newApplicationMigration availableVersions hasSameElements: #( 1 2 ).
	
	soil control applicationVersion: 2.
	self assertCollection: soil newApplicationMigration availableVersions hasSameElements: #( ).
	
	self assertCollection: (soil newApplicationMigration forceMigration: true;availableVersions) hasSameElements: #( 3 4 ).
	
	

]

{ #category : #tests }
SoilTest >> testPrintString [

	self
		assert: soil printString
		equals: 'Soil [0] ' , soil path pathString
]

{ #category : #tests }
SoilTest >> testPrintStringAfterCommit [

	soil newTransaction
		root: Object new;
		commit.

	self
		assert: soil printString
		equals: 'Soil [1] ' , soil path pathString
]

{ #category : #tests }
SoilTest >> testPrintStringWhenClosed [

	soil close.

	self
		assert: soil printString
		equals: 'Soil [closed] ' , soil path pathString
]

{ #category : #tests }
SoilTest >> testRootSendingClass [
	"We have a root in a Dictionary and that object overrides #= that checks using #class.
	This tests that the proxy forwards #class correctly"

	| tx collection objectUsingClassinQueals |
	self skip.
	tx := soil newTransaction.
	collection := OrderedCollection new.
	tx root: collection.
	objectUsingClassinQueals := RBComment with:
		                            (RBCommentToken
			                             value: 'Some sample text'
			                             start: 5
			                             stop: 21).
	tx makeRoot: objectUsingClassinQueals.
	collection add: objectUsingClassinQueals.
	tx markDirty: objectUsingClassinQueals.
	tx markDirty: collection.
	tx commit.

	"now lets try to remove the object in a new transaction, note that the #remove uses #= which sends #class"
	tx := soil newTransaction.
	tx root remove: objectUsingClassinQueals.
	tx commit
]

{ #category : #tests }
SoilTest >> testSerializingClassDescription [
	| obj bytes obj2 stream transaction registry |
	obj :=  { #C -> (SoilBehaviorDescription for: SOTestClusterAlwaysRoot ) } asDictionary.
	stream := ByteArray new writeStream.
	registry := SoilStandaloneObjectRegistry new.
	transaction := soil newTransaction.
	SoilSerializer new
		soil: soil;
		transaction: transaction;
		stream: stream; 
		externalObjectRegistry: registry;
		serialize: obj.
	bytes := stream contents.
	obj2 := SoilMaterializer new 
		soil: soil;
		transaction: transaction;
		externalObjectRegistry: registry;
		stream: bytes readStream;
		materialize.
	self assert: (obj2 at: #C) class equals: SoilBehaviorDescription   
	
]

{ #category : #tests }
SoilTest >> testSerializingRootOneCluster [
	| tx tx2 materializedRoot |
	tx := soil newTransaction.
	tx root: self simpleGraph.
	tx commit.
	tx2 := soil newTransaction.
	materializedRoot := tx2 root.
	self assert: materializedRoot nested reference class equals: SoilTestClusterRoot  
	
]

{ #category : #tests }
SoilTest >> testSerializingRootTwoCluster [
	| tx tx2 materializedRoot graph |
	tx := soil newTransaction.
	graph := self simpleGraph.
	tx makeRoot: graph nested reference. 
	tx root: graph. 
	tx basicCommit.
	tx2 := soil newTransaction.
	materializedRoot := tx2 root.
	self assert: materializedRoot nested reference objectIsNotLoaded.
	self assert: materializedRoot nested reference isSoilProxy.
	self assert: materializedRoot nested reference nested label equals: 'nested under cluster'.	
]

{ #category : #tests }
SoilTest >> testSerializingToSavedRoot [
	"Close each database before opening the next. Three writable handles on one
	database at the same time only works where the platform tolerates it - Windows
	refuses the second open of the control file, and the two extra instances were
	never closed either way."

	| tx theRoot modelMap modelName theModel tx2 soil2 tx3 soil3 materializedRoot materializedModelMap |
	tx := soil newTransaction.
	theRoot := Dictionary new.
	tx root: theRoot.
	tx commit.
	soil close.
	soil := nil.
	soil2 := (Soil path: self path) open.
	[ tx2 := soil2 newTransaction.
	  theRoot := tx2 root.
	  theModel := self simpleGraph.
	  modelName := theModel class name.
	  modelMap := Dictionary new.
	  theRoot at: modelName put: modelMap.
	  tx2 markDirty: theRoot.
	  tx2 makeRoot: modelMap.
	  modelMap at: 'foo' put: theModel.
	  tx2 commit ]
		ensure: [ soil2 close ].
	soil3 := (Soil path: self path) open.
	[ tx3 := soil3 newTransaction.
	  materializedRoot := tx3 root.
	  materializedModelMap := materializedRoot at: modelName.
	  self assert: materializedModelMap isSoilProxy.
	  self assert: materializedModelMap soilRealObject class equals: Dictionary.
	  self assert: (materializedModelMap soilRealObject at: 'foo') class equals: SoilTestGraphRoot.
	  self assert: (materializedModelMap soilRealObject at: 'foo') nested reference nested label equals: 'nested under cluster' ]
		ensure: [ soil3 close ]
]

{ #category : #tests }
SoilTest >> testSetupMetaRecords [ 
	soil setup 
		cacheMetaRecords: 100.
	self assert: soil objectRepository metaSegment class equals: SoilCachedObjectSegment.
	self assert: soil objectRepository metaSegment cache maximumWeight equals: 100.
	self assert: soil objectRepository firstSegment class equals: SoilObjectSegment 
]

{ #category : #tests }
SoilTest >> testSetupObjectRecords [ 
	soil setup 
		cacheObjectRecords: 1000.
	self assert: soil objectRepository firstSegment class equals: SoilCachedObjectSegment.
	self assert: soil objectRepository firstSegment cache maximumWeight equals: 1000.
	self assert: soil objectRepository metaSegment class equals: SoilObjectSegment 
]

{ #category : #tests }
SoilTest >> testUpdatingPersistentObject [
	| tx updateTx persistedRoot readTx root3 |
	tx := soil newTransaction.
	tx root: self simpleGraph.
	tx commit.
	updateTx := soil newTransaction.
	persistedRoot := updateTx root.
	persistedRoot nested reference nested label: 'update nested under cluster'.
	updateTx markDirty: persistedRoot.
	updateTx commit.
	readTx := soil newTransaction.
	root3 := readTx root.
	self assert: root3 nested reference nested label equals: 'update nested under cluster' 
	
]
