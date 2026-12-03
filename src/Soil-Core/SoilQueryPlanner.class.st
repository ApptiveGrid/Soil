"
A SoilQueryPlanner turns the SoilQuery of a user into what reads, for one SoilIndexedCollection. It has one rule:
if the collection has an index on the property of the query, its own index counts, the planner builds a
SoilIndexQuery from it with the range of the comparison, the predicate, the position, offset and limit.
If it has none, it answers a SoilFullScanQuery that reads the index of the collection and checks comparison and
predicate at every object. A query without a property reads the index of the collection.

Both answer #iterator and #count, and both give the same elements in the same order: by the property
through its encoding, then by the primary key. An index is only a speed-up.

An index that is building, see SoilIndexedCollection>>#addIndexInBackground:, is not chosen either, it does not hold
every element yet: the query is a full scan until the build is done.

An index with a predicate, a partial index, is never chosen here, it does not hold every element. There
are none yet; when there are, they are named explicitly and read through an index query built by hand.
"
Class {
	#name : #SoilQueryPlanner,
	#superclass : #Object,
	#instVars : [
		'collection'
	],
	#category : #'Soil-Core-Query'
}

{ #category : #'instance creation' }
SoilQueryPlanner class >> on: aSoilIndexedCollection [
	^ self new
		collection: aSoilIndexedCollection;
		yourself
]

{ #category : #accessing }
SoilQueryPlanner >> collection: aSoilIndexedCollection [
	collection := aSoilIndexedCollection
]

{ #category : #private }
SoilQueryPlanner >> indexQueryFor: aSoilQuery on: anIndex [
	| indexQuery |
	indexQuery := anIndex query.
	aSoilQuery comparison ifNotNil: [ :comparison |
		indexQuery range: (comparison rangeIn: anIndex layout) ].
	indexQuery
		predicate: aSoilQuery predicate;
		offset: aSoilQuery offset;
		limit: aSoilQuery limit.
	aSoilQuery isBackward ifTrue: [ indexQuery backwards ].
	aSoilQuery start ifNotNil: [ :position | | key |
		key := self keyOf: position in: anIndex for: aSoilQuery.
		aSoilQuery isBackward
			ifTrue: [ indexQuery before: key ]
			ifFalse: [ indexQuery after: key ] ].
	^ indexQuery
]

{ #category : #private }
SoilQueryPlanner >> indexRangeOf: aComparison [
	"the range of keys of the primary that lets through what aComparison does. The keys of a dictionary
	are packed numbers, so the start of a value is no range of them"
	| bytesOf |
	aComparison kind == #startingWith ifTrue: [
		^ SoilUnsupportedError signal: 'the start of a primary key cannot be read, its keys are packed as numbers' ].
	bytesOf := [ :value |
		value ifNotNil: [ (collection primaryIndexKeyOf: value) asByteArrayOfSize: collection primaryKeySize ] ].
	^ SoilKeyRange
		firstKey: (bytesOf value: aComparison low)
		lastKey: (bytesOf value: aComparison high)
		keySize: collection primaryKeySize
		includeFirst: aComparison includesFirst
		includeLast: aComparison includesLast
]

{ #category : #private }
SoilQueryPlanner >> keyOf: aPosition in: anIndex for: aSoilQuery [
	"the whole key of the entry a position stands for in the derived index anIndex"
	aPosition attribute isNil ifTrue: [
		^ SoilUnsupportedError signal: 'a position without a value of the property cannot start a query on #' , aSoilQuery property asString ].
	^ anIndex layout
		keyFor: aPosition attribute
		primaryKey: (collection primaryKeyBytesForValue: aPosition primary)
]

{ #category : #planning }
SoilQueryPlanner >> plan: aSoilQuery [
	"an index query or a scan, as the rule in the class comment says"
	| index property |
	property := aSoilQuery property.
	(property isNil and: [ aSoilQuery comparison notNil ]) ifTrue: [
		^ SoilUnsupportedError signal: 'a comparison needs the property it is about' ].
	(property isNil or: [ property == collection indexSelector ]) ifTrue: [
		^ self queryOnIndexFor: aSoilQuery ].
	index := collection readableIndexFor: property.
	index ifNil: [ ^ SoilFullScanQuery on: aSoilQuery in: collection ].
	(aSoilQuery isMultiKey and: [ index isMultiKey not ]) ifTrue: [
		^ SoilUnsupportedError signal: 'the query takes #' , property asString , ' as a collection of values, the index on it holds one key per element' ].
	^ self indexQueryFor: aSoilQuery on: index
]

{ #category : #private }
SoilQueryPlanner >> queryOnIndexFor: aSoilQuery [
	"the query over the primary, which holds the elements in the order of the primary key. The
	property is its key, if one is given, and its keys are numbers: a comparison is a range of them"
	| indexQuery |
	indexQuery := collection indexQuery.
	aSoilQuery comparison ifNotNil: [ :comparison |
		indexQuery range: (self indexRangeOf: comparison) ].
	indexQuery
		predicate: aSoilQuery predicate;
		offset: aSoilQuery offset;
		limit: aSoilQuery limit.
	aSoilQuery isBackward ifTrue: [ indexQuery backwards ].
	aSoilQuery start ifNotNil: [ :position | | key |
		key := collection primaryIndexKeyOf: position primary.
		aSoilQuery isBackward
			ifTrue: [ indexQuery before: key ]
			ifFalse: [ indexQuery after: key ] ].
	^ indexQuery
]
