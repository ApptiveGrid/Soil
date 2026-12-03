"
A SoilIndexPortionCheck is run when a transaction commits a portion of the build of a derived index in the background,
see SoilIndexedCollection>>#buildNextPortionOf:size:. The portion has read some elements of the primary and
put their keys into the index. That is only right if they are still as the portion read them, so the check fails
the commit with a SoilIndexHasConcurrentChange when a transaction committed since the one of the portion read has
written one of these elements, or has an entry of any index for one of them, which is what a removal from the primary
and a change of a key leave. A journal that is not there any more is taken as a change.

Unlike its superclass it does not fail for any other change of the primary: an element that was added since has a
writer that maintains the index itself, and an element the portion does not hold does not concern it.

The caller repeats the portion in a new transaction.
"
Class {
	#name : #SoilIndexPortionCheck,
	#superclass : #SoilIndexRebuildCheck,
	#category : #'Soil-Core-Index-Common'
}

{ #category : #private }
SoilIndexPortionCheck >> isChangeIn: aJournal [
	^ aJournal entries anySatisfy: [ :each |
		each providesObjectIds and: [ each objectIds anySatisfy: [ :id | elementIds includes: id ] ] ]
]
