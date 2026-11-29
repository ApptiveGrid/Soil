"
Something a SoilTrackingVisitor carries along its walk over a database. It is shown every object id the walk reaches, every index and every cluster it reads, and collects what concerns it - it does not act on what it finds. Whether it needs a transaction to do that is its own property: a tracker that only looks at the structure on disk needs none, one that materializes objects does.

The hooks do nothing here; a tracker overrides the ones it needs.
"
Class {
	#name : #SoilTracker,
	#superclass : #Object,
	#category : #'Soil-Core-Visitor'
}

{ #category : #testing }
SoilTracker >> hasBrokenChainIn: anIndex segment: aSoilObjectSegment [
	"whether the pages of anIndex do not chain, so that reading its values would skip
	pages or never end. The visitor asks after #trackIndex:segment:in: and does not read
	the values of such an index"
	^ false
]

{ #category : #testing }
SoilTracker >> hasUnreliableHeadOf: aSoilPersistentClusterVersion in: aVisitor [
	"whether the head of the record, what it refers to and the indexes it names, cannot
	be believed - a record another one was written over has a head of bytes that only
	read as one. The visitor asks after #trackCluster:in: and follows neither the
	references nor the indexes of such a record: what is told about it is that it is
	damaged, not what its garbage points at"
	^ false
]

{ #category : #testing }
SoilTracker >> needsTransaction [
	^ false
]

{ #category : #tracking }
SoilTracker >> trackBehaviorRegistry: aSoilBehaviorRegistry in: aVisitor [
	"the names of the behavior registry, once per walk. They are not an index of a
	segment the walk reads, so they are shown here"
]

{ #category : #tracking }
SoilTracker >> trackCluster: aSoilPersistentClusterVersion in: aVisitor [
]

{ #category : #tracking }
SoilTracker >> trackIndex: anIndex segment: aSoilObjectSegment in: aVisitor [
	"an index does not know its segment; the visitor passes it along"
]

{ #category : #tracking }
SoilTracker >> trackMissingIndex: anIndexId segment: aSoilObjectSegment error: anError in: aVisitor [
	"an index a record names that cannot be opened, the error that says why. The walk
	goes on without it"
]

{ #category : #tracking }
SoilTracker >> trackObjectId: aSoilObjectId in: aVisitor [
	"every time the walk reaches aSoilObjectId, through a reference, an index value or
	a behavior description - not only the first time"
]

{ #category : #tracking }
SoilTracker >> trackUnreadableRecord: aSoilUnreadableRecord in: aVisitor [
	"a record the walk could not read, the error that says which one and why. The walk
	goes on without it"
]

{ #category : #tracking }
SoilTracker >> trackValue: aSoilObjectId ofIndex: anIndex segment: aSoilObjectSegment in: aVisitor [
	"every value the walk reads from anIndex, with the index it came from - which
	#trackObjectId:in: does not say"
]
