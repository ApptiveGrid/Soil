Class {
	#name : #SoilGraphImporter,
	#superclass : #SoilVisitor,
	#instVars : [
		'stream',
		'lastIndex',
		'idMap',
		'clusters',
		'toBeReplaced',
		'replacements',
		'legacyOids',
		'importedCollections',
		'derivedIndexesImported',
		'addedBehaviorNames',
		'acceptsExportsFromOlderVersions',
		'memoizedIndex'
	],
	#category : #'Soil-Core-Error'
}

{ #category : #accessing }
SoilGraphImporter >> acceptExportsFromOlderVersions [
	"Look an arriving shape up in the chain of its class before treating it as a new one,
	so that a stream written by an image with older code still finds the version it belongs
	to. Off by default, and switching it on means accepting an imprecision: shapes are
	compared field by field, so a shape that equals an older version is taken *for* that
	older version - and two versions look alike as soon as an instance variable is removed
	and put back.

	Without it the rule is plain and can be stated in one line: what arrives is the newest
	shape of its class, either the one the target already holds or the next version. A
	shape that is neither raises, rather than being filed under a version it happens to
	resemble."
	acceptsExportsFromOlderVersions := true
]

{ #category : #accessing }
SoilGraphImporter >> acceptsExportsFromOlderVersions [
	"false by default - see #acceptExportsFromOlderVersions for what saying it costs"
	^ acceptsExportsFromOlderVersions ifNil: [ false ]
]

{ #category : #importing }
SoilGraphImporter >> addNextVersionOf: cluster at: presentOid [
	^ self
		  useVersion: (soil behaviorRegistry
				   addNewVersion: cluster object
				   withId: presentOid
				   transaction: transaction)
		  for: cluster
		  at: presentOid
]

{ #category : #importing }
SoilGraphImporter >> import [
	"inside the commit semaphore, where every commit hands out its ids: from
	#memoizeSegmentIndexes to #updateSegmentIndexes the import counts on from the last
	index of each segment and writes there, and a commit in between would be given the
	same ids and have what it created overwritten. That the import holds up other
	writers meanwhile is what every commit does."
	soil critical: [
		[ self
			  readFormatVersion;
			  memoizeSegmentIndexes;
			  readObjectIdsBeingImported;
			  readObjectIdsToBeReplaced;
			  readClusters;
			  updateSegmentIndexes;
			  rebuildImportedCollections;
			  makeTheImportPartOfTheCommit ]
			on: Error
			do: [ :e |
				self undoBehaviorNamesAddedSoFar.
				e pass ] ]
]

{ #category : #importing }
SoilGraphImporter >> importBehaviorCluster: cluster [
	"A behavior that arrives either has a counterpart here or it does not, and if it does,
	its shape either matches that counterpart or it does not."
	self
		presentDescriptionFor: cluster
		ifPresent: [ :presentDescription :presentOid |
			(presentDescription matchesDescription: cluster object)
				ifTrue: [
					self
						useVersion: presentDescription version
						for: cluster
						at: presentOid ]
				ifFalse: [
					self
						importBehaviorOfDifferentShape: cluster
						knownAs: presentDescription
						at: presentOid ] ]
		ifAbsent: [ self importBehaviorNewToThisDatabase: cluster ]
]

{ #category : #importing }
SoilGraphImporter >> importBehaviorNewToThisDatabase: cluster [
	"a class this database has not stored before. The id is ours; the name the registry
	writes is what #undoBehaviorNamesAddedSoFar takes back if anything later fails."
	soil behaviorRegistry
		addNewDescription: cluster object
		withId: (self newObjectIdFor: cluster objectId version: 1)
		transaction: transaction.
	addedBehaviorNames add: cluster object behaviorIdentifier
]

{ #category : #importing }
SoilGraphImporter >> importBehaviorOfDifferentShape: cluster knownAs: presentDescription at: presentOid [
	"The target's current shape for this class is not the one being imported. Two of the
	three ways that happens are ordinary and both end in a description this database can
	read, so neither is a conflict:

	1. The target knows the imported shape as an older version of the chain. Then the
	   objects being imported carry a shape this database can migrate from, and pointing
	   them at that version is all that is needed - materializing them later runs the
	   usual shape adaptation.
	2. The imported shape is the one the class has in this image, and the target simply
	   has not written an object of that class since it changed. That is the next version
	   of the chain, and it is appended here exactly as an ordinary commit would have
	   appended it.

	What is left over is a shape that is neither in the chain nor the live class, which
	means the exporting image runs different code than this one - #updateCluster: raises
	the source to *its* current state, and that is then not ours. That one raises.

	The first reading is the one that has to be asked for: #acceptExportsFromOlderVersions
	turns the chain lookup on and with it the imprecision that a shape equal to an older
	version is taken for that version. Off, only the second applies - and the third then
	catches everything that is not the shape of the live class, instead of it being filed
	under a version it happens to resemble."
	self acceptsExportsFromOlderVersions ifTrue: [
		(self versionKnownInChainFor: cluster at: presentOid) ifNotNil: [ :knownVersion |
			^ self useVersion: knownVersion for: cluster at: presentOid ] ].
	self shapeOfTheLiveClassIn: cluster ifFalse: [
		^ self signalShapeConflictFor: cluster against: presentDescription ].
	^ self addNextVersionOf: cluster at: presentOid
]

{ #category : #importing }
SoilGraphImporter >> importIndexesOf: cluster [
	"An index gets an id of its own here, as every object gets an object id of its own.
	The id it arrives with names the index file in the source, and in the database the
	export came from - a copy of a space inside one user - creating the index under that
	id put the copy's index where the source's was, and both read the same entries from
	then on.

	A cluster with an index is the dictionary that owns it, and it carries the id twice:
	in the dictionary and in the cluster's list of its indexes. The dictionary is read,
	given the new id and written again, and writing it fills the list. Reading it does not
	touch the index, see SoilIndexedDictionary>>index.

	Written again, the cluster has to point at the behavior descriptions it was read with.
	Anything else means the serializer found the description wanting and made a new one
	through the transaction, which hands out meta ids the import has counted on itself."
	| dictionary newCluster |
	cluster indexIds size = 1 ifFalse: [
		SoilUnsupportedError signal: 'a cluster is expected to own one index at most' ].
	dictionary := cluster
		transaction: transaction;
		materializeObject.
	dictionary id: SoilIndexedDictionary newIndexId.
	dictionary importedIndexHasUniqueKeys ifNotNil: [ derivedIndexesImported := derivedIndexesImported + 1 ].
	self readIndexOfCluster: cluster withId: dictionary id uniqueKeys: dictionary importedIndexHasUniqueKeys.
	newCluster := cluster asNewClusterVersion
		previousVersionPosition: 0;
		version: cluster version;
		yourself.
	newCluster serializeObject.
	(newCluster behaviorDescriptions collect: [ :each | each objectId index -> each version ]) asArray
		= (cluster behaviorDescriptions collect: [ :each | each index -> each version ]) asArray
			ifFalse: [
				SoilUnsupportedError signal:
					'writing an imported dictionary again asked for a behavior description the import did not bring' ].
	^ newCluster
]

{ #category : #'instance creation' }
SoilGraphImporter >> importedObjects [
	^ self importedOids collect: [ :each | transaction objectWithId: each ]
]

{ #category : #'instance creation' }
SoilGraphImporter >> importedOids [
	^ legacyOids collect: [ :each | self newObjectIdFor: each ]
]

{ #category : #initialization }
SoilGraphImporter >> initialize [
	super initialize.
	idMap := Dictionary new.
	replacements := Dictionary new.
	addedBehaviorNames := OrderedCollection new.
	importedCollections := OrderedCollection new.
	derivedIndexesImported := 0.
	acceptsExportsFromOlderVersions := false
]

{ #category : #testing }
SoilGraphImporter >> isCollectionCluster: cluster [
	"whether the cluster holds a SoilIndexedCollection or an instance of a subclass of it. The first of its
	behavior descriptions is the one of its class, and the class it names is asked, not an object: no
	cluster is materialized. A class this image does not know is not a collection, see
	#rebuildImportedCollections"
	| first description class |
	cluster behaviorDescriptions ifEmpty: [ ^ false ].
	first := cluster behaviorDescriptions first.
	"a cluster that was written again, see #importIndexesOf:, holds the descriptions themselves"
	description := (first isKindOf: SoilBehaviorDescription)
		ifTrue: [ first ]
		ifFalse: [
			"reading the description of a class this image does not know fails: it is not a collection"
			[ transaction behaviorDescriptionWithObjectId: first andVersion: first version ]
				on: SoilUnreadableRecord
				do: [ ^ false ] ].
	class := Smalltalk globals at: description behaviorIdentifier ifAbsent: [ ^ false ].
	^ class includesBehavior: SoilIndexedCollection
]

{ #category : #importing }
SoilGraphImporter >> makeTheImportPartOfTheCommit [
	"#readCluster and #importBehaviorCluster: write behavior descriptions and object data
	straight to the segments, past the transaction's normal tracking: with the default
	SoilAutomaticTrackingStrategy, markDirty: is a no-op and changes are noticed through a
	live fingerprint comparison in objectMap, and direct writing touches neither. So unless
	the caller happens to make some unrelated, genuine change in the same transaction,
	needsCommit stays false, SoilTransactionManager>>commitTransaction: never checkpoints,
	and everything written here - the behaviorRegistry's skip list index included - is
	silently never flushed. It looks committed and works for the rest of the session, and
	the import is gone the moment the database is closed and reopened.

	Flagging the transaction is the cheap way: routing the imported objects through the
	normal commitStrategy/objectMap path would re-serialize every one of them on commit,
	which is the per-object cost this bulk import exists to avoid. Checkpointing here
	directly is not an option either - this runs before the caller's own commit and would
	corrupt its journal and position bookkeeping. The flag only makes the existing,
	correctly ordered post-commit checkpoint fire."
	transaction markNeedsCheckpoint
]

{ #category : #importing }
SoilGraphImporter >> memoizeSegmentIndexes [
	"where each segment has handed out ids up to. #newObjectIdFor: counts on from here,
	because the ids in the stream are positions in the source's segments and are taken
	here - so every imported object is remapped to one after the last in use. Wasteful in
	id space; the alternative would be a lookup per id. #updateSegmentIndexes writes the
	counted-up values back at the end."
	lastIndex := Array new: 2.
	lastIndex at: 1 put: transaction objectRepository metaSegment lastObjectIndex.
	lastIndex at: 2 put: (transaction objectRepository segmentAt: 1) lastObjectIndex.
	memoizedIndex := lastIndex copy
]

{ #category : #'instance creation' }
SoilGraphImporter >> newObjectIdFor: aSoilObjectId [ 
	| current |
	^ idMap
		at: aSoilObjectId
		ifAbsentPut: [ 
			current := lastIndex at: (aSoilObjectId segment + 1).
			SoilObjectId
				segment: aSoilObjectId segment 
				index: (lastIndex at: (aSoilObjectId segment + 1) put: current + 1)  ]
]

{ #category : #'instance creation' }
SoilGraphImporter >> newObjectIdFor: aSoilObjectId version: anInteger [ 
	| current |
	^ idMap
		at: aSoilObjectId
		ifAbsentPut: [ 
			current := lastIndex at: (aSoilObjectId segment + 1).
			SoilVersionedObjectId new
				segment: aSoilObjectId segment;
				index: (lastIndex at: (aSoilObjectId segment + 1) put: current + 1);
				version: anInteger  ]
]

{ #category : #importing }
SoilGraphImporter >> pointAtLocalBehaviorDescriptions: cluster [
	"the descriptions were mapped to this database's own while they were read - see
	#importBehaviorCluster:"
	cluster behaviorDescriptions: (cluster behaviorDescriptions collect: [ :each |
		 idMap at: each objectId asSoilObjectId ])
]

{ #category : #importing }
SoilGraphImporter >> presentBehaviorWithName: aSymbol [
	^ soil behaviorRegistry 
		nameAt: aSymbol
		ifAbsent: [ nil ].
]

{ #category : #importing }
SoilGraphImporter >> presentDescriptionFor: cluster ifPresent: presentBlock ifAbsent: absentBlock [
	| presentOid |
	presentOid := self presentBehaviorWithName: cluster object behaviorIdentifier.
	presentOid ifNil: [ ^ absentBlock value ].
	^ presentBlock
		  value: ((transaction objectWithId: presentOid) ifNil: [
				   Error signal:
						   'the behavior is present by name but not as object on the heap' ])
		  value: presentOid
]

{ #category : #importing }
SoilGraphImporter >> readBehaviorDescription [
	| importOid  cluster |
	importOid := SoilObjectId readFrom: stream.
	
	cluster := (SoilPersistentClusterVersion new readFrom: stream)
		detachFromSegment;
		transaction: transaction;
		objectId: importOid;
		materializeObject;
		yourself .
	
	self importBehaviorCluster: cluster
]

{ #category : #importing }
SoilGraphImporter >> readCluster [
	| cluster |
	cluster := self readClusterHeader.
	self
		remapReferencesOf: cluster;
		pointAtLocalBehaviorDescriptions: cluster.
	cluster indexIds ifNotEmpty: [
		cluster := self importIndexesOf: cluster ].
	(self isCollectionCluster: cluster) ifTrue: [ importedCollections add: cluster objectId ].
	^ cluster
]

{ #category : #importing }
SoilGraphImporter >> readClusterHeader [
	"the object's id in the source, the behaviors it needs, and the cluster itself. The
	behaviors come first because the cluster refers to them.

	The version stamped here is the importing transaction's, not the database's. A record
	is readable by a transaction whose readVersion is at least the record's version, and
	an imported object has no older version to fall back to - so stamping it with the
	database's current version made the import invisible to the very transaction that ran
	it, as soon as anything else had committed since that transaction started. Which, in a
	database that is being used, is most of the time."
	| objectId |
	objectId := self newObjectIdFor: (SoilObjectId readFrom: stream).
	(stream next: 8) asInteger timesRepeat: [ self readBehaviorDescription ].
	^ (SoilPersistentClusterVersion new readFrom: stream)
		  detachFromSegment;
		  objectId: objectId;
		  version: transaction readVersion;
		  yourself
]

{ #category : #importing }
SoilGraphImporter >> readClusters [
	"the records are written once all of them are read, in one go - see
	SoilObjectRepository>>putAll:"
	clusters := OrderedCollection new.
	[ stream atEnd ] whileFalse: [ clusters add: self readCluster ].
	soil objectRepository putAll: (clusters collect: [ :each | each objectId -> each serialize ])
]

{ #category : #importing }
SoilGraphImporter >> readFormatVersion [
	"the first thing in the stream, and the only thing that can be read from a stream
	whose format is unknown. Refusing here is the point: everything after this is read by
	position, so a stream from another version would not fail, it would be misread."
	| version |
	version := (stream next: 2) asInteger.
	version = SoilGraphExporter formatVersion ifFalse: [
		SoilIncompatibleExportFormat new
			importerUnderstands: SoilGraphExporter formatVersion;
			streamSays: version;
			signal ]
]

{ #category : #importing }
SoilGraphImporter >> readIndexOfCluster: cluster withId: indexId [
	^ self readIndexOfCluster: cluster withId: indexId uniqueKeys: nil
]

{ #category : #importing }
SoilGraphImporter >> readIndexOfCluster: cluster withId: indexId uniqueKeys: aBooleanOrNil [
	"An index arrives as its kind, its three sizes and then its entries; a skipped one arrives
	with no entries, so the structure of a grid survives without its rows. The
	values are object ids and are remapped like every other reference. The stream does not
	say whether the keys are unique: the object that owns the index does, and aBooleanOrNil
	is what it said, nil to leave the header as a new index has it."

	| indexClass keySize valueSize maxLevel index |
	indexClass := SoilIndexManager indexClassWithPageCode: stream next.
	keySize := (stream next: 2) asInteger.
	valueSize := (stream next: 2) asInteger.
	maxLevel := (stream next: 2) asInteger.
	index := soil objectRepository firstSegment indexManager
		         createIndexWithId: indexId
		         class: indexClass.
	index
		keySize: keySize;
		valueSize: valueSize;
		maxLevel: maxLevel.
	aBooleanOrNil ifNotNil: [ index uniqueKeys: aBooleanOrNil ].
	(stream next: 8) asInteger timesRepeat: [
		index
			basicAt: (stream next: keySize) asInteger
			add: (self newObjectIdFor: (SoilObjectId readFrom: stream)) ].
	index writePages
]

{ #category : #importing }
SoilGraphImporter >> readName [
	^ (stream next: stream next) asString asSymbol
]

{ #category : #importing }
SoilGraphImporter >> readObjectIdsBeingImported [
	"the objects this stream carries, under the ids they had in the source. They get
	different ones here, and #importedOids translates back through them."
	legacyOids := Array new: stream next.
	1 to: legacyOids size do: [ :n |
		legacyOids at: n put: (SoilObjectId readFrom: stream) ]
]

{ #category : #importing }
SoilGraphImporter >> readObjectIdsToBeReplaced [
	"objects the export left out because they exist here already - the receiving user, for
	one. References to them are re-pointed at the object #replaceObject:as: registered
	under the same name. Reading the names is also where a missing registration is found,
	before anything has been written."
	| name |
	toBeReplaced := Dictionary new.
	stream next timesRepeat: [
		name := self readName.
		self replacementNamed: name.
		toBeReplaced at: (SoilObjectId readFrom: stream) put: name ]
]

{ #category : #importing }
SoilGraphImporter >> rebuildImportedCollections [
	"the entries of the derived indexes of a collection are not in the stream, only the index of the
	collection and the definitions. They are built now, from the elements, through the transaction like any
	write, and reach the indexes with the commit of the transaction the import is part of. The records are
	written and the indexes of the collection exist, empty, when this runs.

	Every derived index the import brought belongs to a collection, and a collection of a class this image
	does not know cannot be told from another object: its derived indexes would stay empty without a word.
	So the number of derived indexes that were built has to be the number that was brought. An import of a
	class this image does not know that has nothing to do with a collection runs through"
	| built |
	built := 0.
	importedCollections do: [ :each | | collection |
		collection := transaction objectWithId: each.
		collection rebuildDerivedIndexes.
		built := built + collection derivedIndexes size ].
	built = derivedIndexesImported ifFalse: [
		SoilUnsupportedError signal:
			'the export holds ' , derivedIndexesImported printString , ' derived indexes of collections and only '
			, built printString , ' of them belong to a collection of a class this database knows: the others belong to'
			, ' a class it does not know, and their entries cannot be built' ]
]

{ #category : #importing }
SoilGraphImporter >> remapReferencesOf: cluster [
	"a reference either points at something this import brings along - then it gets that
	object's new id - or at something the export left out, and then it points at what the
	caller registered for it through #replaceObject:"
	cluster references: (cluster references collect: [ :id |
		 toBeReplaced
			 at: id
			 ifPresent: [ :name | self replacementNamed: name ]
			 ifAbsent: [ self newObjectIdFor: id ] ])
]

{ #category : #actions }
SoilGraphImporter >> replaceObject: anObject as: aName [
	"the object this database puts in place of the one the export left out under that name.
	See SoilGraphExporter>>replaceObject:as: for why it is a name and not a position."
	replacements at: aName put: (transaction objectIdOf: anObject)
]

{ #category : #accessing }
SoilGraphImporter >> replacementNamed: aName [
	^ replacements
		at: aName
		ifAbsent: [
			SoilInvalidReplacement signal:
				'the export leaves out an object to be replaced as ' , aName printString
				, ', and nothing is registered under that name' ]
]

{ #category : #importing }
SoilGraphImporter >> shapeOfTheLiveClassIn: cluster ifFalse: aBlock [
	^ (cluster object matchesDescription:
		   (SoilBehaviorDescription for: cluster object objectClass))
		  ifFalse: [ aBlock value ]
]

{ #category : #importing }
SoilGraphImporter >> signalShapeConflictFor: cluster against: presentDescription [
	^ SoilBehaviorShapeConflict new
		  behaviorIdentifier: cluster object behaviorIdentifier;
		  importedInstVarNames: cluster object instVarNames;
		  presentInstVarNames: presentDescription instVarNames;
		  signal
]

{ #category : #accessing }
SoilGraphImporter >> stream: aReadStream [ 
	stream := aReadStream 
]

{ #category : #accessing }
SoilGraphImporter >> transaction: anAGBaseTransaction [ 
	super transaction: anAGBaseTransaction.
	soil := anAGBaseTransaction soil 
]

{ #category : #importing }
SoilGraphImporter >> undoBehaviorNamesAddedSoFar [
	"Everything else this import wrote is orphaned by the failure and will be overwritten:
	object data and behavior descriptions go straight to the segments, and the id counters
	are only advanced once all of it succeeded. Behavior *names* are the exception - they
	are looked up by class name, independently of any object reference, so one left behind
	would keep pointing at a slot that a later, unrelated class then reuses, aliasing two
	classes onto one behavior index."
	addedBehaviorNames do: [ :name |
		soil behaviorRegistry removeNameAt: name ifAbsent: [  ] ]
]

{ #category : #importing }
SoilGraphImporter >> updateSegmentIndexes [
	"the counterpart of #memoizeSegmentIndexes, and it runs only once every cluster is
	written. Until then a failure leaves the bytes written so far orphaned: no segment
	says those ids are taken, so the next allocation simply writes over them.

	A segment the import handed out no id in is left alone. Its counted-up value is the
	one read from disk, and writing that back asks the index to grow to where it already
	stands. #updateLastObjectIndex: lets that pass only while the index file's value in
	memory is as high as the one on disk; once another Soil instance on the same files
	has raised the index, the memory value lags behind, the write goes through to
	#validateLastObjectIndex:, and the import fails with SoilInvalidSegmentIndex although
	it changed nothing there. An import that brings no class new to this database hands
	out no id in the meta segment."
	(lastIndex at: 1) > (memoizedIndex at: 1) ifTrue: [
		soil objectRepository metaSegment updateLastObjectIndex: (lastIndex at: 1) ].
	(lastIndex at: 2) > (memoizedIndex at: 2) ifTrue: [
		soil objectRepository firstSegment updateLastObjectIndex: (lastIndex at: 2) ]
]

{ #category : #importing }
SoilGraphImporter >> useVersion: anInteger for: cluster at: presentOid [
	"the imported objects are pointed at a description this database already holds"
	^ idMap
		  at: cluster objectId
		  put: (presentOid asObjectIdVersion: anInteger)
]

{ #category : #importing }
SoilGraphImporter >> versionKnownInChainFor: cluster at: presentOid [
	^ soil behaviorRegistry
		  versionOfBehaviorWithIndex: presentOid index
		  matching: cluster object
		  transaction: transaction
]
