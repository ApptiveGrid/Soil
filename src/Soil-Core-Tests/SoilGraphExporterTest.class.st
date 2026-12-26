Class {
	#name : #SoilGraphExporterTest,
	#superclass : #TestCase,
	#instVars : [
		'soil',
		'targetSoil',
		'migrationClass'
	],
	#category : #'Soil-Core-Tests-Visitor'
}

{ #category : #private }
SoilGraphExporterTest >> entryIdsOf: aDictionary [
	"the object ids an index holds, read from the index and not through the values - a
	value is answered as a proxy, and two proxies for the same record are not identical"
	| ids |
	ids := OrderedCollection new.
	aDictionary index newIterator associationsDo: [ :each |
		ids add: each value asSoilObjectId ].
	^ ids asArray
]

{ #category : #running }
SoilGraphExporterTest >> exportLeavingOutTwoObjects [
	"a graph of three objects where two are left out of the export and named, so that the
	importing side supplies its own objects for them. Answers the stream."

	| tx exportTx root |
	tx := soil newTransaction.
	root := SoilTestGraphRoot new
		nested: (Array
			with: (SoilTestGraphRoot new nested: 'source first'; yourself)
			with: (SoilTestGraphRoot new nested: 'source second'; yourself));
		yourself.
	tx root: root.
	root nested do: [ :each | tx makeRoot: each ].
	tx commit.

	exportTx := soil newTransaction.
	^ [ ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			replaceObject: (exportTx root nested first) as: #first;
			replaceObject: (exportTx root nested second) as: #second;
			yourself)
				stream: stream;
				export ] ]
		ensure: [ exportTx abort ]
]

{ #category : #running }
SoilGraphExporterTest >> fileSizes [
	"what the source database is made of right now - enough to tell whether anything
	wrote to it"
	^ ((self path allChildren select: #isFile) collect: [ :each |
		   each fullName -> each size ]) asArray sort: [ :a :b | a key <= b key ]
]

{ #category : #private }
SoilGraphExporterTest >> importTheNextShapeOverALaterCommit [
	"what a space import did to 69fdb5e3: the target wrote the first shape of a class at a
	commit after others, the class moved on in the image, and the import brought the new
	shape. The importer writes it as the next version of the description under its own
	number, 2, and the version before it carries the number of its commit, which is
	higher. Answers the id of the description"
	| tx bytes exportTx targetTx descriptionId chain |
	targetSoil := Soil createOnPath: self targetPath.
	#( #first #second ) do: [ :label |
		tx := targetSoil newTransaction.
		tx root: (SoilTestNestedObject new label: label; yourself).
		tx commit ].
	tx := targetSoil newTransaction.
	tx root: (migrationClass new
		instVarNamed: #one put: 'native-one';
		instVarNamed: #two put: 'native-two';
		instVarNamed: #three put: 'native-three';
		yourself).
	tx commit.

	migrationClass := (SoilBaseTestObject << #SOGraphExportMigrationObject
		layout: FixedLayout;
		slots: { #one. #three. #two };
		package: self class package name) install.
	tx := soil newTransaction.
	tx root: (migrationClass new
		instVarNamed: #one put: 1;
		instVarNamed: #two put: 2;
		instVarNamed: #three put: 3;
		yourself).
	tx commit.
	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				stream: stream;
				export ].
	exportTx abort.

	targetTx := targetSoil newTransaction.
	(SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself) import.
	targetTx commit.

	descriptionId := targetSoil behaviorRegistry
		nameAt: migrationClass soilBehaviorIdentifier
		ifAbsent: [ nil ].
	chain := targetSoil objectRepository metaSegment allVersionsAt: descriptionId index.
	self assert: chain size equals: 2.
	self assert: chain first version < chain last version.
	^ descriptionId
]

{ #category : #accessing }
SoilGraphExporterTest >> path [
	^ 'soil-tests' asFileReference
]

{ #category : #running }
SoilGraphExporterTest >> setUp [
	super setUp.
	"a target database left behind by a test whose tearDown did not get through would
	make every later test here fail on an existing directory, and the one real failure
	would arrive as a page of them"
	(Soil path: self targetPath) destroy.
	soil := Soil path: self path.
	soil
		destroy;
		initializeFilesystem.
	migrationClass := (SoilBaseTestObject << #SOGraphExportMigrationObject
		layout: FixedLayout;
		slots: { #one. #two. #three };
		package: self class package name) install
]

{ #category : #accessing }
SoilGraphExporterTest >> targetPath [
	^ self path, #target
]

{ #category : #running }
SoilGraphExporterTest >> targetWithTwoStandIns [
	"two objects in a fresh target database, to stand in for the ones the export left out.
	Answers the transaction to import into, with the stand-ins as its root."

	| tx |
	targetSoil := Soil createOnPath: self targetPath.
	tx := targetSoil newTransaction.
	tx root: (Array
		with: (SoilTestGraphRoot new nested: 'target first'; yourself)
		with: (SoilTestGraphRoot new nested: 'target second'; yourself)).
	tx root do: [ :each | tx makeRoot: each ].
	tx commit.
	^ targetSoil newTransaction
]

{ #category : #running }
SoilGraphExporterTest >> tearDown [
	migrationClass ifNotNil: [
		migrationClass removeFromSystem ].
	super tearDown.
	soil ifNotNil: [
		soil close ].
	targetSoil ifNotNil: [
		targetSoil
			close;
			destroy ]
]

{ #category : #tests }
SoilGraphExporterTest >> testACutOfAnImportedDescriptionChainIsRefused [
	"the cut the check offered for 69fdb5e3, chosen after all - a finding keeps the actions
	it offered, in the metabase for one. Objects name a version of a description by its
	number: cut after version 2, the object written with version 1 could not be read"
	| descriptionId segment repair tx |
	descriptionId := self importTheNextShapeOverALaterCommit.
	segment := targetSoil objectRepository metaSegment.
	repair := (SoilRepairVisitor on: targetSoil)
		repair: { SoilCutVersionChain
			segment: 0
			index: descriptionId index
			position: (segment allVersionsAt: descriptionId index) first position };
		yourself.
	self assert: repair repaired isEmpty.
	self assert: repair failed size equals: 1.
	self assert: (segment allVersionsAt: descriptionId index) size equals: 2.
	tx := targetSoil newTransaction.
	self assert: (tx root instVarNamed: #two) equals: 'native-two'.
	tx abort
]

{ #category : #tests }
SoilGraphExporterTest >> testAMigrationCanDropAClusterRoot [
	"A migration that answers nil leaves the object behind: it does not go into the
	stream, and what pointed at it points at nil in the target."

	| tx bytes exportTx importer targetTx root imported |
	tx := soil newTransaction.
	root := SoilPersistentDictionary new.
	tx root: root.
	root at: #dropped put: (SoilTestGraphRoot new nested: 'secret'; yourself).
	root at: #kept put: (SoilTestNestedObject new
		label: 'kept';
		reference: (root at: #dropped);
		yourself).
	tx commit.

	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				migrate: SoilTestGraphRoot to: [ :each | nil ];
				stream: stream;
				export ].
	exportTx abort.
	self deny: (bytes asString includesSubstring: 'secret').

	targetSoil := Soil createOnPath: self targetPath.
	targetTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself.
	importer import.
	"the dictionary answers proxies, and #yourself reads through them"
	imported := importer importedObjects first.
	self assert: (imported at: #kept) yourself label equals: 'kept'.
	self assert: (imported at: #kept) yourself reference yourself isNil.
	targetTx commit
]

{ #category : #tests }
SoilGraphExporterTest >> testAMigrationCanDropAnEmbeddedObject [
	"An embedded object that a migration drops becomes nil where it was, and each
	reference to it is nil. Nothing after it moves: an object referenced twice behind
	it still arrives as one."

	| tx bytes exportTx importer targetTx root secret shared imported |
	tx := soil newTransaction.
	root := SoilPersistentDictionary new.
	tx root: root.
	secret := SoilTestNestedObject new label: 'secret'; yourself.
	shared := OrderedCollection with: 'shared'.
	root at: #holder put: (SoilTestGraphRoot new
		nested: { secret. shared. shared. secret };
		yourself).
	tx commit.

	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				migrate: SoilTestNestedObject to: [ :each | nil ];
				stream: stream;
				export ].
	exportTx abort.
	self deny: (bytes asString includesSubstring: 'secret').

	targetSoil := Soil createOnPath: self targetPath.
	targetTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself.
	importer import.
	imported := (importer importedObjects first at: #holder) yourself nested.
	self assert: imported size equals: 4.
	self assert: imported first isNil.
	self assert: imported fourth isNil.
	self assert: imported second asArray equals: #( 'shared' ).
	self assert: imported second identicalTo: imported third.
	targetTx commit
]

{ #category : #tests }
SoilGraphExporterTest >> testAMigrationCannotIntroduceANewClusterRoot [
	"A migration may hand back another object, but everything it points at has to be
	something the source database already knows. An object made while exporting gets its
	object id when a transaction commits, and an export commits nothing, so it would be
	written as a reference to index 0 - a reference the importer has nothing to look up
	for. The exporter says that where the migration is instead of letting the record
	refuse it later without naming a cause."

	| tx exportTx root kept |
	tx := soil newTransaction.
	root := SoilPersistentDictionary new.
	tx root: root.
	kept := SoilPersistentDictionary new.
	root at: #kept put: kept.
	kept at: 1 put: (SoilTestGraphRoot new nested: 'one'; yourself).
	tx commit.

	exportTx := soil newTransaction.
	self
		should: [
			ByteArray streamContents: [ :stream |
				(SoilGraphExporter new
					transaction: exportTx;
					addObject: exportTx root;
					yourself)
						migrateObject: (exportTx root at: #kept)
						to: [ :each |
							"a persistent dictionary makes a cluster root of every value it is
							handed, so this one is new and has no object id"
							each copy
								at: 2 put: (SoilTestGraphRoot new nested: 'made up'; yourself);
								yourself ];
						stream: stream;
						export ] ]
		raise: SoilUnsupportedError.
	exportTx abort
]

{ #category : #tests }
SoilGraphExporterTest >> testAMigrationForOneObjectLeavesTheOthersAlone [
	"#migrate:to: speaks for every instance of a class, which is no help when one object of
	that class has to be exported differently from its siblings - a dictionary that is to
	travel without some of its entries, say. #migrateObject:to: names the one cluster; it
	keeps its object id, so everything pointing at it still does.

	Taking entries out is the whole of what such a migration can do to a persistent
	dictionary: anything put in would be a new cluster root, see
	testAMigrationCannotIntroduceANewClusterRoot."

	| tx bytes exportTx importer targetTx root thinned untouched imported |
	tx := soil newTransaction.
	root := SoilPersistentDictionary new.
	tx root: root.
	thinned := SoilPersistentDictionary new.
	untouched := SoilPersistentDictionary new.
	root
		at: #thinned put: thinned;
		at: #untouched put: untouched.
	thinned
		at: 1 put: (SoilTestGraphRoot new nested: 'goes'; yourself);
		at: 2 put: (SoilTestGraphRoot new nested: 'stays'; yourself).
	untouched at: 1 put: (SoilTestGraphRoot new nested: 'stays too'; yourself).
	tx commit.

	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				migrateObject: (exportTx root at: #thinned)
				to: [ :each | each copy removeKey: 1; yourself ];
				stream: stream;
				export ].
	exportTx abort.

	targetSoil := Soil createOnPath: self targetPath.
	targetTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself.
	importer import.
	imported := importer importedObjects first.
	self assert: (imported at: #thinned) keys asSortedCollection asArray equals: #( 2 ).
	self assert: (imported at: #thinned) values anyOne nested equals: 'stays'.
	self assert: (imported at: #untouched) size equals: 1.
	self assert: (imported at: #untouched) values anyOne nested equals: 'stays too'.
	targetTx commit
]

{ #category : #tests }
SoilGraphExporterTest >> testAMigrationKeepsWhatPointsBackAtTheClusterRoot [
	"The serializer knows the cluster root by identity: it is written first, and whatever
	points at it later becomes an internal reference. A migration hands back another
	object as the root - a copy, typically - while an object embedded in the cluster still
	points at the one it replaced. That one has to stand for the root as well, or it is
	written a second time and the import builds a second object out of it."

	| tx bytes exportTx importer targetTx root holder imported |
	tx := soil newTransaction.
	root := SoilPersistentDictionary new.
	tx root: root.
	holder := SoilTestNestedObject new label: 'original'; yourself.
	"the array is embedded in the cluster of the holder and points back at it"
	holder reference: (Array with: holder).
	root at: #holder put: holder.
	tx commit.

	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				migrateObject: (exportTx root at: #holder)
				to: [ :each | each copy label: 'migrated'; yourself ];
				stream: stream;
				export ].
	exportTx abort.

	targetSoil := Soil createOnPath: self targetPath.
	targetTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself.
	importer import.
	"the dictionary answers a proxy, and a proxy is never identical to what it stands for"
	imported := (importer importedObjects first at: #holder) yourself.
	self assert: imported label equals: 'migrated'.
	self
		assert: imported reference first == imported
		description: 'what was pointed back at the cluster root arrived as a second object'.
	targetTx commit
]

{ #category : #tests }
SoilGraphExporterTest >> testAMigrationOfAClassReachesWhatIsEmbeddedInACluster [
	"#migrate:to: speaks for every object of a class, not only for the ones that are the
	root of a cluster. An object embedded in another cluster is replaced as well, what
	points at it twice arrives at one replacement, and what the replacement points back
	at is still the root."

	| tx bytes exportTx importer targetTx root holder nested imported |
	tx := soil newTransaction.
	root := SoilPersistentDictionary new.
	tx root: root.
	holder := SoilTestGraphRoot new.
	nested := SoilTestNestedObject new
		label: 'original';
		reference: holder;
		yourself.
	holder nested: (Array with: nested with: nested).
	root at: #holder put: holder.
	tx commit.

	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				migrate: SoilTestNestedObject
				to: [ :each | each copy label: 'migrated'; yourself ];
				stream: stream;
				export ].
	exportTx abort.

	targetSoil := Soil createOnPath: self targetPath.
	targetTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself.
	importer import.
	"the dictionary answers a proxy, and a proxy is never identical to what it stands for"
	imported := (importer importedObjects first at: #holder) yourself.
	self assert: imported nested first label equals: 'migrated'.
	self assert: imported nested first identicalTo: imported nested second.
	self assert: imported nested first reference identicalTo: imported.
	targetTx commit
]

{ #category : #tests }
SoilGraphExporterTest >> testASkippedIndexImportedIntoTheSameDatabaseLeavesTheSourceItsEntries [
	"A skipped index arrives with its sizes and no entries - a space copied without its
	rows. Created under the source's id, the empty index replaced the source's, and the
	source lost every row it had (alpha, 2026-09-26)."

	| tx sourceIds exportTx bytes importTx importer copyOid reopened source copy |
	tx := soil newTransaction.
	tx root: SoilPersistentDictionary new.
	tx root at: #rows put: (SoilSkipListDictionary new
		keySize: 10;
		maxLevel: 8;
		yourself).
	(tx root at: #rows)
		at: 1 put: (SoilTestGraphRoot new nested: 'first'; yourself);
		at: 2 put: (SoilTestGraphRoot new nested: 'second'; yourself).
	tx commit.
	tx := soil newTransaction.
	sourceIds := self entryIdsOf: (tx root at: #rows).
	tx abort.

	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: (exportTx root at: #rows);
			skipIndexes: { exportTx root at: #rows };
			yourself)
				stream: stream;
				export ].
	exportTx abort.

	importTx := soil newTransaction.
	importer := SoilGraphImporter new
		transaction: importTx;
		stream: bytes readStream;
		yourself.
	importer import.
	copyOid := importTx objectIdOf: importer importedObjects first.
	importTx root at: #copy put: importer importedObjects first.
	importTx commit.

	soil close.
	reopened := Soil openOnPath: self path.
	soil := reopened.
	tx := reopened newTransaction.
	source := tx root at: #rows.
	copy := tx objectWithId: copyOid.
	self deny: copy id equals: source id.
	self assert: (self entryIdsOf: source) equals: sourceIds.
	self assert: copy isEmpty.
	tx abort
]

{ #category : #tests }
SoilGraphExporterTest >> testAnExportCommittedWithItsTransactionLeavesTheSourceAsItIs [
	"An export raises a cluster whose behavior version is behind to the current shape - for
	the stream. The source keeps the shape it has. A copy runs in the transaction of the
	request that asked for it, and that transaction commits: raising the source in passing
	wrote every outdated record of a space again, ten thousand rows of one grid on alpha
	(2026-09-26), for nothing the copy needed."

	| tx before exportTx bytes targetTx importer imported |
	tx := soil newTransaction.
	tx root: (OrderedCollection with: (migrationClass new
		instVarNamed: #one put: 'behind';
		yourself)).
	tx makeRoot: tx root first.
	tx commit.
	migrationClass := (SoilBaseTestObject << #SOGraphExportMigrationObject
		layout: FixedLayout;
		slots: { #one. #two. #three. #four };
		package: self class package name) install.
	tx := soil newTransaction.
	tx root add: (migrationClass new instVarNamed: #one put: 'current'; yourself).
	tx markDirty: tx root.
	tx makeRoot: tx root last.
	tx commit.

	before := self fileSizes.
	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				stream: stream;
				export ].
	exportTx commit.
	self assert: self fileSizes equals: before.

	"and the stream carries the raised shape all the same"
	targetSoil := Soil createOnPath: self targetPath.
	targetTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself.
	importer import.
	imported := importer importedObjects first.
	self assert: (imported first instVarNamed: #one) equals: 'behind'.
	self assert: (imported first instVarNamed: #four) isNil.
	self assert: (imported second instVarNamed: #one) equals: 'current'.
	targetTx commit
]

{ #category : #tests }
SoilGraphExporterTest >> testAnImportHandsOutIdsUnderTheCommitSemaphore [
	"An import counts its ids on from the last index of each segment and writes its
	records straight into the segments. A commit hands out ids from the same counter.
	Unless the import does that where every commit does - inside the database's commit
	semaphore - a commit in between is given the ids the import is about to write, and
	whatever it created is overwritten without a word. The importer here is held after
	it took its ids, and the commit has to wait for it."

	| tx exportTx bytes targetTx other importer imported committed |
	tx := soil newTransaction.
	tx root: SoilPersistentDictionary new.
	tx root at: #exported put: (SoilTestGraphRoot new nested: 'imported'; yourself).
	tx commit.
	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: (exportTx root at: #exported);
			yourself)
				stream: stream;
				export ].
	exportTx abort.

	targetSoil := Soil createOnPath: self targetPath.
	tx := targetSoil newTransaction.
	tx root: SoilPersistentDictionary new.
	"the target knows the class already, so only the data segment is contested"
	tx root at: #known put: (SoilTestGraphRoot new nested: 'known'; yourself).
	tx commit.

	targetTx := targetSoil newTransaction.
	importer := SoilTestGatedGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself.
	imported := Semaphore new.
	committed := Semaphore new.
	other := targetSoil newTransaction.
	other root at: #meanwhile put: (SoilTestGraphRoot new nested: 'committed meanwhile'; yourself).
	[ [ importer import ] ensure: [ imported signal ] ] fork.
	[
		self assert: (self wait: importer arrived upTo: 5 seconds) description: 'the import did not start'.
		[ other commit. committed signal ] fork.
		self
			deny: (self wait: committed upTo: 300 milliSeconds)
			description: 'a commit handed out ids while an import was under way' ]
		ensure: [ importer proceed signal ].
	self assert: (self wait: imported upTo: 5 seconds) description: 'the import did not finish'.
	self assert: (self wait: committed upTo: 5 seconds) description: 'the commit did not finish'.
	targetTx commit.

	tx := targetSoil newTransaction.
	self assert: (tx root at: #meanwhile) yourself nested equals: 'committed meanwhile'.
	tx abort
]

{ #category : #tests }
SoilGraphExporterTest >> testAnImportIntoTheSameDatabaseGivesTheIndexAnIdOfItsOwn [
	"Copying into the database the export came from is what copying a space inside one
	user is. The index arrived under the id of the one it was exported from, and creating
	it under that id put the copy's index where the source's was: from then on both read
	the same file, and the source's entries pointed at the copy's objects (alpha,
	2026-09-26). The copy gets an index of its own, and the source keeps what it had - also
	after the database is closed and opened again."

	| tx sourceIds exportTx bytes importTx importer copyOid reopened source copy |
	tx := soil newTransaction.
	tx root: SoilPersistentDictionary new.
	tx root at: #rows put: (SoilSkipListDictionary new
		keySize: 10;
		maxLevel: 8;
		yourself).
	(tx root at: #rows)
		at: 1 put: (SoilTestGraphRoot new nested: 'first'; yourself);
		at: 2 put: (SoilTestGraphRoot new nested: 'second'; yourself).
	tx commit.
	tx := soil newTransaction.
	sourceIds := self entryIdsOf: (tx root at: #rows).
	tx abort.

	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: (exportTx root at: #rows);
			yourself)
				stream: stream;
				export ].
	exportTx abort.

	importTx := soil newTransaction.
	importer := SoilGraphImporter new
		transaction: importTx;
		stream: bytes readStream;
		yourself.
	importer import.
	copyOid := importTx objectIdOf: importer importedObjects first.
	importTx root at: #copy put: importer importedObjects first.
	importTx commit.

	soil close.
	reopened := Soil openOnPath: self path.
	soil := reopened.
	tx := reopened newTransaction.
	source := tx root at: #rows.
	copy := tx objectWithId: copyOid.
	self deny: copy id equals: source id.
	self assert: (self entryIdsOf: source) equals: sourceIds.
	self assert: (copy at: 1) nested equals: 'first'.
	self assert: (copy at: 2) nested equals: 'second'.
	self assert: ((self entryIdsOf: copy) noneSatisfy: [ :each | sourceIds includes: each ]).
	tx abort
]

{ #category : #tests }
SoilGraphExporterTest >> testAnImportLeavesASegmentItGaveNoIdsAlone [
	"what failed a space copy on production: a second Soil instance on the target's files
	committed a class new to the target, which raised the meta segment's index on disk past
	the value the first instance holds in memory. An import through the first instance that
	brings no new class hands out no id in the meta segment, and writing the unchanged index
	back made #validateLastObjectIndex: refuse it with SoilInvalidSegmentIndex"

	| tx bytes exportTx other targetTx importer importedOid metaIndex |
	tx := soil newTransaction.
	tx root: (migrationClass new
		instVarNamed: #one put: 1;
		instVarNamed: #two put: 2;
		instVarNamed: #three put: 3;
		yourself).
	tx commit.
	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				stream: stream;
				export ].
	exportTx abort.

	"the target knows the class already, so the import brings nothing new to its meta segment"
	targetSoil := Soil createOnPath: self targetPath.
	tx := targetSoil newTransaction.
	tx root: (migrationClass new
		instVarNamed: #one put: 'native-one';
		instVarNamed: #two put: 'native-two';
		instVarNamed: #three put: 'native-three';
		yourself).
	tx commit.

	other := Soil openOnPath: self targetPath.
	[ tx := other newTransaction.
	  tx root: (SoilTestNestedObject new label: #other; yourself).
	  tx commit ]
		ensure: [ other close ].
	metaIndex := targetSoil objectRepository metaSegment lastObjectIndex.

	targetTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself.
	importer import.
	importedOid := targetTx objectIdOf: importer importedObjects first.
	targetTx commit.

	self
		assert: targetSoil objectRepository metaSegment lastObjectIndex
		equals: metaIndex.
	tx := targetSoil newTransaction.
	self assert: ((tx objectWithId: importedOid) instVarNamed: #one) equals: 1.
	self assert: ((tx objectWithId: importedOid) instVarNamed: #three) equals: 3.
	tx abort
]

{ #category : #tests }
SoilGraphExporterTest >> testAnImportedNextShapeIsNoBrokenVersionChain [
	"in 69fdb5e3 the check took the chain of a description an import had extended for
	broken, because the version before it carries the higher record version, and offered
	to cut it. In the meta segment the record version does not order a chain"
	| tracker |
	self importTheNextShapeOverALaterCommit.
	tracker := SoilDatabaseConsistencyTracker new.
	SoilTrackingVisitor new
		addTracker: tracker;
		track: targetSoil.
	self assert: (tracker findings noneSatisfy: [ :each | each class = SoilBrokenVersionChain ])
]

{ #category : #tests }
SoilGraphExporterTest >> testAnOlderExportIsAConflictUnlessItIsAskedFor [
	"The counterpart of testImportOfAShapeTheTargetKnowsAsAnOlderVersion: the same stream,
	the same target, without #acceptExportsFromOlderVersions.

	By default what arrives counts as the newest shape of its class - either the one the
	target already holds or the next version. This stream is neither: the class moved on
	after the export and the target wrote that newer shape, so the arriving one sits behind
	both. It is refused instead of being filed under the version it resembles, and the
	error names both shapes."

	| tx bytes exportTx importer targetTx |
	targetSoil := Soil createOnPath: self targetPath.
	tx := targetSoil newTransaction.
	tx root: (migrationClass new instVarNamed: #one put: 'native-one'; yourself).
	tx commit.

	tx := soil newTransaction.
	tx root: (migrationClass new
		instVarNamed: #one put: 1;
		instVarNamed: #two put: 2;
		instVarNamed: #three put: 3;
		yourself).
	tx commit.
	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				stream: stream;
				export ].
	exportTx abort.

	migrationClass := (SoilBaseTestObject << #SOGraphExportMigrationObject
		layout: FixedLayout;
		slots: { #one. #three. #two };
		package: self class package name) install.
	targetTx := targetSoil newTransaction.
	targetTx root: (migrationClass new instVarNamed: #one put: 'newer-one'; yourself).
	targetTx commit.

	targetTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself.
	self should: [ importer import ] raise: SoilBehaviorShapeConflict.
	targetTx abort
]

{ #category : #tests }
SoilGraphExporterTest >> testExportCarriesABTreeDictionary [
	"it arrives as a BTree and not as a skip list, with its key size and all entries but the
	removed one. The index has several levels of pages, and can be changed after the import"
	| tx bytes exportTx importer targetTx imported |
	tx := soil newTransaction.
	tx root: ((SoilIndexedDictionary newWithBackend: SoilBTree) keySize: 200; yourself).
	1 to: 1000 do: [ :n | tx root at: n put: (SoilTestGraphRoot new nested: n; yourself) ].
	tx commit.
	tx := soil newTransaction.
	tx root removeKey: 500.
	tx commit.

	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				stream: stream;
				export ].
	exportTx abort.

	targetSoil := Soil createOnPath: self targetPath.
	targetTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself.
	importer import.
	targetTx root: importer importedObjects first.
	targetTx commit.
	targetSoil close.
	targetSoil open.
	targetTx := targetSoil newTransaction.
	targetTx root at: 1001 put: (SoilTestGraphRoot new nested: 1001; yourself).
	targetTx commit.

	targetTx := targetSoil newTransaction.
	imported := targetTx root.
	self assert: imported index isBTree.
	self assert: imported index keySize equals: 200.
	self assert: imported size equals: 1000.
	self assert: (imported at: 500 ifAbsent: [ #absent ]) equals: #absent.
	(1 to: 1001) do: [ :n |
		n = 500 ifFalse: [ self assert: (imported at: n) nested equals: n ] ].
	targetTx abort
]

{ #category : #tests }
SoilGraphExporterTest >> testExportCarriesABTreeDictionaryWithoutItsEntries [
	"SoilBTreeDictionary is deprecated and travels like a SoilIndexedDictionary on a BTree"
	| tx bytes exportTx importer targetTx imported |
	tx := soil newTransaction.
	tx root: (SoilBTreeDictionary new keySize: 10; yourself).
	tx root at: 1 put: (SoilTestGraphRoot new nested: 'first'; yourself).
	tx commit.

	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			skipIndexes: { exportTx root };
			yourself)
				stream: stream;
				export ].
	exportTx abort.

	targetSoil := Soil createOnPath: self targetPath.
	targetTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself.
	importer import.
	imported := importer importedObjects first.
	self assert: imported index isBTree.
	self assert: imported index keySize equals: 10.
	self assert: imported isEmpty.
	targetTx commit
]

{ #category : #tests }
SoilGraphExporterTest >> testExportCarriesTheEntriesOfAnIndex [
	"Without #skipIndexes: the entries of an index go along, and their values are object
	ids - a SoilSkipListDictionary holding objects is what a grid's rows are in
	ApptiveGrid. The exporter used to take those values for raw bytes and died on
	#readStream; #skipIndexes: hid it, because a skipped index writes its sizes and no
	entries at all."

	| tx bytes exportTx importer targetTx imported dictionary |
	tx := soil newTransaction.
	dictionary := SoilSkipListDictionary new
		keySize: 10;
		maxLevel: 8;
		yourself.
	tx root: dictionary.
	dictionary
		at: 1 put: (SoilTestGraphRoot new nested: 'first'; yourself);
		at: 2 put: (SoilTestGraphRoot new nested: 'second'; yourself).
	tx commit.

	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				stream: stream;
				export ].
	exportTx abort.

	targetSoil := Soil createOnPath: self targetPath.
	targetTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself.
	importer import.
	imported := importer importedObjects first.

	"read before the commit: what the dictionary answers is a proxy, and it would fault
	against a transaction that is gone by the time the assertion looks at it"
	self assert: (imported at: 1) nested equals: 'first'.
	self assert: (imported at: 2) nested equals: 'second'.
	targetTx commit
]

{ #category : #tests }
SoilGraphExporterTest >> testExportImportWithoutReorderRoundTrips [
	"sanity check: the common case (no reorder ever happened) must keep working"

	| tx object bytes exportTx importer imported targetTx |
	object := migrationClass new
		instVarNamed: #one put: 1;
		instVarNamed: #two put: 2;
		instVarNamed: #three put: 3;
		yourself.
	tx := soil newTransaction.
	tx root: object.
	tx commit.

	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				stream: stream;
				export ].
	exportTx abort.

	targetSoil := Soil createOnPath: self targetPath.
	targetTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself.
	importer import.
	imported := importer importedObjects first.
	targetTx commit.

	self assert: (imported instVarNamed: #one) equals: 1.
	self assert: (imported instVarNamed: #two) equals: 2.
	self assert: (imported instVarNamed: #three) equals: 3
]

{ #category : #tests }
SoilGraphExporterTest >> testExportOfADictionaryHoldingASymbolRunsInAReadOnlyTransaction [
	"A dictionary that is written again during an export - here because a migration names
	the class of the object it sits in - does not know its transaction and makes its values cluster roots. A symbol
	among them was a write, and a read-only transaction refused it: copying a space
	whose page block has a property holding a symbol died on it (ApptiveGrid,
	AGCopyTest>>testCopySpaceWithBlock, 2026-09-26)."
	| tx readOnly exportTx bytes targetTx importer imported |
	tx := soil newTransaction.
	tx root: (migrationClass new
		instVarNamed: #one put: (SoilPersistentDictionary new
			at: #symbol put: #aSymbol;
			yourself);
		yourself).
	tx commit.
	soil close.
	soil := nil.

	readOnly := Soil path: self path.
	readOnly readOnly: true.
	readOnly open.
	[ exportTx := readOnly newReadOnlyTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			migrate: migrationClass to: [ :each | each copy ];
			yourself)
				stream: stream;
				export ].
	exportTx abort ]
		ensure: [ readOnly close ].

	targetSoil := Soil createOnPath: self targetPath.
	targetTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself.
	importer import.
	imported := importer importedObjects first.
	self assert: ((imported instVarNamed: #one) at: #symbol) equals: #aSymbol.
	targetTx commit
]

{ #category : #tests }
SoilGraphExporterTest >> testExportOfAFreshPersistentDictionaryRunsOnAReadOnlySource [
	"A SoilPersistentDictionary that does not know a transaction yet makes roots out of
	its values when it is serialized (#ensureValuesAreRoot). On a database opened
	read-only that used to be refused outright, although the values had come out of that
	very database as roots and saying so again writes nothing.

	The block here is what a space copy does: it hands back a copy of the object with a
	dictionary of its own, holding the values it keeps. That dictionary is new, so it has
	no transaction, so every value goes through #makeRoot: - in a database this image may
	not write to."

	| tx bytes exportTx readOnly before dictionary |
	tx := soil newTransaction.
	dictionary := SoilPersistentDictionary new.
	tx root: (migrationClass new instVarNamed: #one put: dictionary; yourself).
	dictionary at: 1 put: (SoilTestGraphRoot new nested: 'a value of its own'; yourself).
	tx commit.
	soil close.
	soil := nil.

	readOnly := Soil path: self path.
	readOnly readOnly: true.
	readOnly open.
	[ before := self fileSizes.
	"read-only, as the copy path opens it: the database belongs to another image"
	exportTx := readOnly newReadOnlyTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			migrate: migrationClass to: [ :each |
				| fresh |
				fresh := SoilPersistentDictionary new.
				(each instVarNamed: #one) keysAndValuesDo: [ :key :value |
					fresh at: key put: value ].
				each copy
					instVarNamed: #one put: fresh;
					yourself ];
			yourself)
				stream: stream;
				export ].
	exportTx abort.
	self assert: bytes isNotEmpty.
	self assert: self fileSizes equals: before ]
		ensure: [ readOnly close ]
]

{ #category : #tests }
SoilGraphExporterTest >> testExportOfClusterNotTouchedSinceReorderMatchesLiveShape [
	"A cluster record can be written under an ivar order that later gets reordered in the
	class definition, without the record ever being re-serialized since (e.g. a dormant Form
	that predates a schema change). SoilGraphExporter>>updateCluster: is meant to migrate
	such a cluster to the current shape before writing it out, so that importing it into a
	database that has never seen the class before (and therefore has no shape to compare
	against) reconstructs the object correctly - see visitPersistentClusterVersion:."

	| tx object bytes exportTx importer imported targetTx |
	object := migrationClass new
		instVarNamed: #one put: 1;
		instVarNamed: #two put: 2;
		instVarNamed: #three put: 3;
		yourself.
	tx := soil newTransaction.
	tx root: object.
	tx commit.

	"reorder the class after the object was written - the stored cluster record now
	predates the current shape and was never touched again"
	migrationClass := (SoilBaseTestObject << #SOGraphExportMigrationObject
		layout: FixedLayout;
		slots: { #one. #three. #two };
		package: self class package name) install.

	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				stream: stream;
				export ].
	exportTx abort.

	targetSoil := Soil createOnPath: self targetPath.
	targetTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself.
	importer import.
	imported := importer importedObjects first.
	targetTx commit.

	self assert: (imported instVarNamed: #one) equals: 1.
	self assert: (imported instVarNamed: #two) equals: 2.
	self assert: (imported instVarNamed: #three) equals: 3
]

{ #category : #tests }
SoilGraphExporterTest >> testExportRefusesTheSameReplacementNameTwice [
	"Two objects under one name would leave the importing side with one of them silently
	unreplaced - the mistake the names are there to prevent."

	| tx exporter |
	tx := soil newTransaction.
	tx root: (SoilTestGraphRoot new nested: 'a'; yourself).
	tx commit.

	tx := soil newTransaction.
	exporter := SoilGraphExporter new
		transaction: tx;
		replaceObject: tx root as: #first;
		yourself.
	self
		should: [ exporter replaceObject: tx root as: #first ]
		raise: SoilInvalidReplacement.
	tx abort
]

{ #category : #tests }
SoilGraphExporterTest >> testExportRunsOnASourceOpenedReadOnly [
	"A copy reads a database another image owns and may not write to it. The export does
	raise clusters whose behavior version is behind - #updateCluster: materializes them
	and serializes them under the current shape - and all of that has to stay inside the
	exporter: what reaches the source is nothing.

	The database here holds two versions of one class, so the first object is genuinely
	behind and #updateCluster: has work to do; the assertion on the file sizes is what
	says the work did not land in the source."

	| bytes exportTx readOnly before targetTx importer imported tx |
	tx := soil newTransaction.
	tx root: (OrderedCollection with: (migrationClass new
		instVarNamed: #one put: 'behind';
		yourself)).
	tx makeRoot: tx root first.
	tx commit.

	"the class moves on and an object of the new shape is written, so the database itself
	carries a newer version of that behavior than the first object does"
	migrationClass := (SoilBaseTestObject << #SOGraphExportMigrationObject
		layout: FixedLayout;
		slots: { #one. #two. #three. #four };
		package: self class package name) install.
	tx := soil newTransaction.
	tx root add: (migrationClass new instVarNamed: #one put: 'current'; yourself).
	tx markDirty: tx root.
	tx makeRoot: tx root last.
	tx commit.
	soil close.
	soil := nil.

	readOnly := Soil path: self path.
	readOnly readOnly: true.
	readOnly open.
	[ before := self fileSizes.
	exportTx := readOnly newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				stream: stream;
				export ].
	exportTx abort.
	self assert: self fileSizes equals: before ]
		ensure: [ readOnly close ].

	"and what came out is a complete stream"
	targetSoil := Soil createOnPath: self targetPath.
	targetTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself.
	importer import.
	imported := importer importedObjects first.
	self assert: (imported first instVarNamed: #one) equals: 'behind'.
	self assert: (imported second instVarNamed: #one) equals: 'current'.
	targetTx commit
]

{ #category : #tests }
SoilGraphExporterTest >> testFailedImportDoesNotCorruptBehaviorRegistryForOtherClasses [
	"A partially-failing import (one class new to the target succeeds, a later class
	genuinely mismatches and raises) must not leave the succeeded class dangling in the
	behaviorRegistry name index - otherwise a later, unrelated write can reuse the same
	behavior index and alias two different classes onto it. See SoilGraphImporter>>import.

	The mismatch has to be a genuine one since the importer learned the version chain:
	a shape the target holds as an older version, or the one the live class has, are both
	ordinary and no longer raise. So the class changes a third time *after* the export -
	what arrives is then neither the target's shape nor this image's, which is what an
	exporting image running different code would send."

	| newClass mismatchClass thirdClass tx sourceExportTx exporter bytes importer targetTx |
	[
		newClass := (SoilBaseTestObject << #SOGraphImportNewClass
			layout: FixedLayout;
			slots: { #p1 };
			package: self class package name) install.

		mismatchClass := (SoilBaseTestObject << #SOGraphImportMismatchClass
			layout: FixedLayout;
			slots: { #q1 };
			package: self class package name) install.

		targetSoil := Soil createOnPath: self targetPath.
		tx := targetSoil newTransaction.
		tx root: (mismatchClass new instVarNamed: #q1 put: 'target-q1'; yourself).
		tx commit.

		"reorder only for the source - the target keeps its original, now-differing shape as current"
		mismatchClass := (SoilBaseTestObject << #SOGraphImportMismatchClass
			layout: FixedLayout;
			slots: { #q1. #q2 };
			package: self class package name) install.

		tx := soil newTransaction.
		tx root: (OrderedCollection new
			add: (newClass new instVarNamed: #p1 put: 'source-p1'; yourself);
			add: (mismatchClass new
				instVarNamed: #q1 put: 'source-q1';
				instVarNamed: #q2 put: 'source-q2';
				yourself);
			yourself).
		tx commit.

		sourceExportTx := soil newTransaction.
		bytes := ByteArray streamContents: [ :stream |
			(SoilGraphExporter new
				transaction: sourceExportTx;
				addObject: sourceExportTx root;
				yourself)
					stream: stream;
					export ].
		sourceExportTx abort.

		"the live shape moves on after the export: the bytes now carry a shape that is
		neither in the target's chain nor the class as it is here"
		mismatchClass := (SoilBaseTestObject << #SOGraphImportMismatchClass
			layout: FixedLayout;
			slots: { #q1. #q3 };
			package: self class package name) install.

		targetTx := targetSoil newTransaction.
		importer := SoilGraphImporter new
			transaction: targetTx;
			stream: bytes readStream;
			yourself.
		self should: [ importer import ] raise: SoilBehaviorShapeConflict.
		targetTx abort.

		self
			assert: (targetSoil behaviorRegistry nameAt: #SOGraphImportNewClass ifAbsent: [ #absent ])
			equals: #absent.

		"the database must still be usable for new data afterwards"
		thirdClass := (SoilBaseTestObject << #SOGraphImportThirdClass
			layout: FixedLayout;
			slots: { #r1 };
			package: self class package name) install.
		tx := targetSoil newTransaction.
		tx root: (thirdClass new instVarNamed: #r1 put: 'third-r1'; yourself).
		tx commit.

		tx := targetSoil newTransaction.
		self assert: (tx root instVarNamed: #r1) equals: 'third-r1'
	] ensure: [
		newClass ifNotNil: [ newClass removeFromSystem ].
		mismatchClass ifNotNil: [ mismatchClass removeFromSystem ].
		thirdClass ifNotNil: [ thirdClass removeFromSystem ] ]
]

{ #category : #tests }
SoilGraphExporterTest >> testImportIsVisibleToTheTransactionThatRanIt [
	"An import writes its records straight into the segments, and a record is only readable
	by a transaction whose readVersion is at least the version of the record - an imported
	object has no older version to fall back to, so a record stamped too high reads as
	nothing at all.

	Here something else commits into the target after the importing transaction has
	started, which is the normal state of a database in use: the database version moves on
	while the transaction keeps the version it began with. The import has to stay readable
	for that transaction, which is the one that will go on to use what it imported."

	| tx bytes exportTx importer targetTx meanwhile |
	tx := soil newTransaction.
	tx root: (SoilTestGraphRoot new nested: 'exported'; yourself).
	tx commit.

	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				stream: stream;
				export ].
	exportTx abort.

	targetSoil := Soil createOnPath: self targetPath.
	tx := targetSoil newTransaction.
	tx root: (SoilTestGraphRoot new nested: 'target'; yourself).
	tx commit.

	"the importing transaction starts here ..."
	targetTx := targetSoil newTransaction.
	"... and somebody else commits before the import runs"
	meanwhile := targetSoil newTransaction.
	meanwhile root nested: 'moved on'.
	meanwhile markDirty: meanwhile root.
	meanwhile commit.
	self assert: targetTx readVersion < targetSoil control databaseVersion.

	importer := SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself.
	importer import.
	self assert: importer importedObjects first notNil.
	self assert: importer importedObjects first nested equals: 'exported'.
	targetTx commit
]

{ #category : #tests }
SoilGraphExporterTest >> testImportOfALiveShapeBecomesTheNextVersionInTheTarget [
	"The target holds an older shape as its current one and the import brings the shape of
	the class as it lives in this image. That is not a conflict: it is what an ordinary
	commit in the target would have produced, and the importer appends it as the next
	version of the chain rather than reusing the description that is already there.

	Was testImportRaisesOnGenuineShapeMismatch, which expected an Error here. The
	protection that comment named - never silently reuse a description that does not fit -
	still holds, and is asserted below: the imported object reads back with its own values,
	which it could not if it had been read through the target's older description."

	| tx bytes exportTx importer targetTx imported |
	targetSoil := Soil createOnPath: self targetPath.
	tx := targetSoil newTransaction.
	tx root: (migrationClass new
		instVarNamed: #one put: 'native-one';
		instVarNamed: #two put: 'native-two';
		instVarNamed: #three put: 'native-three';
		yourself).
	tx commit.

	"reorder in the image - the target keeps its original shape as current"
	migrationClass := (SoilBaseTestObject << #SOGraphExportMigrationObject
		layout: FixedLayout;
		slots: { #one. #three. #two };
		package: self class package name) install.

	tx := soil newTransaction.
	tx root: (migrationClass new
		instVarNamed: #one put: 1;
		instVarNamed: #two put: 2;
		instVarNamed: #three put: 3;
		yourself).
	tx commit.

	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				stream: stream;
				export ].
	exportTx abort.

	targetTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself.
	importer import.
	imported := importer importedObjects first.
	targetTx commit.

	self assert: (imported instVarNamed: #one) equals: 1.
	self assert: (imported instVarNamed: #two) equals: 2.
	self assert: (imported instVarNamed: #three) equals: 3.

	"and the object that was already there is untouched"
	targetTx := targetSoil newTransaction.
	self assert: (targetTx root instVarNamed: #two) equals: 'native-two'.
	targetTx abort
]

{ #category : #tests }
SoilGraphExporterTest >> testImportOfAShapeTheTargetKnowsAsAnOlderVersion [
	"The stream carries a shape the target has already moved past: it holds a newer one as
	current and the imported one behind it in the chain. That is what arrives from an image
	running older code, and here it is produced by exporting first and changing the class
	afterwards - after which the exported shape is no longer the current one.

	The importer must point the objects at the version the chain already has, and they must
	read back through the usual shape adaptation."

	| tx bytes exportTx importer targetTx imported |
	targetSoil := Soil createOnPath: self targetPath.
	tx := targetSoil newTransaction.
	tx root: (migrationClass new
		instVarNamed: #one put: 'native-one';
		instVarNamed: #two put: 'native-two';
		instVarNamed: #three put: 'native-three';
		yourself).
	tx commit.

	tx := soil newTransaction.
	tx root: (migrationClass new
		instVarNamed: #one put: 1;
		instVarNamed: #two put: 2;
		instVarNamed: #three put: 3;
		yourself).
	tx commit.

	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				stream: stream;
				export ].
	exportTx abort.

	"the class moves on after the export"
	migrationClass := (SoilBaseTestObject << #SOGraphExportMigrationObject
		layout: FixedLayout;
		slots: { #one. #three. #two };
		package: self class package name) install.

	"and the target writes the new shape, so the exported one sits behind it in its chain"
	targetTx := targetSoil newTransaction.
	targetTx root: (migrationClass new
		instVarNamed: #one put: 'newer-one';
		instVarNamed: #two put: 'newer-two';
		instVarNamed: #three put: 'newer-three';
		yourself).
	targetTx commit.

	targetTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: targetTx;
		acceptExportsFromOlderVersions;
		stream: bytes readStream;
		yourself.
	importer import.
	imported := importer importedObjects first.
	targetTx commit.

	self assert: (imported instVarNamed: #one) equals: 1.
	self assert: (imported instVarNamed: #two) equals: 2.
	self assert: (imported instVarNamed: #three) equals: 3.

	"and it took the shape that was already in the chain rather than appending one:
	two versions written by the target, none added by the import"
	self
		assert: (targetSoil objectRepository metaSegment allVersionsAt:
				 (targetSoil behaviorRegistry
					  nameAt: #SOGraphExportMigrationObject
					  ifAbsent: [ self fail ]) index) size
		equals: 2
]

{ #category : #tests }
SoilGraphExporterTest >> testImportRefusesAStreamNamingAnUnregisteredReplacement [
	"The export leaves an object out and names it; if the importing side registers nothing
	under that name, there is nothing to point the references at. It is said before the
	import writes anything, and the name is in the message."

	| bytes targetTx |
	bytes := self exportLeavingOutTwoObjects.
	targetTx := self targetWithTwoStandIns.

	self
		should: [
			(SoilGraphImporter new
				transaction: targetTx;
				stream: bytes readStream;
				replaceObject: (targetTx root first) as: #first;
				yourself)
					import ]
		raise: SoilInvalidReplacement.
	targetTx abort
]

{ #category : #tests }
SoilGraphExporterTest >> testImportRefusesAStreamOfAnotherFormatVersion [
	"Everything after the version field is read by position, so a stream from another
	version would not fail on its own - it would be read as if it were this one. The
	refusal at the first field is the only place where the difference is still visible."

	| tx bytes exportTx importer targetTx |
	tx := soil newTransaction.
	tx root: (migrationClass new instVarNamed: #one put: 1; yourself).
	tx commit.
	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				stream: stream;
				export ].
	exportTx abort.

	"say it is a version this importer does not read"
	bytes
		at: 1 put: 0;
		at: 2 put: SoilGraphExporter formatVersion + 1.

	targetSoil := Soil createOnPath: self targetPath.
	targetTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself.
	self should: [ importer import ] raise: SoilIncompatibleExportFormat.
	targetTx abort
]

{ #category : #tests }
SoilGraphExporterTest >> testImportTakesTheNewestVersionOfAShapeThatOccursTwice [
	"A shape can appear more than once in a chain: take an instance variable away and put
	it back, and version 1 and version 3 look the same while meaning different things. The
	chain this builds is (3: one two three), (2: one two), (1: one two three) - measured,
	not assumed.

	The importer answers the newest of the two. What this test shows is that such a chain
	imports cleanly and keeps #three; it does *not* show that the older choice would lose
	it. It would not: PointerLayout>>updateIvars:with:for: does not migrate along the
	version the record carries, it looks the shape up again through
	#behaviorVersionsUpTo:transaction: - which takes the newest match as well. Tried with
	the lookup inverted to answer the oldest match, and this test stays green. The choice
	is still worth making deliberately: it is the one the materializer makes, and two
	answers to the same question are a place for the two to drift apart."

	| tx bytes exportTx importer targetTx imported |
	targetSoil := Soil createOnPath: self targetPath.
	tx := targetSoil newTransaction.
	tx root: (migrationClass new
		instVarNamed: #one put: 'v1-one';
		instVarNamed: #two put: 'v1-two';
		instVarNamed: #three put: 'v1-three';
		yourself).
	tx commit.

	tx := soil newTransaction.
	tx root: (migrationClass new
		instVarNamed: #one put: 1;
		instVarNamed: #two put: 2;
		instVarNamed: #three put: 3;
		yourself).
	tx commit.
	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				stream: stream;
				export ].
	exportTx abort.

	"version 2 in the target: #three is gone"
	migrationClass := (SoilBaseTestObject << #SOGraphExportMigrationObject
		layout: FixedLayout;
		slots: { #one. #two };
		package: self class package name) install.
	targetTx := targetSoil newTransaction.
	targetTx root: (migrationClass new
		instVarNamed: #one put: 'v2-one';
		instVarNamed: #two put: 'v2-two';
		yourself).
	targetTx commit.

	"version 3: #three is back, so this shape equals version 1"
	migrationClass := (SoilBaseTestObject << #SOGraphExportMigrationObject
		layout: FixedLayout;
		slots: { #one. #two. #three };
		package: self class package name) install.
	targetTx := targetSoil newTransaction.
	targetTx root: (migrationClass new
		instVarNamed: #one put: 'v3-one';
		instVarNamed: #two put: 'v3-two';
		instVarNamed: #three put: 'v3-three';
		yourself).
	targetTx commit.

	"version 4, so that the imported shape is not the current one"
	migrationClass := (SoilBaseTestObject << #SOGraphExportMigrationObject
		layout: FixedLayout;
		slots: { #one. #three. #two };
		package: self class package name) install.
	targetTx := targetSoil newTransaction.
	targetTx root: (migrationClass new
		instVarNamed: #one put: 'v4-one';
		instVarNamed: #two put: 'v4-two';
		instVarNamed: #three put: 'v4-three';
		yourself).
	targetTx commit.

	targetTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: targetTx;
		acceptExportsFromOlderVersions;
		stream: bytes readStream;
		yourself.
	importer import.
	imported := importer importedObjects first.
	targetTx commit.

	self assert: (imported instVarNamed: #one) equals: 1.
	self assert: (imported instVarNamed: #two) equals: 2.
	self assert: (imported instVarNamed: #three) equals: 3
]

{ #category : #tests }
SoilGraphExporterTest >> testImportedBehaviorSurvivesCloseAndReopenEvenWithoutOtherChanges [
	"SoilGraphImporter writes behavior descriptions and object data directly to the
	segments, bypassing the transaction's normal markDirty:/commitStrategy tracking.
	SoilTransactionManager>>commitTransaction: only checkpoints (which flushes the
	behaviorRegistry's skip list index to disk) when the transaction's own needsCommit
	is true. Committing right after an import with genuinely NOTHING else changed in the
	same transaction must not silently fail to persist the newly imported behavior - the
	space must still be usable after the target database is closed and reopened, not just
	within the same session."

	| tx object bytes exportTx importer targetTx path reopened importedOid |
	object := migrationClass new
		instVarNamed: #one put: 1;
		instVarNamed: #two put: 2;
		instVarNamed: #three put: 3;
		yourself.
	tx := soil newTransaction.
	tx root: object.
	tx commit.

	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				stream: stream;
				export ].
	exportTx abort.

	path := self targetPath.
	targetSoil := Soil createOnPath: path.
	targetTx := targetSoil newTransaction.
	targetTx root: SoilPersistentDictionary new.
	targetTx commit.

	targetTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		yourself.
	importer import.
	importedOid := targetTx objectIdOf: importer importedObjects first.
	"commit with genuinely nothing else touched - targetTx root is untouched, still the
	same empty dictionary committed above. This is the exact scenario that used to
	silently lose the import on the next close/reopen."
	targetTx commit.

	targetSoil close.
	reopened := Soil openOnPath: path.
	targetSoil := reopened.

	self
		assert: (reopened behaviorRegistry nameAt: #SOGraphExportMigrationObject ifAbsent: [ #absent ])
		~= #absent.

	tx := reopened newTransaction.
	self assert: ((tx objectWithId: importedOid) instVarNamed: #one) equals: 1.
	self assert: ((tx objectWithId: importedOid) instVarNamed: #two) equals: 2.
	self assert: ((tx objectWithId: importedOid) instVarNamed: #three) equals: 3
]

{ #category : #tests }
SoilGraphExporterTest >> testReplacementsArePairedByNameNotByPosition [
	"Two left-out objects, registered on the importing side in the opposite order. What
	pairs them is the name both sides used, so the order they were registered in does not
	matter - pairing them by position, as the import used to, would swap them here and say
	nothing about it."

	| bytes targetTx importer imported |
	bytes := self exportLeavingOutTwoObjects.
	targetTx := self targetWithTwoStandIns.

	importer := SoilGraphImporter new
		transaction: targetTx;
		stream: bytes readStream;
		replaceObject: (targetTx root second) as: #second;
		replaceObject: (targetTx root first) as: #first;
		yourself.
	importer import.
	imported := importer importedObjects first.

	"read before the commit: these are proxies and would fault against a transaction that
	is gone by the time the assertion looks at them"
	self assert: (imported nested first) nested equals: 'target first'.
	self assert: (imported nested second) nested equals: 'target second'.
	targetTx commit
]

{ #category : #helpers }
SoilGraphExporterTest >> wait: aSemaphore upTo: aDuration [
	"Answers whether aSemaphore was signalled within aDuration. #waitTimeoutMilliseconds:
	does not exist in Pharo 11, and #waitTimeoutMSecs: is deprecated from Pharo 12 on with
	a rewriting deprecation, so calling it directly would rewrite the tests into code
	Pharo 11 cannot run. Same as SoilActiveResident>>#wait:upTo:."

	<ignoreNotImplementedSelectors: #( waitTimeoutMilliseconds: waitTimeoutMSecs: )>
	| milliseconds |
	milliseconds := aDuration asMilliSeconds.
	(aSemaphore respondsTo: #waitTimeoutMilliseconds:) ifTrue: [ ^ (aSemaphore waitTimeoutMilliseconds: milliseconds) not ].
	(aSemaphore respondsTo: #waitTimeoutMSecs:) ifTrue: [ ^ (aSemaphore waitTimeoutMSecs: milliseconds) not ].
	self error: 'no known way to wait on a Semaphore with a timeout in this Pharo'
]
