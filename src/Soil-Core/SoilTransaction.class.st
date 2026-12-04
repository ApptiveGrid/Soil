Class {
	#name : #SoilTransaction,
	#superclass : #Object,
	#instVars : [
		'soil',
		'idMap',
		'objectMap',
		'readVersion',
		'writeVersion',
		'behaviorDescriptions',
		'locks',
		'lastObjectIndexes',
		'journal',
		'createdAt',
		'indexUpdatesToCommit',
		'commitStrategy',
		'changedBehaviorDescriptions',
		'needsCheckpoint',
		'commitValidations',
		'deferredKeys',
		'flushedKeys',
		'consumed'
	],
	#category : #'Soil-Core-Model'
}

{ #category : #aborting }
SoilTransaction >> abort [
	soil ifNil: [ ^ self  ].
	self transactionManager abortTransaction: self
]

{ #category : #accessing }
SoilTransaction >> acquireLocksAndDetectWriteSkew [
	self resetLastObjectIndexes.
	"first iterate over all records to acquire locks and check for concurrent 
	writes. Might be changed later to rely on the journal in case of accident"
	commitStrategy records do: [ :record |
		record initializeObjectIdsIn: self.
		"check if the version we've read is still actual. Another transaction could have
		committed since we last read. Checking for the position in the index is sufficient
		as each version relates to a unique position"
		self addLock: record lockIndex.
		record validateReadVersion ].
	"idMap is keyed by objectIds which could have changed by now so we rehash in order
	not to miss lookups"
	idMap rehash.
]

{ #category : #api }
SoilTransaction >> addClusterObject: anObject [ 
	| objectId |
	objectMap at: anObject ifPresent: [ :record |  ^ record objectId ].
	objectId := self newObjectId .
	self 
		atObjectId: objectId
		putObject: anObject.
	^ objectId

]

{ #category : #adding }
SoilTransaction >> addIndexUpdate: anIndex [
	indexUpdatesToCommit add: anIndex
]

{ #category : #adding }
SoilTransaction >> addJournalEntry: anEntry [ 
	self addJournalEntry: anEntry head: false
]

{ #category : #adding }
SoilTransaction >> addJournalEntry: anEntry head: aBoolean [
	aBoolean 
		ifTrue: [ self journal addEntryToHead: anEntry  ]
		ifFalse: [ self journal addEntryToTail: anEntry ]
]

{ #category : #adding }
SoilTransaction >> addCommitValidation: aValidation [
	"a check that runs when this transaction commits, under the commit lock and before the journal is
	written, as #validateIn: of its entries does. aValidation understands #validateIn: and gets the
	transaction. It signals what it finds wrong, and the commit fails like it does for a conflict:
	nothing is written and the locks are released. It is not part of the journal, it has no type code
	and is gone with the transaction. Added again, an equal one is ignored. A transaction that has
	nothing to commit does not run it"
	self assertUsable.
	(commitValidations includes: aValidation) ifFalse: [ commitValidations add: aValidation ]
]

{ #category : #adding }
SoilTransaction >> addLock: aLock [ 
	locks add: aLock
]

{ #category : #adding }
SoilTransaction >> addObjectToBeCommited: anObject [ 
	| record |
	record := objectMap 
		at: anObject theNonSoilProxy
		ifAbsent: [ SoilNotAClusterRoot signal: 'cannot mark dirty a non-existing root' ].
	commitStrategy addRecord: record 
]

{ #category : #private }
SoilTransaction >> assertUsable [
	"a transaction whose commit failed after it had written the entries it held back is consumed: it is not rolled
	back and not repeated, every use but #abort signals a SoilTransactionConsumed"
	consumed == true ifTrue: [
		SoilTransactionConsumed signal: 'this transaction failed to commit after its index entries were written, abort it and start a new one' ]
]

{ #category : #accessing }
SoilTransaction >> atObjectId: anObjectId putNewVersionOf: anObject [
	"anObject in place of what is stored at anObjectId, as its next version.
	#atObjectId:putObject: is for an id that holds nothing yet: its record has no
	predecessor. This one is derived from the stored record, and so it keeps the
	position of what it replaces - a reader on an older version still finds that, the
	commit checks it against a concurrent change, and the journal records a new
	version with the old bytes, the way it does for any other change"
	| record |
	record := ((self recordWithId: anObjectId)
		ifNil: [ SoilIndexOutOfRange signal: 'no object at ', anObjectId printString, ' to write a new version of' ])
			transaction: self;
			materializeObject;
			asNewClusterVersion.
	record object: anObject.
	idMap at: anObjectId put: record.
	objectMap at: anObject put: record.
	commitStrategy addRecord: record
]

{ #category : #accessing }
SoilTransaction >> atObjectId: objectId putObject: anObject [
	| record |
	record := SoilNewClusterVersion new
		object: anObject;
		objectId: objectId;
		transaction: self.
	idMap at: objectId put: record.
	objectMap at: anObject put: record.
	commitStrategy addRecord: record
]

{ #category : #accessing }
SoilTransaction >> atObjectId: anObjectId putObject: anObject asVersion: aVersion [
	"#atObjectId:putObject: hands the record to the commit strategy, so the object appears
	when this transaction commits. This one writes it now, as a new version of whatever is
	stored at that id and chained to it.

	The difference is the moment, and it exists for the bulk import: SoilGraphImporter
	writes its objects straight into the segments and has to be able to read them back
	before its own commit - AGUser>>importSpace:in: names and re-identifies them the moment
	#import returns. Nothing else should need this; an ordinary write goes through the
	commit and gets the journal, the recovery and the tracking with it."
	| segment record |
	segment := self objectRepository segmentAt: anObjectId segment.
	record := (segment basicAt: anObjectId index ifAbsent: [ nil ])
		          ifNil: [
			          SoilNewClusterVersion new
				          object: anObject;
				          objectId: anObjectId;
				          yourself ]
		          ifNotNil: [ :present |
			          (present
				           transaction: self;
				           materializeObject;
				           asNewClusterVersion)
				          object: anObject;
				          yourself ].
	segment
		at: anObjectId index
		putBytes: (record
				 version: aVersion;
				 transaction: self;
				 serializeObject;
				 serialize).
	^ record
]

{ #category : #aborting }
SoilTransaction >> basicAbort [
	deferredKeys := nil.
	flushedKeys := false.
	consumed := false.
	commitStrategy reset.
	behaviorDescriptions := nil.
	idMap := nil.
	objectMap := nil
]

{ #category : #accessing }
SoilTransaction >> basicCommit [
	"serialize objects and collect all to be written records. This can be done without 
	resources that need locking. This reduces time needed for locking"
	commitStrategy prepareCommit.
	"if there are no records to commit we can just return and don't allocate any
	resources"
	self needsCommit ifFalse: [ 
		soil notificationHandler transactionCommitted: self.
		self updateBehaviorHistoryCachesAfterCommit.
		^ self ].
	"only one transactions is allowed at a time. We use the critical block of the database
	to avoid parallel committing"
	soil critical: [ 
	"a closed gate takes no commit from another process. The test is made in here,
	because closing the gate waits for this critical section: a commit that gets in is
	done before the gate is closed, one that comes later is refused"
		self transactionManager assertGateOpenFor: 'a commit'.
	"enter lock phase. Acquire lock on global databaseVersion which centrally locks
	the database for commiting until this checkpoint is done. The ensure block is needed
	to be sure to release all locks at the end."
		[ [ 
		"lock global database version and create a version for new modification"
		writeVersion := self buildWriteVersion.
		"lock all records in the segment and check indexes for out of date versions"
		self acquireLocksAndDetectWriteSkew.
		"lastObjectIndexes contains the highest allocated index number per segment. We
		lock all positions in order to update the index numbers in the database."
		lastObjectIndexes keysDo: [ :segment |
			self addLock: (segment lockAppendingFor: self) ].
		"convert the records into journal entries, write the journal to disk and then
		execute the journal on the database"
		journal := self buildJournal.
		self detectIndexConflicts.
		journal validateIn: self.
		self runCommitValidations.
		soil journal writeTransactionJournal: journal.
		journal commitIn: soil.
		soil journal addTransactionJournal: journal ]
			ifCurtailed: [
				"the entries that were held back are in the index pages and the journal of the transaction
				by now and it does not take them back: it cannot be used any more, see SoilTransactionConsumed"
				flushedKeys == true ifTrue: [ consumed := true ] ] ]
				ensure: [self releaseLocks ] ].
	soil notificationHandler transactionCommitted: self.
	"any new behavior versions committed above are now durable - extend
	SoilBehaviorRegistrys cached version histories to match"
	self updateBehaviorHistoryCachesAfterCommit
]

{ #category : #accessing }
SoilTransaction >> beAutoMigrating [ 
	commitStrategy beAutoMigrating 
]

{ #category : #'public accessing' }
SoilTransaction >> beAutomaticWriteTracking [
	commitStrategy := SoilAutomaticTrackingStrategy new
		transaction: self;
		yourself 
]

{ #category : #'public accessing' }
SoilTransaction >> beManualWriteTracking [
	commitStrategy := SoilManualTrackingStrategy new
		transaction: self;
		yourself 
]

{ #category : #'public accessing' }
SoilTransaction >> beReadOnly [ 
	commitStrategy := SoilReadOnlyStrategy new
		transaction: self;
		yourself 
]

{ #category : #public }
SoilTransaction >> behaviorDescriptionFor: aClass [
	| behaviorDescription objectId |
	"locally created behavior descriptions are always current and can
	be returned immediately"
	behaviorDescriptions
		at: aClass soilBehaviorIdentifier
		ifPresent: [ :description | ^ description ].
	"if we find the behaviorIdentifier in the registry and it is 
	current we can return it"
	objectId := soil behaviorRegistry
		nameAt: aClass soilBehaviorIdentifier
		ifAbsent: nil.

	objectId ifNotNil: [ 
		behaviorDescription := (objectId index == 2)
			ifTrue: [ ^ SoilBehaviorDescription meta ]
			ifFalse: [ (self objectWithId: objectId)
				ifNotNil: [ :object | object objectId: objectId ]
				ifNil: [
					"The behavior registry's name index is visible immediately across
					transactions the moment any transaction commits a new description,
					unlike the object data itself which stays scoped to this transaction's
					own readVersion. A transaction opened just before such a commit can
					see the registry entry yet find nothing at its own snapshot version.
					Fetch it at its current/latest version instead of raising -- it's schema
					metadata, not data subject to this transaction's isolation."
					(self latestObjectWithId: objectId)
						ifNotNil: [ :object | object objectId: objectId ]
						ifNil: [ Error signal: ('could not find object with ', objectId asString, ' for class ', aClass name, ' in transaction ', self printString) ] ] ].
		"the description in the database might not be current, if not, we create a new one later"
		behaviorDescription isCurrent 
			ifTrue: [ ^ behaviorDescription ] ].

	"behaviorDescription is only set if we've found an old version"
	behaviorDescription 
		ifNotNil: [ 
			"modify existing description and increment version"
			behaviorDescription 
				initializeFromBehavior: aClass;
				incrementVersion.
			"add a new version record to keep the previous position"
			self makeNewVersion: behaviorDescription.
			"remember this behavior so its new, now-persisted version can be appended to
			SoilBehaviorRegistrys cached version history once this transaction commits
			(see SoilTransaction>>updateBehaviorHistoryCachesAfterCommit)"
			changedBehaviorDescriptions add: behaviorDescription ]
		ifNil: [  
			"this is a new description with version 1"
			behaviorDescription := (SoilBehaviorDescription for: aClass)
				beFirstVersion;
				objectId: self newMetaObjectId.
			self atObjectId: behaviorDescription objectId putObject: behaviorDescription. ].
	behaviorDescriptions
		at: aClass soilBehaviorIdentifier
		put: behaviorDescription.
	^ behaviorDescription
]

{ #category : #api }
SoilTransaction >> behaviorDescriptionWithObjectId: objectId andVersion: version [ 
	idMap 
		at: objectId
		ifPresent: [ :record | 
			(record object version = version)
				ifTrue: [ ^ record object ] ].

	^ self behaviorRegistry behaviorDescriptionWithIndex: objectId index andVersion: version transaction: self
]

{ #category : #accessing }
SoilTransaction >> behaviorRegistry [
	^ soil behaviorRegistry 
]

{ #category : #api }
SoilTransaction >> behaviorVersionsUpTo: aSOBehaviorDescription [ 
	^ self behaviorRegistry 
		behaviorVersionsUpTo: aSOBehaviorDescription
		transaction: self .
	
]

{ #category : #accessing }
SoilTransaction >> buildJournal [
	self journal index: writeVersion.
	"the ids of the new objects are set, so the entries of the derived indexes that were held back for
	one of them can be written. They go in before the journal is normalized and checked for conflicts,
	as any entry of a key"
	self flushDeferredKeys.
	self normalizeJournal.
	"add entries for updating the last index of each modified 
	segment"
	lastObjectIndexes keysAndValuesDo: [ :segment :index |
		journal addEntry: (SoilUpdateSegmentIndexEntry new 
			segment: segment;
			index: index value) ].
	"create entries for all new objects and new object versions"
	commitStrategy records do: [ :record |
		record version: writeVersion.
		journal addEntries: record asJournalEntry ].
	"for all new objects with a new behavior we create an entry to
	add the behavior"
	behaviorDescriptions do: [ :description |
		journal addEntry: (SoilNewBehaviorEntry new 
			identifier: description value behaviorIdentifier;
			objectId: description objectId) ].
	"update the global database version"
	journal addEntry: (SoilUpdateDatabaseVersion new 
		databaseVersion: writeVersion;
		previousDatabaseVersion: readVersion).
	journal addEntry: (SoilCommitTransactionEntry new 
		committedAt: DateAndTime now;
		yourself).
	^ journal
]

{ #category : #accessing }
SoilTransaction >> buildWriteVersion [
	"first we lock the database version so it cannot be modified while we are 
	checkpointing"
	self addLock: (soil lockDatabaseVersionFor: self).
	"Now the version is locked. We can read it again to have the real version and
	increment"
	^ soil control databaseVersion + 1 
]

{ #category : #adding }
SoilTransaction >> cancelDeferredKey: aDeferredKey [
	"the entry that was held back for aDeferredKey is not wanted any more: it was never written, so it is
	only taken out of the held back ones. Answers whether it was there"
	| entry |
	deferredKeys ifNil: [ ^ false ].
	entry := deferredKeys detect: [ :each | each key = aDeferredKey ] ifNone: [ ^ false ].
	deferredKeys remove: entry.
	^ true
]

{ #category : #accessing }
SoilTransaction >> commit [
	self assertUsable.
	self transactionManager commitTransaction: self 
]

{ #category : #actions }
SoilTransaction >> commitAndContinue [
	self assertUsable.
	self transactionManager commitAndContinueTransaction: self 
]

{ #category : #accessing }
SoilTransaction >> commitStrategy [
	^ commitStrategy
]

{ #category : #actions }
SoilTransaction >> continue [
	"what was committed is now what I read: the records, the read version and an empty
	journal. That holds for a commit without records as well. One that only changed
	indexes used to keep its journal and its read version: the next commit wrote its key
	entries a second time, and found its own commit among the transactions since it read"
	writeVersion ifNil: [ ^ self ].
	flushedKeys := false.
	commitStrategy records do: [ :record | | persistentRecord |
		persistentRecord := record asPersistentClusterVersion.
		objectMap at: record object put: persistentRecord.
		idMap at: record objectId put: persistentRecord ].
	commitStrategy reset.
	self flag: #todo.
	"we change the readVersion here so we can read back the 
	objects we've just changed. But we do not check if all the
	not-updated objects are still at a current state. So there 
	can be objects that are out-of-date. Reading will read old 
	state and writing to them will make the transaction commit 
	fail because then there is a concurrent modification"
	readVersion := writeVersion.
	writeVersion := nil.
	journal := nil.
	lastObjectIndexes := nil
]

{ #category : #accessing }
SoilTransaction >> database [
	^ soil
]

{ #category : #adding }
SoilTransaction >> deferKey: aDeferredKey objectId: anObjectId [
	"holds back the entry of a derived index for aDeferredKey, whose attribute holds the id of an object that is new
	in this transaction and has no index yet. It is written when the journal is built, see #flushDeferredKeys"
	(deferredKeys ifNil: [ deferredKeys := OrderedCollection new ]) add: aDeferredKey -> anObjectId
]

{ #category : #accessing }
SoilTransaction >> deferredObjectIdFor: aDeferredKey [
	"the object id the entry that is held back for aDeferredKey is for, nil if there is none"
	deferredKeys ifNil: [ ^ nil ].
	^ deferredKeys
		detect: [ :each | each key = aDeferredKey ]
		ifFound: [ :each | each value ]
		ifNone: [ nil ]
]

{ #category : #committing }
SoilTransaction >> detectIndexConflicts [
	"the commit applies the key entries of the journal to the persistent indexes. Before
	the journal is written, see whether another transaction changed a key this one changes.
	Applied anyway, a removal of a key that is gone fails after the journal is written, and
	two transactions that move or put the same key overwrite each other without a word.

	Both sides are at hand: my keys are in my journal, theirs in the journals of the
	transactions committed since I read. Most of the time there is none, and that is all
	there is to see. With duplicate keys the same key is no conflict, the same key and
	value is"
	| ours valueOf |
	writeVersion - 1 > readVersion ifFalse: [ ^ self ].
	valueOf := [ :entry |
		(entry isKindOf: SoilAddKeyEntry)
			ifTrue: [ entry value ]
			ifFalse: [ entry oldValue ] ].
	ours := SoilJournalEntriesByKey new.
	journal entries do: [ :each |
		each modifiesIndex ifTrue: [ ours add: each ] ].
	ours isEmpty ifTrue: [ ^ self ].
	readVersion + 1 to: writeVersion - 1 do: [ :version | | committed |
		committed := soil journal
			transactionJournalAt: version
			ifAbsent: [
				"what the transaction did is not known any more, so it cannot be ruled out"
				^ SoilIndexHasConcurrentChange new
					indexId: ours anyIndexId;
					signal ].
		committed entries do: [ :theirs |
			theirs modifiesIndex ifTrue: [
				(ours entriesFor: theirs) do: [ :mine |
					(((soil objectRepository segmentAt: mine segment) indexAt: mine id) hasUniqueKeys or: [
						SoilIndexItemsPage value: (valueOf value: mine) matches: (valueOf value: theirs) ])
							ifTrue: [
								^ SoilIndexHasConcurrentChange new
									objectId: (valueOf value: mine);
									indexId: mine id;
									key: mine key;
									signal ] ] ] ] ]
]

{ #category : #accessing }
SoilTransaction >> errorOnWriteAttempts [ 
	commitStrategy errorOnWriteAttempts 
]

{ #category : #'api - debugging' }
SoilTransaction >> findObject: aBlock [ 
	"scan all records in the database where the materialized object matches 
	the condition in aBlock. Return the object of the record instead"
	^ (self findRecord: [:record | aBlock value: record materializeObject ]) object
]

{ #category : #api }
SoilTransaction >> findRecord: aBlock [ 
	"scan all connected records in the database until one matches 
	the condition in aBlock"
	 ^ (SoilFindRecordsVisitor new  
		returnFirst;
		find: aBlock 
		in: self;
		records)
			ifNotEmpty: [ :records | records first ] 
			ifEmpty: [ nil ] 
]

{ #category : #'api - debugging' }
SoilTransaction >> findRecords: aBlock [ 
	"scan all connected records in the database until one matches 
	the condition in aBlock."
	 ^ SoilFindRecordsVisitor new 
		find: aBlock 
		in: self;
		records
]

{ #category : #committing }
SoilTransaction >> flushDeferredKeys [
	"writes the entries that were held back for a key with the id of a new object, now that the ids are set, in the
	order they were held back, to the index and the journal as an entry that was not held back is. All keys are
	made before one entry is written: an id that is not set, the object was not committed, fails the commit with a
	SoilUnsupportedError and nothing is written"
	| entries keys |
	deferredKeys ifNil: [ ^ self ].
	entries := deferredKeys.
	keys := entries collect: [ :each | each key resolve ].
	flushedKeys := true.
	entries with: keys do: [ :each :bytes |
		each key index addKey: bytes objectId: each value ].
	deferredKeys := nil
]

{ #category : #testing }
SoilTransaction >> hasChanges [
	"before committing a transaction collects changes in the journal. While committing
	recordsToCommit gets populated. We want to ask for modifications regardless of the
	phase of the transaction so we check both"
	^ commitStrategy hasChanges or: [
			self hasJournalEntries or: [ needsCheckpoint == true ] ]
]

{ #category : #testing }
SoilTransaction >> hasJournalEntries [ 
	
	^ journal notNil and: [ journal size > 1 ]
]

{ #category : #accessing }
SoilTransaction >> ignoreWriteAttempts [ 
	commitStrategy ignoreWriteAttempts 
]

{ #category : #initialization }
SoilTransaction >> initialize [ 
	super initialize.
	idMap := Dictionary new.
	objectMap := IdentityDictionary new.
	behaviorDescriptions := Dictionary new.
	locks := OrderedCollection new.
	indexUpdatesToCommit := OrderedCollection new.
	changedBehaviorDescriptions := OrderedCollection new.
	commitValidations := OrderedCollection new.
	self beAutomaticWriteTracking
]

{ #category : #api }
SoilTransaction >> initializeObjectId: anObjectId [
	| segment assoc |
	anObjectId isInitialized ifTrue: [ SoilObjectIdAlreadyInitialized signal: 'object id is already initialized: ', anObjectId asString ].
	segment := self objectRepository segmentAt: anObjectId segment.
	"maintain last object indexes per segment"
	assoc := lastObjectIndexes 
		at: segment 
		ifAbsentPut: [ 
			self addLock: (segment lockLastObjectIndexFor: self).
			segment lastObjectIndex -> segment lastObjectIndex ].
	"we use an association here to keep the version read from database
	as well as the new version"
	assoc value: assoc value + 1.
	anObjectId index: assoc value
]

{ #category : #testing }
SoilTransaction >> isAborted [
	^ idMap isNil and: [objectMap isNil]
]

{ #category : #testing }
SoilTransaction >> isAutoMigrating [
	^ commitStrategy isAutoMigrating 
]

{ #category : #testing }
SoilTransaction >> isConsumed [
	"whether the commit failed after it had written the entries it held back for the ids of new objects, see
	SoilTransactionConsumed"
	^ consumed == true
]

{ #category : #testing }
SoilTransaction >> isPersistent: anObject [
	^ self isRoot: anObject
]

{ #category : #testing }
SoilTransaction >> isReadOnly [ 
	^ self isWritable not
]

{ #category : #testing }
SoilTransaction >> isRoot: anObject [
	self flag: #todo.
	"this is surely not true but a shortcut for now"
	^ (objectMap 
		at: anObject theNonSoilProxy 
		ifAbsent: nil) notNil
]

{ #category : #testing }
SoilTransaction >> isWritable [
	^ commitStrategy isWritable
]

{ #category : #accessing }
SoilTransaction >> journal [ 
	self assertUsable.
	^ journal ifNil: [ 
		journal := self newJournal ]
]

{ #category : #private }
SoilTransaction >> latestObjectWithId: objectId [
	"Like #objectWithId: but reads the record at its current/latest version
	instead of restricting the lookup to this transaction's readVersion. Used
	only for behavior descriptions (see #behaviorDescriptionFor:), which are
	schema metadata expected to be visible cross-transaction the instant
	they're committed, not ordinary data subject to snapshot isolation."
	| record |
	idMap ifNil: [ ^ nil ].
	idMap
		at: objectId
		ifPresent: [ :cached | ^ cached object ].
	record := [ self objectRepository at: objectId ]
		on: SoilIndexOutOfRange
		do: [ :error | nil ].
	^ record
		ifNotNil: [
			self materializeRecord: record.
			idMap at: objectId put: record.
			objectMap at: record object put: record.
			record object
				soilLoadedIn: self;
				yourself ]
]

{ #category : #api }
SoilTransaction >> lockObjectId: aSOObjectId [ 
	^ self objectRepository lockObjectId: aSOObjectId for: self
]

{ #category : #public }
SoilTransaction >> makeNewVersion: classDescription [
	| record |
	record := objectMap at: classDescription.
	commitStrategy addRecord: record asNewClusterVersion
]

{ #category : #api }
SoilTransaction >> makeRoot: anObject [ 
	"An object this transaction already holds a record for is a cluster root already, and
	saying so a second time changes nothing - so it is not a write attempt, and a
	read-only transaction can answer it.

	SoilPersistentDictionary>>ensureValuesAreRoot sends this for every value each time the
	dictionary is serialized, which is how reading turned into a refusal: exporting from a
	database opened read-only died on the first persistent dictionary it met, although
	every one of its values had come out of that same database as a root."
	| object objectId |
	object := anObject theNonSoilProxy.
	(objectMap at: object ifAbsent: [ nil ]) ifNotNil: [ :record | ^ record objectId ].
	self isWritable ifFalse: [ 
		SoilWriteOnReadOnlyTransaction new 
			object: anObject;
			signal ].
	objectId := self addClusterObject: object.
	anObject soilClusterRootIn: self.
	^ objectId

]

{ #category : #public }
SoilTransaction >> markDirty: anObject [

	commitStrategy markDirty: anObject
]

{ #category : #public }
SoilTransaction >> markNeedsCheckpoint [
	"used by operations that write directly to segments, bypassing the normal
	markDirty:/commitStrategy tracking (see SoilGraphImporter>>import), to make sure
	needsCommit is true so SoilTransactionManager>>commitTransaction: checkpoints and
	persists those writes - without requiring anything to be re-serialized through the
	normal, tracked path"
	needsCheckpoint := true
]

{ #category : #api }
SoilTransaction >> materializeRecord: record [
	| materializer |
	materializer := self newMaterializer.
	record
		transaction: self;
		materializeObjectUsing: materializer.
	
	commitStrategy 
		recordMaterialized: record 
		materializer: materializer.
		
	^ record 
]

{ #category : #testing }
SoilTransaction >> needsCommit [

	^ self isWritable and: [ self hasChanges ]
]

{ #category : #'instance creation' }
SoilTransaction >> newClusterVersion [
	^ SoilNewClusterVersion new
		changed: true; 
		transaction: self.
]

{ #category : #accessing }
SoilTransaction >> newJournal [
	journal := SoilTransactionJournal new.
	journal addEntry: (SoilBeginTransactionEntry new
		readVersion: readVersion; 
		createdAt: createdAt).
	^ journal

]

{ #category : #'instance creation' }
SoilTransaction >> newMaterializer [
	^ soil newMaterializer 
		transaction: self;
		yourself
]

{ #category : #'instance creation' }
SoilTransaction >> newMetaObjectId [
	^ self objectRepository newMetaObjectId
]

{ #category : #'instance creation' }
SoilTransaction >> newObjectId [ 
	^ self objectRepository newObjectId
]

{ #category : #'instance creation' }
SoilTransaction >> newPersistentClusterVersion [
	^ SoilPersistentClusterVersion new
		transaction: self.
]

{ #category : #accessing }
SoilTransaction >> newSerializer [
	^ self newSerializer: soil serializerClass
]

{ #category : #accessing }
SoilTransaction >> newSerializer: aSerializerClass [
	^ (soil newSerializer: aSerializerClass)
		transaction: self;
		yourself
]

{ #category : #committing }
SoilTransaction >> normalizeJournal [
	"the journal holds the changes in the order they were made. Before anything is validated
	or written it is brought into the form that is applied"
	journal dropKeysAddedAndRemovedAgain
]

{ #category : #accessing }
SoilTransaction >> objectAt: anObjectId ifAbsent: aBlock [
	self assertUsable.
	idMap ifNil: [ 
		SoilTransactionAlreadyAborted signal: 'this transaction has already been aborted' ].

	idMap 
		at: anObjectId 
		ifPresent: [ :record | ^ record object ]
		ifAbsent: aBlock 
]

{ #category : #api }
SoilTransaction >> objectIdOf: anObject [ 
	^ anObject isSoilProxy
		ifTrue: [ anObject objectId ]
		ifFalse: [ (objectMap at: anObject) objectId ].
	
]

{ #category : #accessing }
SoilTransaction >> objectIndex [
	^ objectMap
]

{ #category : #accessing }
SoilTransaction >> objectMap [
	^ objectMap
]

{ #category : #api }
SoilTransaction >> objectRepository [ 
	^ soil objectRepository
]

{ #category : #api }
SoilTransaction >> objectWithId: objectId [
	self assertUsable.
	idMap ifNil: [
		SoilTransactionAlreadyAborted signal: 'this transaction has already been aborted' ].

	idMap
		at: objectId
		ifPresent: [ :record | ^ record object ].

	^ (self readRecordWithId: objectId)
		ifNotNil: [ :record |
			idMap at: objectId put: record.
			objectMap at: record object put: record.
			record object
				soilLoadedIn: self;
				yourself ]
]

{ #category : #printing }
SoilTransaction >> printOn: aStream [ 
	aStream << 'transaction read: ' << readVersion asString << ', write: ' << writeVersion asString
]

{ #category : #api }
SoilTransaction >> proxyForObjectId: aSOObjectId [ 
	^ aSOObjectId asSoilObjectProxy 
		transaction: self
]

{ #category : #private }
SoilTransaction >> readRecordWithId: objectId [
	"the record of objectId at my read version, materialized, or nil when there is none.

	A read or a materialization that fails with an error that is not Soil's is said as
	Soil's: SoilUnreadableRecord, naming the object, the position and the size of the
	file. Without that, a record that runs off the end of its file says 'receiver of < is
	nil' to whoever touched a proxy, and nothing tells them it was the store and not
	their own code -- a queue gives work up on a failure of its own code and comes back
	for one of the store. The record named is the one asked for: a failure deeper in its
	materialization, in the behavior description of its class, say, is said under it.

	What Soil says itself passes as it is: a SoilError, and a SoilSerializerError of the
	serializer below -- a layout that cannot be migrated is that, and whoever reads may be
	waiting for exactly it"

	^ [ (self recordWithId: objectId)
		ifNotNil: [ :record | self materializeRecord: record ] ]
		on: Error - SoilError - SoilSerializerError
		do: [ :error |
			(SoilUnreadableRecord
				objectId: objectId
				version: readVersion
				in: ([ self objectRepository segmentAt: objectId segment ]
					on: Error
					do: [ nil ])
				reason: error) signal ]
]

{ #category : #accessing }
SoilTransaction >> readVersion [
	self assertUsable.
	^ readVersion
]

{ #category : #accessing }
SoilTransaction >> readVersion: anInteger [ 
	readVersion := anInteger
]

{ #category : #api }
SoilTransaction >> recordWithId: objectId [
	(objectId isInitialized) ifFalse: [ SoilIndexOutOfRange signal: 'object id ', objectId printString, ' needs index greater than zero' ].
	^ self objectRepository 
		at: objectId 
		version: readVersion
]

{ #category : #accessing }
SoilTransaction >> registerRecord: record [
	record objectId ifNil: [ Error signal: 'register record needs an objectId' ].
	record object ifNil: [ Error signal: 'register record needs an object' ].
	idMap at: record objectId put: record.
	objectMap at: record object put: record
]

{ #category : #api }
SoilTransaction >> releaseLocks [
	locks copy do: [ :lock | self removeLock: lock ]
]

{ #category : #adding }
SoilTransaction >> removeLock: aLock [ 
	aLock release.
	locks remove: aLock
]

{ #category : #accessing }
SoilTransaction >> resetLastObjectIndexes [
	lastObjectIndexes := Dictionary new
]

{ #category : #committing }
SoilTransaction >> runCommitValidations [
	commitValidations do: [ :each | each validateIn: self ]
]

{ #category : #accessing }
SoilTransaction >> root [

	^ self objectWithId: SoilObjectId root
]

{ #category : #accessing }
SoilTransaction >> root: anObject [
	self 
		atObjectId: SoilObjectId root 
		putObject: anObject.
	anObject soilClusterRootIn: self
]

{ #category : #accessing }
SoilTransaction >> segmentAt: anInteger [ 
	^ self objectRepository segmentAt: anInteger 
]

{ #category : #initialization }
SoilTransaction >> setWriteVersion: anInteger [ 
	"This is only used for replaying a journal and such 
	where a transaction does not get set up properly"
	(anInteger > readVersion) ifFalse: [ 
		SoilInvalidWriteVersion signal: 'write version ', anInteger asString , ' is not greater than read version ', readVersion asString ]. 
	writeVersion := anInteger 
]

{ #category : #accessing }
SoilTransaction >> soil [
	^ soil
]

{ #category : #accessing }
SoilTransaction >> soil: aSoil [ 
	soil := aSoil
]

{ #category : #accessing }
SoilTransaction >> start [
	createdAt := DateAndTime now
]

{ #category : #accessing }
SoilTransaction >> transactionManager [ 
	^ soil transactionManager
]

{ #category : #public }
SoilTransaction >> updateBehaviorHistoryCachesAfterCommit [
	"After a successful commit, any new behavior version created during this transaction
	is now durably persisted - extend SoilBehaviorRegistrys cached version history for
	each of them in place (O(1) append, no reload of the whole history from disk).
	Must only be called after a successful commit, never on abort - an aborted
	transaction must not be able to change shared, cross-transaction state."
	changedBehaviorDescriptions isEmpty ifTrue: [ ^ self ].
	changedBehaviorDescriptions do: [ :description |
		soil behaviorRegistry
			appendCommittedVersion: description
			forIndex: description objectId index ].
	changedBehaviorDescriptions := OrderedCollection new
]

{ #category : #accessing }
SoilTransaction >> writeVersion [
	^ writeVersion
]
