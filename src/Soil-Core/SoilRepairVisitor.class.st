"
Carries out the repair actions a person chose (SoilRepairAction), at the places they name and nowhere else - no walk over the database, what a finding names is already where to go. It writes, so it only runs where writing is allowed, and it is started by a person.

An action that fails is kept with its error and the others go on; the checkpoint at the end writes what was repaired. Whether a finding is gone is for the next check to say, not for this visitor.
"
Class {
	#name : #SoilRepairVisitor,
	#superclass : #SoilBasicVisitor,
	#instVars : [
		'soil',
		'repaired',
		'failed'
	],
	#category : #'Soil-Core-Visitor'
}

{ #category : #'instance creation' }
SoilRepairVisitor class >> on: aSoil [
	^ self new
		soil: aSoil;
		yourself
]

{ #category : #accessing }
SoilRepairVisitor >> failed [
	"the actions that failed, each with the text of its error"
	^ failed
]

{ #category : #initialization }
SoilRepairVisitor >> initialize [
	super initialize.
	repaired := OrderedCollection new.
	failed := OrderedCollection new
]

{ #category : #private }
SoilRepairVisitor >> rebuildSkipListLinksOf: anIndex [
	| copyOnWrite header pages current visited |
	copyOnWrite := anIndex asCopyOnWrite.
	header := copyOnWrite headerPage.
	pages := OrderedCollection with: header.
	visited := Set with: header offset.
	current := header.
	[ (current rightAt: 1) = 0 ] whileFalse: [ | nextOffset |
		nextOffset := current rightAt: 1.
		(visited includes: nextOffset) ifTrue: [ 
			^ Error signal: 'the first level is a loop at page ', nextOffset printString ].
		visited add: nextOffset.
		current := copyOnWrite store pageAt: nextOffset.
		pages add: current ].
	1 to: header level do: [ :level | | atLevel |
		atLevel := pages select: [ :each | each level >= level ].
		atLevel withIndexDo: [ :page :position |
			page rightAt: level put: (position < atLevel size 
				ifTrue: [ (atLevel at: position + 1) offset ] 
				ifFalse: [ 0 ]).
			position > 1 ifTrue: [ page leftAt: level put: (atLevel at: position - 1) offset ] ].
		"the tail: the last page of the level; of a level with no page but the header what it
		holds already, if it is 0 or the header itself, both of which are right"
		atLevel size > 1
			ifTrue: [ header leftAt: level put: atLevel last offset ]
			ifFalse: [ 
				((header leftAt: level) = 0 or: [ (header leftAt: level) = header offset ]) ifFalse: [ 
					header leftAt: level put: 0 ] ] ].
	pages do: [ :each | 
		copyOnWrite addDirtyPage: each.
		each markForWrite ].
	copyOnWrite publishPages
]

{ #category : #api }
SoilRepairVisitor >> repair: aCollectionOfRepairActions [
	aCollectionOfRepairActions do: [ :each |
		[ self visit: each.
		  repaired add: each ]
			on: Error
			do: [ :error | failed add: each -> error messageText asString ] ].
	repaired ifNotEmpty: [ soil checkpoint ]
]

{ #category : #accessing }
SoilRepairVisitor >> repaired [
	^ repaired
]

{ #category : #accessing }
SoilRepairVisitor >> soil: aSoil [
	soil := aSoil
]

{ #category : #visiting }
SoilRepairVisitor >> visitCutVersionChain: aRepairAction [
	"the versions from the newest down to the record the action names, as they lie in
	the file, written again as a chain that ends there. A chain that does not lead to
	that record any more - it was cut or changed since the check - is not touched.
	Nor is a chain of the meta segment: a finding there offers no cut (see
	SoilBrokenVersionChain>>repairActions), but one offered before that is kept with its
	finding, in the metabase for one, and can still be chosen"
	| segment record kept positions |
	segment := soil objectRepository segmentAt: aRepairAction segment.
	segment isMeta ifTrue: [
		^ Error signal: 'the version chain of a behavior description is not cut: objects name its versions by number' ].
	record := (segment basicAt: aRepairAction index) objectId: (SoilObjectId segment: aRepairAction segment index: aRepairAction index); yourself.
	kept := OrderedCollection with: record.
	positions := Set with: record position.
	[ record position = aRepairAction position ] whileFalse: [
		record hasPreviousVersion ifFalse: [ 
			^ Error signal: 'the chain does not lead to the record at position ', aRepairAction position printString ].
		(positions includes: record previousVersionPosition) ifTrue: [ 
			^ Error signal: 'the chain returns to position ', record previousVersionPosition printString, ' before the record at position ', aRepairAction position printString ].
		positions add: record previousVersionPosition.
		record := (segment recordAtPosition: record previousVersionPosition) objectId: kept first objectId; yourself.
		kept add: record ].
	segment copyVersionChain: kept.
	segment flushCachedObjectRecords
]

{ #category : #visiting }
SoilRepairVisitor >> visitRaiseSegmentIndex: aRepairAction [
	"the id the action names, or the highest the segment has records for if that is
	higher - raised to the id alone it would hand out indexes that exist. It never
	lowers the index, so the actions of several ids can come in any order"
	| segment |
	segment := soil objectRepository segmentAt: aRepairAction segment.
	segment updateLastObjectIndex: (aRepairAction index max: segment highestUsedObjectIndex)
]

{ #category : #visiting }
SoilRepairVisitor >> visitRebuildSkipListLinks: aRepairAction [
	"on the index as its segment holds it, like #visitRecomputeIndexSize:. The pages in the
	order of the first level's right pointers; a loop or a page that is not there ends it
	with an error before anything is changed. A level holds the pages that have it, the
	header page first - which has every level.
	Copies of the pages are changed and replace them in one go, as transactions can still
	use the pages. The last transaction of a page stays, its values do not change"
	soil critical: [ self rebuildSkipListLinksOf: (aRepairAction indexIn: soil) ]
]

{ #category : #visiting }
SoilRepairVisitor >> visitRecomputeIndexSize: aRepairAction [
	"on the index as its segment holds it, never on the copy-on-write layer a
	transaction sees, whose pages would never reach the disk"
	soil critical: [ (aRepairAction indexIn: soil) recomputeSize ]
]

{ #category : #visiting }
SoilRepairVisitor >> visitRemoveRegistryEntry: aRepairAction [
	"the name is taken out only while it still points where the check found it, and
	that is still nowhere. The journal knows a name only when it is added
	(SoilNewBehaviorEntry) and has no entry for taking one out; the checkpoint at the
	end of #repair: writes the registry to disk, and a replay starts after it"
	| registry current |
	registry := soil behaviorRegistry.
	current := registry 
		nameAt: aRepairAction key 
		ifAbsent: [ ^ Error signal: 'the registry has no entry for key ', aRepairAction keyString ].
	current = aRepairAction objectId ifFalse: [ 
		^ Error signal: 'the entry for key ', aRepairAction keyString, ' points at ', current printString, ' now' ].
	(SoilBrokenRegistryEntry isBroken: current in: soil) ifFalse: [ 
		^ Error signal: 'the entry for key ', aRepairAction keyString, ' points at a description now' ].
	registry removeNameAt: aRepairAction key ifAbsent: [
		^ Error signal: 'the entry for key ', aRepairAction keyString, ' could not be removed' ]
]

{ #category : #visiting }
SoilRepairVisitor >> visitWriteNil: aRepairAction [
	"the empty record written again with nil as its object, under the version and the
	previous version it had. Only while the index still points at the record the check
	found and that record is still empty - one written since holds an object of its own.
	Never in the meta segment: a finding there offers no action (SoilEmptyRecord>>
	repairActions), but one offered before could still be chosen"
	| segment record |
	segment := soil objectRepository segmentAt: aRepairAction segment.
	segment isMeta ifTrue: [
		^ Error signal: 'a behavior description is not written as nil: every object of its class depends on it' ].
	record := segment basicAt: aRepairAction index.
	record position = aRepairAction position ifFalse: [
		^ Error signal: 'object ', aRepairAction index printString, ' of segment ', aRepairAction segment printString, ' is at position ', record position printString, ' now' ].
	record bytes isEmpty ifFalse: [
		^ Error signal: 'the record at position ', record position printString, ' holds an object now' ].
	segment
		at: aRepairAction index
		putBytes: (SoilPersistentClusterVersion new
			version: record version;
			previousVersionPosition: record previousVersionPosition;
			bytes: (ByteArray streamContents: [ :stream |
				nil soilBasicSerialize: (SoilBasicSerializer new stream: stream) ]);
			serialize).
	segment flushCachedObjectRecords
]
