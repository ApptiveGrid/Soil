"
Does the file hold what its format promises: object ids within their segment, records that hold an object, index pages that validate, an index size that matches what the index holds. Needs no classes of the application, no materializing and no transaction - it is the check to run on a copy or on a database one does not want to open for work.
"
Class {
	#name : #SoilDatabaseConsistencyTracker,
	#superclass : #SoilConsistencyTracker,
	#instVars : [
		'absentDescriptions',
		'lastIndexes',
		'missingDescriptions',
		'missingIndexes',
		'presentDescriptions'
	],
	#category : #'Soil-Core-Visitor'
}

{ #category : #checking }
SoilDatabaseConsistencyTracker >> absentDescriptionsOf: aVersion in: aVisitor [
	"the behavior descriptions aVersion refers to that are not an object in the meta segment"
	^ aVersion behaviorDescriptions reject: [ :versioned | 
		self hasDescription: versioned in: aVisitor ]
]

{ #category : #checking }
SoilDatabaseConsistencyTracker >> checkDescriptionsOf: someVersions referencedBy: aSoilObjectId in: aVisitor [
	"every behavior description a version refers to is an object in the meta segment"
	someVersions do: [ :version |
		self 
			checkDescriptionsOfVersion: version 
			referencedBy: aSoilObjectId 
			in: aVisitor ]
]

{ #category : #checking }
SoilDatabaseConsistencyTracker >> checkDescriptionsOfVersion: aVersion referencedBy: aSoilObjectId in: aVisitor [
	"every behavior description the version refers to is an object in the meta segment.
	Whether it has the version asked for takes the classes to read, and is the application
	tracker's. Named once for each description: a missing one is referred to by every
	object of its class.

	Looked up once for each description, found or not. A chain of a million versions
	refers to a handful of descriptions a million times, and every look-up is a read in the
	index file of the meta segment: that was the better part of an hour for one object"
	(self absentDescriptionsOf: aVersion in: aVisitor) do: [ :versioned |
		(missingDescriptions includes: versioned index) ifFalse: [ 
			missingDescriptions add: versioned index.
			self report: (SoilMissingBehaviorDescription 
				objectId: aSoilObjectId 
				descriptionId: versioned asSoilObjectId
				version: versioned version 
				reason: 'there is no such object in the meta segment') ] ]
]

{ #category : #checking }
SoilDatabaseConsistencyTracker >> checkHeaderOf: anIndex segment: aSoilObjectSegment [
	"the version of the header page is read before anything else in it, so it is right
	where the rest is not"
	| header |
	header := anIndex headerPage.
	header version < header latestVersion ifTrue: [ 
		self report: (SoilOutdatedIndexHeader 
			segment: aSoilObjectSegment id 
			indexId: anIndex id 
			version: header version) ]
]

{ #category : #checking }
SoilDatabaseConsistencyTracker >> checkLinksOf: anIndex segment: aSoilObjectSegment [
	"The data pages of a skip list are chained on every level: the right pointer of a
	page leads to a page whose left pointer leads back, and the left pointer of the
	header page holds the last page of the level, as the tail sentinel. Every level is
	walked from the header page to the right, so a pointer that is off, a loop or a
	page too low for its level is named at the page where it shows.

	The first level is walked first: the order of all pages is that of its right pointers,
	and whether it can be walked to its end says whether every other link can be made
	again from it - which each finding tells, so that it is offered a repair only then"
	| first |
	(anIndex isKindOf: SoilBasicSkipList) ifFalse: [ ^ self ].
	first := self faultsOfLinksOf: anIndex level: 1.
	self 
		reportFaults: first value 
		of: anIndex 
		segment: aSoilObjectSegment 
		level: 1 
		rightChainIntact: first key.
	2 to: anIndex headerPage level do: [ :level | 
		self 
			reportFaults: (self faultsOfLinksOf: anIndex level: level) value 
			of: anIndex 
			segment: aSoilObjectSegment 
			level: level 
			rightChainIntact: first key ]
]

{ #category : #checking }
SoilDatabaseConsistencyTracker >> checkLinksOf: anIndex segment: aSoilObjectSegment level: anInteger [
	| faults |
	faults := self faultsOfLinksOf: anIndex level: anInteger.
	self 
		reportFaults: faults value 
		of: anIndex 
		segment: aSoilObjectSegment 
		level: anInteger 
		rightChainIntact: faults key
]

{ #category : #checking }
SoilDatabaseConsistencyTracker >> checkSizeOf: anIndex segment: aSoilObjectSegment [
	"The size in the header page is kept counting up and down and can drift from the
	entries that are really there - which hid entries from a list that took its limit
	from it. This names the drift; its repair action recomputes it.

	Header and count are two reads. A commit landing between them on a database in use
	can show a difference that is gone the next moment, so a difference is read a
	second time and named only if it is still there. On a copy, or a database nobody
	writes to, the second read finds the same"
	| sizes |
	sizes := self sizesOf: anIndex.
	sizes key = sizes value ifTrue: [ ^ self ].
	sizes := self sizesOf: anIndex.
	sizes key = sizes value ifTrue: [ ^ self ].
	self report: (SoilIndexSizeDrift
		segment: aSoilObjectSegment id
		indexId: anIndex id
		stored: sizes key
		counted: sizes value)
]

{ #category : #checking }
SoilDatabaseConsistencyTracker >> faultsOfLinksOf: anIndex level: anInteger [
	"whether the right pointers of the level can be walked from the header page to their
	end, -> the faults found on the way, each the offset of the page it shows at -> what is
	wrong. A left pointer that does not lead back is named at the first page where it does
	not, and the walk goes on; a loop, a page that cannot be read and a page too low for the
	level end it"
	| current visited faults tail |
	faults := OrderedCollection new.
	current := anIndex headerPage.
	visited := Set with: current offset.
	[ (current rightAt: anInteger) = 0 ] whileFalse: [ | nextOffset next |
		nextOffset := current rightAt: anInteger.
		(visited includes: nextOffset) ifTrue: [ 
			faults add: current offset -> ('right pointer leads to page ', nextOffset printString, ' again, the chain is a loop').
			^ false -> faults ].
		visited add: nextOffset.
		next := [ anIndex store pageAt: nextOffset ] 
			on: Error 
			do: [ :error | 
				faults add: current offset -> ('right pointer leads to page ', nextOffset printString, ' which cannot be read: ', error messageText asString).
				^ false -> faults ].
		next level < anInteger ifTrue: [ 
			faults add: current offset -> ('right pointer leads to page ', nextOffset printString, ' which has only ', next level printString, ' levels').
			^ false -> faults ].
		((next leftAt: anInteger) = current offset or: [ faults isNotEmpty ]) ifFalse: [ 
			faults add: nextOffset -> ('left pointer is ', (next leftAt: anInteger) printString, ' but the page to its left is ', current offset printString) ].
		current := next ].
	"the tail sentinel: the header page holds the last page of the level. Where the level has
	no page but the header, it holds 0 if the level was never used, and the header page
	itself if it was and the last page of it has been removed (SoilBasicSkipList>>removePage:
	hands the left pointer of the removed page, which is the header, on to the tail). Both
	are right"
	tail := anIndex headerPage leftAt: anInteger.
	(current offset = anIndex headerPage offset
		ifTrue: [ tail = 0 or: [ tail = anIndex headerPage offset ] ]
		ifFalse: [ tail = current offset ]) ifFalse: [ 
		faults add: anIndex headerPage offset -> ('tail is ', tail printString, ' but the last page of the level is ', current offset printString) ].
	^ true -> faults
]

{ #category : #testing }
SoilDatabaseConsistencyTracker >> hasBrokenChainIn: anIndex segment: aSoilObjectSegment [
	"a header in a format that is no longer read leaves the pages as unreadable as a broken
	chain: its level is read from the wrong bytes"
	^ findings anySatisfy: [ :each | 
		(each class = SoilBrokenPageLink or: [ each class = SoilOutdatedIndexHeader ]) and: [ 
			each segment = aSoilObjectSegment id and: [ each indexId = anIndex id ] ] ]
]

{ #category : #testing }
SoilDatabaseConsistencyTracker >> hasDescription: aVersionedId in: aVisitor [
	"whether the meta segment has the object, looked up once for each description whether
	it is there or not"
	aVersionedId index = 2 ifTrue: [ ^ true ].
	(presentDescriptions includes: aVersionedId index) ifTrue: [ ^ true ].
	(absentDescriptions includes: aVersionedId index) ifTrue: [ ^ false ].
	([ (aVisitor soil objectRepository segmentAt: 0) 
		basicAt: aVersionedId index 
		ifAbsent: [ nil ] ] on: Error do: [ nil ])
			ifNil: [ 
				absentDescriptions add: aVersionedId index.
				^ false ]
			ifNotNil: [ 
				presentDescriptions add: aVersionedId index.
				^ true ]
]

{ #category : #testing }
SoilDatabaseConsistencyTracker >> hasUnreliableHeadOf: aSoilPersistentClusterVersion in: aVisitor [
	"a record that holds no object is named as it is (SoilEmptyRecord), and what its head
	says is not believed: the head of a record written over reads with an empty payload
	and the ids of indexes that are bytes of another record - an empty id and a pound
	sign padded with blanks were two of them in 689b5eaa, and opening them ended the
	check"
	^ self holdsNoObject: aSoilPersistentClusterVersion
]

{ #category : #testing }
SoilDatabaseConsistencyTracker >> holdsNoObject: aSoilPersistentClusterVersion [
	"the payload is read with the head; none that is there is SoilEmptyRecord"
	^ aSoilPersistentClusterVersion bytes 
		ifNil: [ false ] 
		ifNotNil: [ :bytes | bytes isEmpty ]
]

{ #category : #initialization }
SoilDatabaseConsistencyTracker >> initialize [ 
	super initialize.
	lastIndexes := Dictionary new.
	absentDescriptions := Set new.
	missingDescriptions := Set new.
	missingIndexes := Set new.
	presentDescriptions := Set new
]

{ #category : #accessing }
SoilDatabaseConsistencyTracker >> lastIndexOfSegment: anInteger in: aVisitor [
	^ lastIndexes 
		at: anInteger 
		ifAbsentPut: [ (aVisitor soil objectRepository segmentAt: anInteger) lastObjectIndex ]
]

{ #category : #accessing }
SoilDatabaseConsistencyTracker >> presentDescriptions [
	"the indexes of the behavior descriptions that were looked up and are there"
	^ presentDescriptions
]

{ #category : #reporting }
SoilDatabaseConsistencyTracker >> reportFaults: someFaults of: anIndex segment: aSoilObjectSegment level: anInteger rightChainIntact: aBoolean [
	someFaults do: [ :each |
		self report: ((SoilBrokenPageLink 
			segment: aSoilObjectSegment id 
			indexId: anIndex id 
			pageOffset: each key 
			level: anInteger 
			reason: each value)
				rightChainIntact: aBoolean;
				yourself) ]
]

{ #category : #checking }
SoilDatabaseConsistencyTracker >> sizesOf: anIndex [
	"the size the header page stores -> the entries the index holds"
	^ anIndex headerPage size -> anIndex newIterator sizeViaIteration
]

{ #category : #tracking }
SoilDatabaseConsistencyTracker >> trackBehaviorRegistry: aSoilBehaviorRegistry in: aVisitor [
	"every name has to point at a description in the meta segment. Read as the registry
	is now, like every reader of it does"
	self check: aSoilBehaviorRegistry using: [
		aSoilBehaviorRegistry newIterator associationsDo: [ :each |
			(SoilBrokenRegistryEntry isBroken: each value in: aVisitor soil) ifTrue: [
				self report: (SoilBrokenRegistryEntry key: each key objectId: each value) ] ] ]
]

{ #category : #tracking }
SoilDatabaseConsistencyTracker >> trackCluster: aSoilPersistentClusterVersion in: aVisitor [
	"the chain of versions of the object, and the behavior descriptions of every version
	in it - the current one is not the only one a reader can meet. One version at a time:
	an object written at every commit has a chain of a million records, which as a
	collection took more than the two gigabytes the scheduler runs in.

	A record is written after the descriptions it refers to. A previous version that refers
	to one that is not there is what is left of a record another one was written over: in
	65bba342 a record of 1:78052 lay over the first versions of 1:78057 and 1:78059, and
	their chains led into it, to heads with small versions that passed the order check. Taken
	as versions, their descriptions were named as missing and the chain was cut behind them,
	so that they stayed. They end the chain instead, and the cut is at the last record that
	is one. The current version has nothing after it to be cut at, and what it refers to is
	named as it is.

	The current version is the one read with its payload, and an empty payload is no object
	(SoilEmptyRecord). It passes everything else here: six zero bytes read as a record of
	version 0 with nothing in it"
	self check: aSoilPersistentClusterVersion objectId using: [ | later |
		(self holdsNoObject: aSoilPersistentClusterVersion) ifTrue: [ 
			self report: (SoilEmptyRecord of: aSoilPersistentClusterVersion) ].
		self
			versionsOf: aSoilPersistentClusterVersion
			in: aVisitor 
			onFault: [ :position :reason |
				self report: (SoilBrokenVersionChain 
					objectId: aSoilPersistentClusterVersion objectId 
					position: position 
					reason: reason) ]
			do: [ :version |
				later ifNotNil: [ 
					(self absentDescriptionsOf: version in: aVisitor) ifNotEmpty: [ :absent |
						^ self report: (SoilBrokenVersionChain 
							objectId: aSoilPersistentClusterVersion objectId 
							position: later position 
							reason: 'previous version ', version version printString, ' at position ', version position printString, ' refers to behavior descriptions that are not there: ', (absent collect: [ :each | each index printString ]) asArray printString) ] ].
				self 
					checkDescriptionsOfVersion: version 
					referencedBy: aSoilPersistentClusterVersion objectId 
					in: aVisitor.
				later := version ] ]
]

{ #category : #tracking }
SoilDatabaseConsistencyTracker >> trackIndex: anIndex segment: aSoilObjectSegment in: aVisitor [
	"a header that is no longer read says nothing about the links, the pages or the size
	that could be believed, so it is the one finding about the index"
	| before |
	before := findings size.
	self 
		check: anIndex 
		using: [ self checkHeaderOf: anIndex segment: aSoilObjectSegment ].
	findings size > before ifTrue: [ ^ self ].
	self 
		check: anIndex 
		using: [ self checkLinksOf: anIndex segment: aSoilObjectSegment ].
	"the iterator follows the next pointers, so on a chain that is broken it can skip pages
	or never end; the links are named and the pages are left alone"
	findings size > before ifTrue: [ ^ self ].
	anIndex newIterator pagesDo: [ :page | 
		[ page validate ] 
			on: Error 
			do: [ :error | 
				self report: (SoilInvalidIndexPage 
					segment: aSoilObjectSegment id 
					indexId: anIndex id 
					pageOffset: page offset 
					reason: error messageText asString) ] ].
	self 
		check: anIndex 
		using: [ self checkSizeOf: anIndex segment: aSoilObjectSegment ]
]

{ #category : #tracking }
SoilDatabaseConsistencyTracker >> trackMissingIndex: anIndexId segment: aSoilObjectSegment error: anError in: aVisitor [
	"named once for each index: a record written over names ids of no index at all, and
	the same garbage can be named by many"
	(missingIndexes includes: aSoilObjectSegment id -> anIndexId) ifTrue: [ ^ self ].
	missingIndexes add: aSoilObjectSegment id -> anIndexId.
	self report: (SoilMissingIndex 
		segment: aSoilObjectSegment id 
		indexId: anIndexId 
		reason: anError messageText asString)
]

{ #category : #tracking }
SoilDatabaseConsistencyTracker >> trackObjectId: aSoilObjectId in: aVisitor [
	self check: aSoilObjectId using: [ | lastIndex |
		(aSoilObjectId segment > 1) ifTrue: [ 
			^ self report: (SoilObjectIdOutsideSegment 
				objectId: aSoilObjectId 
				reason: 'segment cannot be greater than 1') ].
		lastIndex := self lastIndexOfSegment: aSoilObjectId segment in: aVisitor.
		(aSoilObjectId index > lastIndex) ifTrue: [ 
			self report: (SoilObjectIdOutsideSegment objectId: aSoilObjectId beyond: lastIndex) ] ]
]

{ #category : #tracking }
SoilDatabaseConsistencyTracker >> trackUnreadableRecord: aSoilUnreadableRecord in: aVisitor [
	self report: (SoilUnreadableRecordFinding of: aSoilUnreadableRecord)
]
