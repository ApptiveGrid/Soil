Class {
	#name : #SoilTrackingVisitorTest,
	#superclass : #TestCase,
	#instVars : [
		'soil'
	],
	#category : #'Soil-Core-Tests-Visitor'
}

{ #category : #helpers }
SoilTrackingVisitorTest >> commitIndexOfManyPages [
	"an index with enough values to be several pages long; answers the index as the segment holds it"
	| tx dict indexId index |
	tx := soil newTransaction.
	dict := (SoilIndexedDictionary newWithBackend: SoilSkipList)
		keySize: 10;
		maxLevel: 8;
		yourself.
	tx root: (SoilTestGraphRoot new 
		nested: (SoilTestNestedObject new 
			label: #v1;
			reference: dict;
			yourself);
		yourself).
	tx makeRoot: tx root nested.
	tx makeRoot: dict.
	1 to: 600 do: [ :each | dict at: each put: each ].
	tx commit.
	tx := soil newTransaction.
	indexId := tx root nested reference id.
	tx abort.
	index := (soil objectRepository segmentAt: 1) indexAt: indexId.
	self assert: (index headerPage rightAt: 1) > 0.
	^ index
]

{ #category : #helpers }
SoilTrackingVisitorTest >> commitSampleGraph [
	"two clusters, the second in two versions, and an index with two values"
	| tx dict |
	tx := soil newTransaction.
	dict := (SoilIndexedDictionary newWithBackend: SoilSkipList)
		keySize: 10;
		maxLevel: 8;
		yourself.
	tx root: (SoilTestGraphRoot new 
		nested: (SoilTestNestedObject new 
			label: #v1;
			reference: dict;
			yourself);
		yourself).
	tx makeRoot: tx root nested.
	tx makeRoot: dict.
	dict at: 1 put: (SoilTestNestedObject new label: #one).
	dict at: 2 put: (SoilTestNestedObject new label: #two).
	tx commit.
	tx := soil newTransaction.
	tx root nested label: #v2.
	tx markDirty: tx root nested.
	tx commit
]

{ #category : #helpers }
SoilTrackingVisitorTest >> recordWithTwoVersions [
	"the current record of an object of the sample graph that has a previous version, as
	the segment holds it"
	| segment |
	segment := soil objectRepository segmentAt: 1.
	1 to: segment lastObjectIndex do: [ :index |
		(segment basicAt: index ifAbsent: [ nil ]) ifNotNil: [ :record |
			record hasPreviousVersion ifTrue: [ ^ record ] ] ].
	^ self fail: 'no object with two versions'
]

{ #category : #running }
SoilTrackingVisitorTest >> setUp [
	super setUp.
	soil := (Soil new path: 'soil-tracking-tests')
		destroy;
		initializeFilesystem;
		yourself
]

{ #category : #running }
SoilTrackingVisitorTest >> tearDown [
	super tearDown.
	soil ifNotNil: [ soil close ]
]

{ #category : #tests }
SoilTrackingVisitorTest >> testABrokenChainOfABehaviorDescriptionOffersNoCut [
	"a link from a description to its previous version that cannot be followed is named as
	in any other segment, but no cut is offered: objects name a version of a description
	by its number, and what a cut gives up are versions they may be written with"
	| segment descriptionId record tracker finding |
	self commitSampleGraph.
	segment := soil objectRepository metaSegment.
	descriptionId := soil behaviorRegistry
		nameAt: SoilTestNestedObject soilBehaviorIdentifier
		ifAbsent: [ nil ].
	record := segment basicAt: descriptionId index ifAbsent: [ nil ].
	segment at: descriptionId index putBytes: (record copy
		previousVersionPosition: 100000000;
		serialize).
	tracker := SoilDatabaseConsistencyTracker new.
	SoilTrackingVisitor new
		addTracker: tracker;
		track: soil.
	finding := tracker findings detect: [ :each | each class = SoilBrokenVersionChain ].
	self assert: finding objectId segment equals: 0.
	self assert: finding objectId index equals: descriptionId index.
	self assert: finding repairActions isEmpty
]

{ #category : #tests }
SoilTrackingVisitorTest >> testAChainThatLeadsIntoARecordWrittenOverItIsCutAtItsLastRecord [
	"in 65bba342 a commit that overlapped three others wrote a record of 1:78052 over the
	first versions of 1:78057, 1:78058 and 1:78059. Two of their chains led into it, to
	heads with small versions that passed the order check and descriptions that are not
	there: the check offered the cut behind them, and what they named stayed"
	| tx ids segment clusters leftover carrier carrierPosition payloadStart leftoverPositions lastRecords tracker brokenChains repair |
	"two objects with three versions each"
	tx := soil newTransaction.
	tx root: (SoilTestGraphRoot new 
		nested: (SoilTestNestedObject new 
			label: #one;
			reference: (SoilTestNestedObject new label: #one; yourself);
			yourself);
		yourself).
	tx makeRoot: tx root nested.
	tx makeRoot: tx root nested reference.
	tx commit.
	#( #two #three ) do: [ :label |
		tx := soil newTransaction.
		tx root nested label: label.
		tx root nested reference label: label.
		tx markDirty: tx root nested.
		tx markDirty: tx root nested reference.
		tx commit ].
	tx := soil newTransaction.
	ids := { 
		(tx objectIdOf: tx root) index.
		(tx objectIdOf: tx root nested) index. 
		(tx objectIdOf: tx root nested reference) index }.
	tx abort.
	segment := soil objectRepository segmentAt: 1.
	clusters := ids allButFirst collect: [ :index | segment basicAt: index ifAbsent: [ nil ] ].
	"what is left of a first version under the record written over it: a head of version 1
	that names a description that is not there and leads on beyond the file"
	leftover := [ :descriptionIndex | 
		SoilPersistentClusterVersion new
			version: 1;
			previousVersionPosition: 100000000;
			behaviorDescriptions: { (SoilVersionedObjectId segment: 0 index: descriptionIndex) version: 1; yourself };
			bytes: (ByteArray new: 8);
			serialize ].
	"the record of a third object, the root, with the two heads in its payload"
	carrier := (segment basicAt: ids first ifAbsent: [ nil ]) copy
		bytes: (ByteArray new: 16), (leftover value: 9998), (ByteArray new: 16), (leftover value: 9999);
		yourself.
	carrierPosition := segment at: ids first putBytes: carrier serialize.
	payloadStart := carrierPosition + carrier serialize size - carrier bytes size.
	leftoverPositions := { 
		payloadStart + 16. 
		payloadStart + 16 + (leftover value: 9998) size + 16 }.
	"each object: its current version, and before it a real record whose link leads into
	the record of the third object"
	lastRecords := clusters withIndexCollect: [ :cluster :n | | previous position |
		previous := segment recordAtPosition: cluster previousVersionPosition.
		position := segment at: cluster objectId index putBytes: (previous copy
			previousVersionPosition: (leftoverPositions at: n);
			serialize).
		segment at: cluster objectId index putBytes: (cluster copy
			previousVersionPosition: position;
			serialize).
		position ].
	tracker := SoilDatabaseConsistencyTracker new.
	SoilTrackingVisitor new
		addTracker: tracker;
		track: soil.
	brokenChains := tracker findings select: [ :each | each class = SoilBrokenVersionChain ].
	self 
		assert: (brokenChains collect: [ :each | each position ]) asSet 
		equals: lastRecords asSet.
	self assert: (tracker findings noneSatisfy: [ :each | each class = SoilMissingBehaviorDescription ]).
	repair := (SoilRepairVisitor on: soil)
		repair: (brokenChains collect: [ :each | SoilRepairAction fromDictionary: each repairActions first asDictionary ]);
		yourself.
	self assert: repair failed isEmpty.
	tracker := SoilDatabaseConsistencyTracker new.
	SoilTrackingVisitor new
		addTracker: tracker;
		track: soil.
	self assert: tracker findings isEmpty
]

{ #category : #tests }
SoilTrackingVisitorTest >> testACutOfABrokenVersionChainMakesTheObjectReadableAgain [
	| segment broken tracker finding repair index versionsBefore |
	self commitSampleGraph.
	segment := soil objectRepository segmentAt: 1.
	broken := self recordWithTwoVersions.
	index := broken objectId index.
	versionsBefore := (segment allVersionsAt: index) size.
	"the current version written again with a link to the previous one that leads beyond
	the file. It keeps its version number: a newer one would send the visitor itself into
	the chain, to find the version it is asked for"
	segment at: index putBytes: (broken copy
		previousVersionPosition: 100000000;
		serialize).
	tracker := SoilDatabaseConsistencyTracker new.
	SoilTrackingVisitor new
		addTracker: tracker;
		track: soil.
	finding := tracker findings detect: [ :each | each class = SoilBrokenVersionChain ].
	self assert: finding repairActions size equals: 1.
	self deny: finding defaultRepairAction notNil.
	repair := (SoilRepairVisitor on: soil)
		repair: { SoilRepairAction fromDictionary: finding repairActions first asDictionary };
		yourself.
	self assert: repair failed isEmpty.
	self assert: (segment allVersionsAt: index) size equals: 1.
	tracker := SoilDatabaseConsistencyTracker new.
	SoilTrackingVisitor new
		addTracker: tracker;
		track: soil.
	self assert: (tracker findings noneSatisfy: [ :each | each class = SoilBrokenVersionChain ])
]

{ #category : #tests }
SoilTrackingVisitorTest >> testADescriptionThatIsNotThereIsNamedOnceWithTheObjectThatReferredToIt [
	| record tracker visitor |
	self commitSampleGraph.
	record := self recordWithTwoVersions copy.
	record behaviorDescriptions: { (SoilVersionedObjectId segment: 0 index: 9999) version: 1; yourself }.
	tracker := SoilDatabaseConsistencyTracker new.
	visitor := SoilTrackingVisitor new soil: soil; yourself.
	tracker trackCluster: record in: visitor.
	tracker trackCluster: record in: visitor.
	self assert: tracker findings size equals: 1.
	self assert: tracker findings first class equals: SoilMissingBehaviorDescription.
	self assert: tracker findings first descriptionId index equals: 9999
]

{ #category : #tests }
SoilTrackingVisitorTest >> testADescriptionThatIsThereIsLookedUpOnce [
	"a chain of a million versions refers to a handful of descriptions a million times"
	| record tracker visitor |
	self commitSampleGraph.
	record := self recordWithTwoVersions.
	tracker := SoilDatabaseConsistencyTracker new.
	visitor := SoilTrackingVisitor new soil: soil; yourself.
	tracker trackCluster: record in: visitor.
	self assert: tracker findings isEmpty.
	self assert: (record behaviorDescriptions allSatisfy: [ :each | 
		each index = 2 or: [ tracker presentDescriptions includes: each index ] ])
]

{ #category : #tests }
SoilTrackingVisitorTest >> testADescriptionVersionThatIsNotInItsChainIsNamed [
	| record tracker visitor versioned |
	self commitSampleGraph.
	record := self recordWithTwoVersions.
	versioned := record behaviorDescriptions first.
	record := record copy.
	record behaviorDescriptions: { (SoilVersionedObjectId segment: 0 index: versioned index) version: 99; yourself }.
	tracker := SoilApplicationConsistencyTracker new.
	visitor := SoilTrackingVisitor new soil: soil; transaction: soil newTransaction; yourself.
	[ tracker trackCluster: record in: visitor ] ensure: [ visitor transaction abort ].
	self assert: (tracker findings anySatisfy: [ :each | 
		each class = SoilMissingBehaviorDescription and: [ each version = 99 ] ])
]

{ #category : #tests }
SoilTrackingVisitorTest >> testAFailingRepairActionIsKeptAndTheOthersGoOn [
	| tx indexId index missing repair |
	self commitSampleGraph.
	tx := soil newTransaction.
	indexId := tx root nested reference id.
	tx abort.
	index := (soil objectRepository segmentAt: 1) indexAt: indexId.
	index headerPage size: 5.
	missing := SoilRecomputeIndexSize segment: 1 indexId: 'noSuchIndex'.
	repair := (SoilRepairVisitor on: soil)
		repair: { missing. SoilRecomputeIndexSize segment: 1 indexId: indexId };
		yourself.
	self assert: repair failed size equals: 1.
	self assert: repair failed first key equals: missing.
	self assert: repair repaired size equals: 1.
	self assert: index headerPage size equals: 2
]

{ #category : #tests }
SoilTrackingVisitorTest >> testAFindingWithoutRepairOffersNoAction [
	| finding |
	finding := SoilObjectIdOutsideSegment objectId: (SoilObjectId segment: 2 index: 1) reason: 'test'.
	self assert: finding repairActions isEmpty.
	self deny: finding isRepairable.
	self assert: finding defaultRepairAction isNil
]

{ #category : #tests }
SoilTrackingVisitorTest >> testAHeaderThatDoesNotKnowTheTailIsNamed [
	| index tracker finding |
	index := self commitIndexOfManyPages.
	index headerPage leftAt: 1 put: 1.
	tracker := SoilDatabaseConsistencyTracker new.
	SoilTrackingVisitor new
		addTracker: tracker;
		track: soil.
	self assert: tracker findings size equals: 1.
	finding := tracker findings first.
	self assert: finding class equals: SoilBrokenPageLink.
	self assert: finding indexId equals: index id.
	self assert: finding pageOffset equals: index headerPage offset.
	self assert: finding level equals: 1
]

{ #category : #tests }
SoilTrackingVisitorTest >> testALeftPointerThatDoesNotLeadBackIsNamedAtItsPage [
	| index second tracker finding |
	index := self commitIndexOfManyPages.
	second := index store pageAt: (index headerPage rightAt: 1).
	second leftAt: 1 put: 99.
	tracker := SoilDatabaseConsistencyTracker new.
	SoilTrackingVisitor new
		addTracker: tracker;
		track: soil.
	self assert: tracker findings size equals: 1.
	finding := tracker findings first.
	self assert: finding class equals: SoilBrokenPageLink.
	self assert: finding pageOffset equals: second offset.
	self assert: finding level equals: 1.
	self assert: finding segment equals: 1.
	"the first level is intact, so the links can be made again from it - and not as a default"
	self assert: finding isRepairable.
	self assert: finding repairActions first class equals: SoilRebuildSkipListLinks.
	self assert: finding defaultRepairAction isNil
]

{ #category : #tests }
SoilTrackingVisitorTest >> testALevelThatHasNoPageButTheHeaderMayHoldTheHeaderAsItsTail [
	"a level emptied by removing its last page has the header as its tail, a level never
	used has 0: both are what the skip list itself leaves behind"
	| index tracker top |
	index := self commitIndexOfManyPages.
	"the highest level that has no page but the header; the pages are given their levels by chance"
	top := (index headerPage level to: 1 by: -1) 
		detect: [ :each | (index headerPage rightAt: each) = 0 ] 
		ifNone: [ ^ self skip ].
	index headerPage leftAt: top put: 0.
	tracker := SoilDatabaseConsistencyTracker new.
	tracker checkLinksOf: index segment: (soil objectRepository segmentAt: 1) level: top.
	self assert: tracker findings isEmpty.
	index headerPage leftAt: top put: index headerPage offset.
	tracker checkLinksOf: index segment: (soil objectRepository segmentAt: 1) level: top.
	self assert: tracker findings isEmpty.
	"neither is a tail that is another page"
	index headerPage leftAt: top put: index headerPage offset + 1.
	tracker checkLinksOf: index segment: (soil objectRepository segmentAt: 1) level: top.
	self assert: tracker findings size equals: 1
]

{ #category : #tests }
SoilTrackingVisitorTest >> testALoopInTheFirstLevelOffersNoRepair [
	| index second tracker |
	index := self commitIndexOfManyPages.
	second := index store pageAt: (index headerPage rightAt: 1).
	second rightAt: 1 put: second offset.
	tracker := SoilDatabaseConsistencyTracker new.
	tracker trackIndex: index segment: (soil objectRepository segmentAt: 1) in: nil.
	self assert: tracker findings isNotEmpty.
	self assert: (tracker findings allSatisfy: [ :each | each repairActions isEmpty ])
]

{ #category : #tests }
SoilTrackingVisitorTest >> testALoopInTheRightPointersDoesNotHangTheVisitor [
	"the visitor reads the values of an index by the next pointers too, so it has to leave
	an index alone whose chain a tracker named. Without that this test never ends and is
	stopped by the time limit of the test case"
	| index second tracker counting |
	index := self commitIndexOfManyPages.
	second := index store pageAt: (index headerPage rightAt: 1).
	second rightAt: 1 put: second offset.
	tracker := SoilDatabaseConsistencyTracker new.
	counting := SoilTestCountingTracker new.
	SoilTrackingVisitor new
		addTracker: tracker;
		addTracker: counting;
		track: soil.
	self assert: (tracker findings anySatisfy: [ :each | 
		each class = SoilBrokenPageLink and: [ each pageOffset = second offset ] ]).
	self assert: (counting valuesOfIndex: index id) isEmpty
]

{ #category : #tests }
SoilTrackingVisitorTest >> testALoopInTheRightPointersIsNamedAndEnds [
	"the tracker is asked directly: the visitor reads the values of an index by its next
	pointers after the trackers and would not end on a loop either"
	| index second tracker |
	index := self commitIndexOfManyPages.
	second := index store pageAt: (index headerPage rightAt: 1).
	second rightAt: 1 put: second offset.
	tracker := SoilDatabaseConsistencyTracker new.
	tracker trackIndex: index segment: (soil objectRepository segmentAt: 1) in: nil.
	self assert: (tracker findings anySatisfy: [ :each | 
		each class = SoilBrokenPageLink and: [ each pageOffset = second offset ] ]).
	"the pages are not iterated on a broken chain"
	self assert: (tracker findings noneSatisfy: [ :each | each class = SoilIndexSizeDrift ])
]

{ #category : #tests }
SoilTrackingVisitorTest >> testAPreviousVersionBeyondTheFileIsNamed [
	| record tracker finding |
	self commitSampleGraph.
	record := self recordWithTwoVersions copy.
	record previousVersionPosition: 100000000.
	tracker := SoilDatabaseConsistencyTracker new.
	tracker trackCluster: record in: (SoilTrackingVisitor new soil: soil; yourself).
	self assert: tracker findings size equals: 1.
	finding := tracker findings first.
	self assert: finding class equals: SoilBrokenVersionChain.
	self assert: finding objectId equals: record objectId.
	self assert: finding position equals: record position
]

{ #category : #tests }
SoilTrackingVisitorTest >> testAPreviousVersionInForeignBytesWithAHugeCountEndsTheChain [
	"62398e23: the previous version of 1:30197 pointed into the bytes of another record,
	whose head read 530 million behavior descriptions, and the check asked for a
	collection of four gigabytes. Here the head reads version 1, previous 5 and 100000
	behavior descriptions, which cannot be in the bytes before the record after it"
	| marker tx objectsPath bytes position record tracker finding |
	marker := 'SOILNOISE' asByteArray.
	tx := soil newTransaction.
	tx root: (SoilTestNestedObject new label: marker, #[ 1 5 160 141 6 ], (ByteArray new: 16)).
	tx commit.
	self commitSampleGraph.
	objectsPath := ((soil objectRepository segmentAt: 1) instVarNamed: #objectFile) path.
	bytes := objectsPath binaryReadStreamDo: [ :in | in upToEnd ].
	position := (bytes indexOfSubCollection: marker startingAt: 1) - 1 + marker size.
	record := self recordWithTwoVersions copy.
	self assert: position < record position.
	record previousVersionPosition: position.
	tracker := SoilDatabaseConsistencyTracker new.
	tracker trackCluster: record in: (SoilTrackingVisitor new soil: soil; yourself).
	self assert: tracker findings size equals: 1.
	finding := tracker findings first.
	self assert: finding class equals: SoilBrokenVersionChain.
	self assert: finding position equals: record position.
	self assert: (finding reason includesSubstring: '100000 behavior descriptions cannot be in')
]

{ #category : #tests }
SoilTrackingVisitorTest >> testAPreviousVersionThatRunsIntoTheRecordAfterItIsNamedOnce [
	"in the accounts database a record's previous version pointed 23 bytes into a record
	a second writer had written over. The bytes there read as a head with a small version
	and descriptions that are not there, and the check named nineteen missing
	descriptions instead of one broken chain"
	| segment current index fakeHead carrier carrierPosition fakePosition position record tracker |
	self commitSampleGraph.
	segment := soil objectRepository segmentAt: 1.
	current := self recordWithTwoVersions.
	index := current objectId index.
	"a head that names a description that is not there and claims more payload than
	follows it"
	fakeHead := (SoilPersistentClusterVersion new
		version: 1;
		behaviorDescriptions: { (SoilVersionedObjectId segment: 0 index: 9999) version: 1; yourself };
		bytes: (ByteArray new: 100000);
		serialize) allButLast: 100000.
	"a record that carries the head in its payload, and behind it the current version
	written again with its link into the middle of that record"
	carrier := current copy bytes: (ByteArray new: 23), fakeHead; yourself.
	carrierPosition := segment at: index putBytes: carrier serialize.
	fakePosition := carrierPosition + carrier serialize size - fakeHead size.
	position := segment at: index putBytes: (current copy
		previousVersionPosition: fakePosition;
		serialize).
	record := (segment headAtPosition: position) objectId: current objectId; yourself.
	tracker := SoilDatabaseConsistencyTracker new.
	tracker trackCluster: record in: (SoilTrackingVisitor new soil: soil; yourself).
	self assert: tracker findings size equals: 1.
	self assert: tracker findings first class equals: SoilBrokenVersionChain.
	self assert: tracker findings first position equals: position.
	self assert: (tracker findings first reason includesSubstring: 'overlaps the record at').
	self assert: (tracker findings noneSatisfy: [ :each | each class = SoilMissingBehaviorDescription ])
]

{ #category : #tests }
SoilTrackingVisitorTest >> testARecordBeyondTheEndOfTheFileIsAFindingAndTheWalkGoesOn [
	"one record the check could not read ended the walk over a database of a million
	objects, and every object after it went unchecked. It is named, the others are read"
	| segment id visitor tracker counter finding |
	self commitSampleGraph.
	segment := soil objectRepository segmentAt: 1.
	id := SoilObjectId segment: 1 index: segment lastObjectIndex.
	(segment instVarNamed: #indexFile) at: id index putPosition: 100000000000.
	visitor := SoilTrackingVisitor new.
	tracker := visitor addTracker: SoilDatabaseConsistencyTracker new.
	counter := visitor addTracker: SoilTestCountingTracker new.
	visitor track: soil.
	self assert: tracker findings size equals: 1.
	finding := tracker findings first.
	self assert: finding kind equals: #unreadableRecord.
	self assert: finding objectId equals: id.
	self assert: finding position equals: 100000000000.
	self assert: finding fileSize < finding position.
	self assert: (finding asDictionary at: #objectId) equals: id printString.
	self deny: (counter clusters includes: id).
	self 
		assert: (counter clusters select: [ :each | each segment = 1 ]) asSet size 
		equals: segment lastObjectIndex - 1
]

{ #category : #tests }
SoilTrackingVisitorTest >> testARecordBeyondTheEndOfTheFileNamesItsObject [
	"a read that ran off the end of the file answered 'receiver of < is nil' and the
	check that walked a database for hours ended with it"
	| segment visitor id error |
	self commitSampleGraph.
	segment := soil objectRepository segmentAt: 1.
	id := SoilObjectId segment: 1 index: 2.
	(segment instVarNamed: #indexFile) at: 2 putPosition: 100000000000.
	visitor := SoilTrackingVisitor new soil: soil; yourself.
	error := [ visitor recordAt: id. nil ] on: SoilUnreadableRecord do: [ :each | each ].
	self assert: error notNil.
	self assert: error objectId equals: id.
	self assert: error position equals: 100000000000.
	self assert: error fileSize notNil.
	self assert: (error messageText includesSubstring: 'cannot be read')
]

{ #category : #tests }
SoilTrackingVisitorTest >> testARecordWithAnIndexThatIsNotThereIsNamedOnceAndTheWalkGoesOn [
	"a head with the ids of indexes that do not exist, an empty one among them: opening
	the empty one built the path 'indexes/.index', and what the walk met there ended the
	check of 689b5eaa after seconds. The payload is there, so the record is not
	named as empty and is followed - each id is named once, however often it is told"
	| segment id position visitor tracker counter |
	self commitSampleGraph.
	segment := soil objectRepository segmentAt: 1.
	id := SoilObjectId segment: 1 index: segment lastObjectIndex.
	"version 1, no previous version, no descriptions, no references, three index ids:
	the empty one, and 'abc' twice; a payload of one byte"
	position := (segment instVarNamed: #objectFile) 
		appendBytes: #[ 1 0 0 0 3 0 3 97 98 99 3 97 98 99 1 0 ].
	(segment instVarNamed: #indexFile) at: id index putPosition: position.
	visitor := SoilTrackingVisitor new.
	tracker := visitor addTracker: SoilDatabaseConsistencyTracker new.
	counter := visitor addTracker: SoilTestCountingTracker new.
	visitor track: soil.
	self assert: tracker findings size equals: 2.
	self assert: (tracker findings allSatisfy: [ :each | each class = SoilMissingIndex ]).
	self assert: (tracker findings collect: [ :each | each indexId ]) asSet equals: #( '' 'abc' ) asSet.
	self assert: (tracker findings allSatisfy: [ :each | each segment = 1 ]).
	self assert: tracker findings first kind equals: #missingIndex.
	self assert: tracker findings first repairActions isEmpty.
	self assert: (tracker findings first asDictionary at: #reason) isString.
	self
		assert: (counter clusters select: [ :each | each segment = 1 ]) asSet size
		equals: segment lastObjectIndex
]

{ #category : #tests }
SoilTrackingVisitorTest >> testARecordWithoutAnObjectCannotBeMaterialized [
	"what the finding below is about: the record reads, the object it should hold does not"
	| segment id position tx |
	self commitSampleGraph.
	segment := soil objectRepository segmentAt: 1.
	id := SoilObjectId segment: 1 index: segment lastObjectIndex.
	position := (segment instVarNamed: #objectFile) appendBytes: (ByteArray new: 6).
	(segment instVarNamed: #indexFile) at: id index putPosition: position.
	self assert: (segment basicAt: id index) bytes isEmpty.
	tx := soil newTransaction.
	[ self should: [ tx objectWithId: id ] raise: SoilUnreadableRecord ] ensure: [ tx abort ]
]

{ #category : #tests }
SoilTrackingVisitorTest >> testARecordWithoutAnObjectIsNamedAndTheWalkGoesOn [
	"six zero bytes read as a record of version 0 with an empty payload, and everything else
	the database level looks at passes them. A reader that touched the object failed with
	'receiver of between:and: is nil' - in 62399ede on alpha, deleting a flow did"
	| segment id position visitor tracker counter finding |
	self commitSampleGraph.
	segment := soil objectRepository segmentAt: 1.
	id := SoilObjectId segment: 1 index: segment lastObjectIndex.
	position := (segment instVarNamed: #objectFile) appendBytes: (ByteArray new: 6).
	(segment instVarNamed: #indexFile) at: id index putPosition: position.
	visitor := SoilTrackingVisitor new.
	tracker := visitor addTracker: SoilDatabaseConsistencyTracker new.
	counter := visitor addTracker: SoilTestCountingTracker new.
	visitor track: soil.
	self assert: tracker findings size equals: 1.
	finding := tracker findings first.
	self assert: finding class equals: SoilEmptyRecord.
	self assert: finding kind equals: #emptyRecord.
	self assert: finding objectId equals: id.
	self assert: finding position equals: position.
	self assert: finding version equals: 0.
	self assert: finding isRepairable.
	self assert: finding defaultRepairAction isNil.
	self assert: (finding asDictionary at: #objectId) equals: id printString.
	self
		assert: (counter clusters select: [ :each | each segment = 1 ]) asSet size
		equals: segment lastObjectIndex
]

{ #category : #tests }
SoilTrackingVisitorTest >> testARecordWithoutAnObjectReadsAsNilOnceRepaired [
	"nil is the one object Soil can write without knowing what the object was, and the
	record held nothing to give up. The object reads afterwards, and the check is clean"
	| segment id position tracker finding repair tx |
	self commitSampleGraph.
	segment := soil objectRepository segmentAt: 1.
	id := SoilObjectId segment: 1 index: segment lastObjectIndex.
	position := (segment instVarNamed: #objectFile) appendBytes: (ByteArray new: 6).
	(segment instVarNamed: #indexFile) at: id index putPosition: position.
	tracker := SoilDatabaseConsistencyTracker new.
	SoilTrackingVisitor new
		addTracker: tracker;
		track: soil.
	finding := tracker findings detect: [ :each | each class = SoilEmptyRecord ].
	self assert: finding repairActions size equals: 1.
	repair := (SoilRepairVisitor on: soil)
		repair: { SoilRepairAction fromDictionary: finding repairActions first asDictionary };
		yourself.
	self assert: repair failed isEmpty.
	self deny: (segment basicAt: id index) position equals: position.
	self assert: (segment basicAt: id index) version equals: 0.
	tx := soil newTransaction.
	[ self assert: (tx objectWithId: id) isNil ] ensure: [ tx abort ].
	tracker := SoilDatabaseConsistencyTracker new.
	SoilTrackingVisitor new
		addTracker: tracker;
		track: soil.
	self assert: tracker findings isEmpty
]

{ #category : #tests }
SoilTrackingVisitorTest >> testARecordWithoutAnObjectWithGarbageIndexIdsIsNamedAndNotFollowed [
	"the head of a record written over: it reads with an empty payload and with the ids
	of indexes that are bytes of another record - a pound sign padded with blanks and an
	empty id. Following them ended the check of 689b5eaa after seconds with
	SoilIndexNotFound. The record is named as the empty one it is, and what its head
	says is left alone: no finding about the indexes it seems to name"
	| segment id position visitor tracker counter finding |
	self commitSampleGraph.
	segment := soil objectRepository segmentAt: 1.
	id := SoilObjectId segment: 1 index: segment lastObjectIndex.
	"version 2, no previous version, no descriptions, no references, two index ids -
	eight bytes, 163 and seven blanks, and none - and an empty payload"
	position := (segment instVarNamed: #objectFile) 
		appendBytes: #[ 2 0 0 0 2 8 163 32 32 32 32 32 32 32 0 0 ].
	(segment instVarNamed: #indexFile) at: id index putPosition: position.
	visitor := SoilTrackingVisitor new.
	tracker := visitor addTracker: SoilDatabaseConsistencyTracker new.
	counter := visitor addTracker: SoilTestCountingTracker new.
	visitor track: soil.
	self assert: tracker findings size equals: 1.
	finding := tracker findings first.
	self assert: finding class equals: SoilEmptyRecord.
	self assert: finding objectId equals: id.
	self assert: finding version equals: 2.
	self
		assert: (counter clusters select: [ :each | each segment = 1 ]) asSet size
		equals: segment lastObjectIndex
]

{ #category : #tests }
SoilTrackingVisitorTest >> testARegistryEntryThatPointsAtADescriptionAgainIsNotRemoved [
	"the repair takes a name out only while it still points where the check found it,
	and that is still nowhere"
	| brokenName realId action repair |
	self commitSampleGraph.
	brokenName := 'SoilTestNestedObject', (String new: 4).
	realId := soil behaviorRegistry nameAt: #SoilTestNestedObject ifAbsent: [ nil ].
	soil behaviorRegistry nameAt: brokenName put: realId.
	action := SoilRemoveRegistryEntry 
		key: (brokenName asIndexKeyOfSize: 64) 
		objectId: (SoilObjectId segment: 0 index: 68719476736).
	repair := (SoilRepairVisitor on: soil)
		repair: { action };
		yourself.
	self assert: repair failed size equals: 1.
	self assert: (soil behaviorRegistry nameAt: brokenName ifAbsent: [ nil ]) equals: realId
]

{ #category : #tests }
SoilTrackingVisitorTest >> testARegistryEntryThatPointsNowhereIsFoundAndRemoved [
	"65bba342 had sixteen names with four zero bytes too many, each with an id shifted
	by as many. Lookups by name were not affected, the backup was"
	| brokenName brokenId visitor tracker finding action repair tx |
	self commitSampleGraph.
	brokenName := 'SoilTestNestedObject', (String new: 4).
	brokenId := SoilObjectId segment: 0 index: 68719476736.
	soil behaviorRegistry nameAt: brokenName put: brokenId.
	visitor := SoilTrackingVisitor new.
	tracker := visitor addTracker: SoilDatabaseConsistencyTracker new.
	visitor track: soil.
	self assert: tracker findings size equals: 1.
	finding := tracker findings first.
	self assert: finding kind equals: #brokenRegistryEntry.
	self assert: finding objectId equals: brokenId.
	"the way production repairs: the action as the dictionary it was sent as"
	action := SoilRepairAction fromDictionary: finding defaultRepairAction asDictionary.
	repair := (SoilRepairVisitor on: soil)
		repair: { action };
		yourself.
	self assert: repair failed isEmpty.
	soil close; open.
	self assert: (soil behaviorRegistry nameAt: brokenName ifAbsent: [ nil ]) isNil.
	self assert: (soil behaviorRegistry nameAt: #SoilTestNestedObject ifAbsent: [ nil ]) notNil.
	visitor := SoilTrackingVisitor new.
	tracker := visitor addTracker: SoilDatabaseConsistencyTracker new.
	visitor track: soil.
	self assert: tracker findings isEmpty.
	tx := soil newTransaction.
	[ self assert: tx root nested label equals: #v2 ] ensure: [ tx abort ]
]

{ #category : #tests }
SoilTrackingVisitorTest >> testARepairActionIsMadeAgainFromItsDictionary [
	"a script and a route start from the same form: the dictionary a finding offers"
	| action again |
	action := (SoilIndexSizeDrift segment: 1 indexId: 'abc' stored: 5 counted: 2) defaultRepairAction.
	again := SoilRepairAction fromDictionary: action asDictionary.
	self assert: again class equals: SoilRecomputeIndexSize.
	self assert: again segment equals: 1.
	self assert: again indexId equals: 'abc'.
	self assert: again isDefault
]

{ #category : #tests }
SoilTrackingVisitorTest >> testARepairRecomputesADriftedIndexSize [
	| tx indexId index visitor tracker repair |
	self commitSampleGraph.
	tx := soil newTransaction.
	indexId := tx root nested reference id.
	tx abort.
	index := (soil objectRepository segmentAt: 1) indexAt: indexId.
	index headerPage size: 5.
	visitor := SoilTrackingVisitor new.
	tracker := visitor addTracker: SoilDatabaseConsistencyTracker new.
	visitor track: soil.

	repair := (SoilRepairVisitor on: soil)
		repair: (tracker findings collect: [ :each | each defaultRepairAction ]);
		yourself.
	self assert: repair repaired size equals: 1.
	self assert: repair failed isEmpty.
	soil close; open.
	tx := soil newTransaction.
	self assert: tx root nested reference size equals: 2.
	tx abort.
	visitor := SoilTrackingVisitor new.
	tracker := visitor addTracker: SoilDatabaseConsistencyTracker new.
	visitor track: soil.
	self assert: tracker findings isEmpty
]

{ #category : #tests }
SoilTrackingVisitorTest >> testARepairWaitsForACommitThatIsRunning [
	"a commit changes the pages of an index as well, so a repair of an index must not run
	at the same time"
	| index repair done |
	index := self commitIndexOfManyPages.
	{ SoilRecomputeIndexSize. SoilRebuildSkipListLinks } do: [ :actionClass |
		repair := SoilRepairVisitor on: soil.
		done := Semaphore new.
		soil critical: [
			"the higher priority lets it run until it has to wait"
			[ [ repair repair: { actionClass segment: 1 indexId: index id } ] 
				ensure: [ done signal ] ] forkAt: Processor activePriority + 1.
			self assert: repair repaired isEmpty.
			self assert: repair failed isEmpty ].
		done wait.
		self assert: repair repaired size equals: 1 ]
]

{ #category : #tests }
SoilTrackingVisitorTest >> testAReportIsPlainValues [
	"what the metabase stores or sends: a dictionary of numbers, strings and symbols"
	| report dictionary |
	report := SoilConsistencyReport 
		databaseVersion: 7 
		findings: { SoilIndexSizeDrift segment: 1 indexId: 'abc' stored: 5 counted: 2 }.
	dictionary := report asDictionary.
	self assert: (dictionary at: #databaseVersion) equals: 7.
	self assert: ((dictionary at: #findings) first at: #kind) equals: #indexSizeDrift.
	self assert: ((dictionary at: #findings) first at: #stored) equals: 5.
	self assert: ((dictionary at: #findings) first at: #counted) equals: 2.
	self assert: ((dictionary at: #findings) first at: #indexId) equals: 'abc'.
	self assert: (((dictionary at: #findings) first at: #repairActions) first at: #action) equals: #recomputeIndexSize.
	self assert: (((dictionary at: #findings) first at: #repairActions) first at: #default)
]

{ #category : #tests }
SoilTrackingVisitorTest >> testATrackerIsToldTheIndexAValueCameFrom [
	| visitor counting tx dictId |
	self commitSampleGraph.
	tx := soil newTransaction.
	dictId := tx root nested reference id.
	tx abort.
	visitor := SoilTrackingVisitor new.
	counting := visitor addTracker: SoilTestCountingTracker new.
	visitor track: soil.
	self assert: (counting valuesOfIndex: dictId) size equals: 2
]

{ #category : #tests }
SoilTrackingVisitorTest >> testAVersionChainThatReturnsToAPositionIsNamedAndEnds [
	| record tracker |
	self commitSampleGraph.
	record := self recordWithTwoVersions copy.
	record previousVersionPosition: record position.
	tracker := SoilDatabaseConsistencyTracker new.
	tracker trackCluster: record in: (SoilTrackingVisitor new soil: soil; yourself).
	self assert: tracker findings size equals: 1.
	self assert: tracker findings first class equals: SoilBrokenVersionChain
]

{ #category : #tests }
SoilTrackingVisitorTest >> testAVersionThatDoesNotComeBeforeTheNextIsNamed [
	| current older tracker |
	self commitSampleGraph.
	current := self recordWithTwoVersions.
	older := (soil objectRepository segmentAt: 1) headAtPosition: current previousVersionPosition.
	older objectId: current objectId.
	"the older record made to point to the newer one"
	older previousVersionPosition: current position.
	tracker := SoilDatabaseConsistencyTracker new.
	tracker trackCluster: older in: (SoilTrackingVisitor new soil: soil; yourself).
	self assert: tracker findings size equals: 1.
	self assert: (tracker findings first reason includesSubstring: 'does not come before')
]

{ #category : #tests }
SoilTrackingVisitorTest >> testAnIndexSizeThatSettlesOnTheSecondReadIsNotNamed [
	"a commit between reading the header and counting shows a difference that is gone
	the next moment"
	| tracker |
	tracker := SoilTestSettlingSizeTracker new
		reads: { 5 -> 2. 2 -> 2 };
		yourself.
	tracker checkSizeOf: nil segment: nil.
	self assert: tracker findings isEmpty
]

{ #category : #tests }
SoilTrackingVisitorTest >> testAnIndexSizeThatStaysOffIsNamedWithTheSecondRead [
	| tracker segment |
	self commitSampleGraph.
	segment := soil objectRepository segmentAt: 1.
	tracker := SoilTestSettlingSizeTracker new
		reads: { 6 -> 2. 5 -> 2 };
		yourself.
	tracker checkSizeOf: (SoilSkipList new id: 'abc'; yourself) segment: segment.
	self assert: tracker findings size equals: 1.
	self assert: tracker findings first stored equals: 5.
	self assert: tracker findings first counted equals: 2
]

{ #category : #tests }
SoilTrackingVisitorTest >> testAnIndexThatWasOpenBeforeTheWalkStaysOpen [
	| visitor manager tx dictId index |
	self commitSampleGraph.
	tx := soil newTransaction.
	dictId := tx root nested reference id.
	tx abort.
	index := (soil objectRepository segmentAt: 1) indexAt: dictId.
	manager := (soil objectRepository segmentAt: 1) indexManager.
	visitor := SoilTrackingVisitor new.
	visitor addTracker: SoilDatabaseConsistencyTracker new.
	visitor track: soil.
	self assert: (manager indexes at: dictId ifAbsent: [ nil ]) identicalTo: index
]

{ #category : #tests }
SoilTrackingVisitorTest >> testAnIndexTheWalkOpenedIsLetGoOf [
	"62398e23 has 3319 indexes and the scheduler may hold 1024 files open; the check
	ended on the next index it opened"
	| counting visitor manager |
	self commitSampleGraph.
	soil close.
	soil := (Soil new path: 'soil-tracking-tests') open; yourself.
	manager := (soil objectRepository segmentAt: 1) indexManager.
	self assert: manager indexes isEmpty.
	visitor := SoilTrackingVisitor new.
	counting := visitor addTracker: SoilTestCountingTracker new.
	visitor addTracker: SoilDatabaseConsistencyTracker new.
	visitor track: soil.
	self deny: counting indexes isEmpty.
	self assert: manager indexes isEmpty
]

{ #category : #tests }
SoilTrackingVisitorTest >> testAnIndexWhoseSizeHasDriftedIsNamed [
	"named with what a repair needs to find it again: the segment and the index id"
	| tx indexId index visitor tracker finding |
	self commitSampleGraph.
	tx := soil newTransaction.
	indexId := tx root nested reference id.
	tx abort.
	"the index as the segment holds it; a transaction works on a copy-on-write layer
	over it"
	index := (soil objectRepository segmentAt: 1) indexAt: indexId.
	index headerPage size: 5.
	visitor := SoilTrackingVisitor new.
	tracker := visitor addTracker: SoilDatabaseConsistencyTracker new.
	visitor track: soil.
	self assert: tracker findings size equals: 1.
	finding := tracker findings first.
	self assert: finding class equals: SoilIndexSizeDrift.
	self assert: finding segment equals: 1.
	self assert: finding indexId equals: indexId.
	self assert: finding stored equals: 5.
	self assert: finding counted equals: 2.
	self assert: finding isRepairable.
	self assert: index headerPage size equals: 5
]

{ #category : #tests }
SoilTrackingVisitorTest >> testAnIndexWithAnOutdatedHeaderIsNamedAndTheWalkGoesOn [
	"a header page as it was written before 2024-07-29: version 1, and neither the unique
	keys flag nor the size. Read in the format of today the level comes out as 0, and
	following the pages fails. 65bba342 had 43 of these and 36 of version 2, none of them
	reachable"
	| tx indexId path bytes old tracker |
	self commitSampleGraph.
	tx := soil newTransaction.
	indexId := tx root nested reference id.
	tx abort.
	path := ((soil objectRepository segmentAt: 1) indexAt: indexId) path.
	soil close.
	bytes := path binaryReadStreamDo: [ :stream | stream upToEnd ].
	"the index has two values and is one page, the header page, which is not padded to
	its full size. Behind byte 24 the header of today has the unique keys flag and the
	size, seven bytes version 1 did not have"
	self assert: bytes size < 4096.
	old := (bytes first: 24), (bytes allButFirst: 31).
	old at: 2 put: 1.
	path ensureDelete.
	path binaryWriteStreamDo: [ :stream | stream nextPutAll: old ].
	soil open.
	tracker := SoilDatabaseConsistencyTracker new.
	SoilTrackingVisitor new
		addTracker: tracker;
		track: soil.
	self assert: tracker findings size equals: 1.
	self assert: tracker findings first class equals: SoilOutdatedIndexHeader.
	self assert: tracker findings first indexId equals: indexId.
	self assert: tracker findings first version equals: 1.
	self assert: tracker findings first repairActions isEmpty
]

{ #category : #tests }
SoilTrackingVisitorTest >> testAnObjectIdBeyondItsSegmentIsCollected [
	"the old visitor ended the whole check on the first such id; a tracker collects it"
	| visitor tracker beyond |
	self commitSampleGraph.
	visitor := SoilTrackingVisitor new soil: soil; yourself.
	tracker := SoilDatabaseConsistencyTracker new.
	beyond := SoilObjectId segment: 1 index: (soil objectRepository segmentAt: 1) lastObjectIndex + 1.
	tracker trackObjectId: beyond in: visitor.
	tracker trackObjectId: (SoilObjectId segment: 2 index: 1) in: visitor.
	tracker trackObjectId: SoilObjectId root in: visitor.
	self assert: tracker findings size equals: 2.
	self assert: (tracker findings collect: [ :each | each kind ]) asSet equals: #(objectIdOutsideSegment) asSet.
	self assert: tracker findings first objectId equals: beyond
]

{ #category : #tests }
SoilTrackingVisitorTest >> testAnObjectIdBeyondItsSegmentIsRepairedByRaisingTheIndex [
	"ids that point beyond what the segment handed out would be handed out again, to new
	objects. Raising the index to the highest of them stops that; the actions of the
	single ids come in any order"
	| visitor tracker last repair tx new |
	self commitSampleGraph.
	last := (soil objectRepository segmentAt: 1) lastObjectIndex.
	visitor := SoilTrackingVisitor new soil: soil; yourself.
	tracker := SoilDatabaseConsistencyTracker new.
	#(3 1 2) do: [ :each | 
		tracker trackObjectId: (SoilObjectId segment: 1 index: last + each) in: visitor ].
	self assert: tracker findings size equals: 3.
	self assert: (tracker findings allSatisfy: [ :each | each isRepairable ]).
	self assert: (tracker findings noneSatisfy: [ :each | each defaultRepairAction notNil ]).
	repair := (SoilRepairVisitor on: soil)
		repair: (tracker findings collect: [ :each | each repairActions first ]);
		yourself.
	self assert: repair failed isEmpty.
	self assert: repair repaired size equals: 3.
	self assert: (soil objectRepository segmentAt: 1) lastObjectIndex equals: last + 3.
	soil close; open.
	self assert: (soil objectRepository segmentAt: 1) lastObjectIndex equals: last + 3.
	"the next object is stored after them"
	tx := soil newTransaction.
	new := SoilTestNestedObject new label: #three; yourself.
	tx root nested reference at: 3 put: new.
	tx commit.
	tx := soil newTransaction.
	self assert: (tx objectIdOf: (tx root nested reference at: 3)) index equals: last + 4.
	tx abort
]

{ #category : #tests }
SoilTrackingVisitorTest >> testAnUnexpectedErrorBecomesAFinding [
	| tracker |
	tracker := SoilDatabaseConsistencyTracker new.
	tracker check: #something using: [ Error signal: 'nobody expected this' ].
	self assert: tracker findings size equals: 1.
	self assert: tracker findings first kind equals: #unexpected.
	self assert: (tracker findings first description includesSubstring: 'nobody expected this')
]

{ #category : #tests }
SoilTrackingVisitorTest >> testAnUnknownRepairActionIsRefused [
	self
		should: [ SoilRepairAction fromDictionary: { #action -> #formatTheDisk } asDictionary ]
		raise: SoilUnknownRepairAction.
	self
		should: [ SoilRepairAction fromDictionary: Dictionary new ]
		raise: SoilUnknownRepairAction
]

{ #category : #tests }
SoilTrackingVisitorTest >> testBrokenLinksAreMadeAgainFromTheFirstLevel [
	| index second higher tracker repair |
	index := self commitIndexOfManyPages.
	second := index store pageAt: (index headerPage rightAt: 1).
	second leftAt: 1 put: 99.
	higher := (2 to: index headerPage level) 
		detect: [ :each | (index headerPage rightAt: each) > 0 ] 
		ifNone: [ nil ].
	higher ifNotNil: [ (index store pageAt: (index headerPage rightAt: higher)) leftAt: higher put: 99 ].
	index headerPage leftAt: 1 put: 98.
	tracker := SoilDatabaseConsistencyTracker new.
	SoilTrackingVisitor new
		addTracker: tracker;
		track: soil.
	self assert: tracker findings isNotEmpty.
	self assert: (tracker findings allSatisfy: [ :each | each class = SoilBrokenPageLink and: [ each rightChainIntact ] ]).
	self assert: (tracker findings allSatisfy: [ :each | each repairActions size = 1 ]).
	self assert: tracker findings first isRepairable.
	self deny: tracker findings first defaultRepairAction notNil.
	repair := (SoilRepairVisitor on: soil)
		repair: (tracker findings collect: [ :each | SoilRepairAction fromDictionary: each repairActions first asDictionary ]);
		yourself.
	self assert: repair failed isEmpty.
	tracker := SoilDatabaseConsistencyTracker new.
	SoilTrackingVisitor new
		addTracker: tracker;
		track: soil.
	self assert: tracker findings isEmpty.
	self assert: index newIterator sizeViaIteration equals: 600
]

{ #category : #tests }
SoilTrackingVisitorTest >> testEveryTrackerSeesEveryClusterOnce [
	| visitor first second tx expected |
	self commitSampleGraph.
	tx := soil newTransaction.
	expected := ((tx findRecords: [ :each | true ]) collect: [ :each | each objectId ]) asSet.
	tx abort.
	visitor := SoilTrackingVisitor new.
	first := visitor addTracker: SoilTestCountingTracker new.
	second := visitor addTracker: SoilTestCountingTracker new.
	visitor track: soil.
	{ first. second } do: [ :each |
		self assert: each clusters size equals: expected size.
		self assert: each clusters asSet equals: expected.
		self deny: each indexes isEmpty ]
]

{ #category : #tests }
SoilTrackingVisitorTest >> testOnlyTheDatabaseLevelRunsWithoutATransaction [
	| visitor tracker |
	self commitSampleGraph.
	soil notificationHandler: SoilMetrics new.
	visitor := SoilTrackingVisitor new.
	tracker := visitor addTracker: SoilDatabaseConsistencyTracker new.
	visitor track: soil.
	self assert: visitor transaction isNil.
	self assert: soil notificationHandler transactionsCreated equals: 0.
	self assert: tracker findings isEmpty
]

{ #category : #tests }
SoilTrackingVisitorTest >> testRaisingTheSegmentIndexIsMadeAgainFromItsDictionary [
	| action again |
	action := (SoilObjectIdOutsideSegment objectId: (SoilObjectId segment: 1 index: 20) beyond: 10) repairActions first.
	again := SoilRepairAction fromDictionary: action asDictionary.
	self assert: again class equals: SoilRaiseSegmentIndex.
	self assert: again segment equals: 1.
	self assert: again index equals: 20.
	self deny: again isDefault
]

{ #category : #tests }
SoilTrackingVisitorTest >> testRaisingTheSegmentIndexStaysBeyondTheHighestRecord [
	"a record beyond the id the finding names: raised to that id alone, the next object
	would be stored on top of the record"
	| segment last visitor tracker repair |
	self commitSampleGraph.
	segment := soil objectRepository segmentAt: 1.
	last := segment lastObjectIndex.
	self assert: segment highestUsedObjectIndex equals: last.
	(segment instVarNamed: #indexFile) at: last + 6 putPosition: 1.
	self assert: segment highestUsedObjectIndex equals: last + 6.
	visitor := SoilTrackingVisitor new soil: soil; yourself.
	tracker := SoilDatabaseConsistencyTracker new.
	tracker trackObjectId: (SoilObjectId segment: 1 index: last + 2) in: visitor.
	repair := (SoilRepairVisitor on: soil)
		repair: (tracker findings collect: [ :each | each repairActions first ]);
		yourself.
	self assert: repair failed isEmpty.
	self assert: segment lastObjectIndex equals: last + 6
]

{ #category : #tests }
SoilTrackingVisitorTest >> testRebuildingTheLinksDoesNotChangeThePagesInUse [
	"the pages with the wrong links are replaced. The ones that were handed out before
	stay as they were, and the values are the same as before"
	| index second pages bytes before values repair tracker |
	index := self commitIndexOfManyPages.
	"an id in memory, its bytes when read from the file"
	values := index newIterator values asArray collect: [ :each | each asByteArray ].
	second := index store pageAt: (index headerPage rightAt: 1).
	second leftAt: 1 put: 99.
	index headerPage leftAt: 1 put: 1.
	"writing resets the write flag of a page, so a copy is written"
	bytes := [ :page | ByteArray streamContents: [ :stream | page copy writeOn: stream ] ].
	pages := index pages values.
	before := pages collect: [ :page | bytes value: page ].
	repair := (SoilRepairVisitor on: soil)
		repair: { SoilRebuildSkipListLinks segment: 1 indexId: index id };
		yourself.
	self assert: repair failed isEmpty.
	self assert: (pages collect: [ :page | bytes value: page ]) equals: before.
	self assert: ((index store pageAt: second offset) leftAt: 1) equals: index headerPage offset.
	soil close; open.
	tracker := SoilDatabaseConsistencyTracker new.
	SoilTrackingVisitor new
		addTracker: tracker;
		track: soil.
	self assert: tracker findings isEmpty.
	index := (soil objectRepository segmentAt: 1) indexAt: index id.
	self 
		assert: (index newIterator values asArray collect: [ :each | each asByteArray ]) 
		equals: values
]

{ #category : #tests }
SoilTrackingVisitorTest >> testTheApplicationLevelGetsOneTransactionForAllTrackers [
	| visitor |
	self commitSampleGraph.
	soil notificationHandler: SoilMetrics new.
	visitor := SoilTrackingVisitor new.
	visitor addTracker: SoilDatabaseConsistencyTracker new.
	visitor addTracker: SoilApplicationConsistencyTracker new.
	visitor addTracker: SoilApplicationConsistencyTracker new.
	visitor track: soil.
	self assert: soil notificationHandler transactionsCreated equals: 1.
	self assert: soil transactionManager smallestReadVersion isNil
]

{ #category : #tests }
SoilTrackingVisitorTest >> testTheChainIsHandedOnOneVersionAtATime [
	"an object that is written at every commit has a chain of a million records, and
	held as a collection they were more than the two gigabytes a scheduler runs in. The
	same versions, newest first, without being kept"
	| record tracker visitor handed |
	self commitSampleGraph.
	record := self recordWithTwoVersions.
	tracker := SoilDatabaseConsistencyTracker new.
	visitor := SoilTrackingVisitor new soil: soil; yourself.
	handed := OrderedCollection new.
	tracker 
		versionsOf: record 
		in: visitor 
		onFault: [ :position :reason | self fail: reason ]
		do: [ :each | handed add: each version ].
	self assert: handed size equals: 2.
	self assert: handed asArray equals: ((tracker 
		chainOf: record 
		in: visitor 
		onFault: [ :position :reason | self fail: reason ]) collect: #version) asArray
]

{ #category : #tests }
SoilTrackingVisitorTest >> testTheConsistencyTrackersFindNothingOnAHealthyDatabase [
	| visitor database application |
	self commitSampleGraph.
	visitor := SoilTrackingVisitor new.
	database := visitor addTracker: SoilDatabaseConsistencyTracker new.
	application := visitor addTracker: SoilApplicationConsistencyTracker new.
	application materializeObjects.
	visitor track: soil.
	self assert: database findings isEmpty.
	self assert: application findings isEmpty.
	self assert: (SoilConsistencyReport of: { database. application } readAt: visitor databaseVersion) isEmpty
]

{ #category : #tests }
SoilTrackingVisitorTest >> testWritingNilIsNeverOfferedNorDoneInTheMetaSegment [
	"a behavior description that is nil is no description, and every object of its class
	depends on it"
	| finding repair |
	finding := SoilEmptyRecord new
		objectId: (SoilObjectId segment: 0 index: 2) version: 0 position: 100;
		yourself.
	self deny: finding isRepairable.
	self commitSampleGraph.
	repair := (SoilRepairVisitor on: soil)
		repair: { SoilWriteNil segment: 0 index: 2 position: 100 };
		yourself.
	self assert: repair failed size equals: 1.
	self assert: (repair failed first value includesSubstring: 'behavior description')
]

{ #category : #tests }
SoilTrackingVisitorTest >> testWritingNilLeavesARecordAloneThatHoldsAnObject [
	"the action names the empty record the check found; a record written since holds an
	object of its own and is not overwritten"
	| segment index current repair |
	self commitSampleGraph.
	segment := soil objectRepository segmentAt: 1.
	index := segment lastObjectIndex.
	current := segment basicAt: index.
	repair := (SoilRepairVisitor on: soil)
		repair: { SoilWriteNil segment: 1 index: index position: current position };
		yourself.
	self assert: repair failed size equals: 1.
	self assert: (segment basicAt: index) position equals: current position.
	self deny: (segment basicAt: index) bytes isEmpty
]
