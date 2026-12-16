"
A SoilFullScanQuery is what a SoilQueryPlanner answers when the collection has no index on the property of the
query: it reads the primary and checks comparison and predicate at every object. It answers #iterator and
#count like a SoilIndexQuery and gives the same elements in the same order, by the property through its
SoilKeyEncoding and then by the primary key.

The primary is in the order of the primary key. A query for one value, equal to it, needs no sorting and reads
the primary through an index query whose predicate is the check, so it stops when the limit is reached. A
query for a range, for a start of the value or for the whole property reads every hit, sorts them in memory
and only then applies the position, the offset and the limit.

Equality and order are those of the encoding of the query, the standard one unless it brings another. A
value that the encoding refuses, nil for one, is an error, as it is when it is put into an index.

A query that is declared #beMultiKey reads a property that answers a collection of values. Every value that
fits is a hit, so an element comes once for each, with the value it came by, and #count counts those hits as
well. Equal values of one element are one value. Such a query is always read the long way: all hits are collected
and sorted by the value and the primary key, and #iterator answers the value of a hit with #attributeOf:.
"
Class {
	#name : #SoilFullScanQuery,
	#superclass : #Object,
	#instVars : [
		'query',
		'collection'
	],
	#category : #'Soil-Core-Query'
}

{ #category : #'instance creation' }
SoilFullScanQuery class >> on: aSoilQuery in: aSoilIndexedCollection [
	^ self new
		setQuery: aSoilQuery collection: aSoilIndexedCollection;
		yourself
]

{ #category : #reading }
SoilFullScanQuery >> count [
	"how many objects comparison and predicate let through, whatever position, offset and limit say"
	| hits |
	query isMultiKey ifFalse: [
		^ (self indexQuery
			predicate: self hitBlock;
			yourself) count ].
	hits := 0.
	(self indexQuery
		predicate: self hitBlock;
		yourself) iterator do: [ :each | hits := hits + (self matchingValuesOf: each) size ].
	^ hits
]

{ #category : #private }
SoilFullScanQuery >> encoding [
	^ query encoding ifNil: [ SoilKeyEncoding standard ]
]

{ #category : #private }
SoilFullScanQuery >> hitBlock [
	"true for an object that satisfies comparison and predicate of the query. For a query on a property with
	several values: with at least one of its values"
	| predicate |
	predicate := query predicate.
	^ [ :each |
		(self matchingValuesOf: each) isNotEmpty
			and: [ predicate isNil or: [ (predicate value: each) == true ] ] ]
]

{ #category : #private }
SoilFullScanQuery >> indexQuery [
	"an index query over the whole primary"
	^ collection indexQuery
]

{ #category : #private }
SoilFullScanQuery >> isHit: anObject with: aValue after: aPosition [
	"whether the hit of anObject by aValue comes after the position: by the property, then by the primary key"
	| order |
	query property ifNotNil: [ :property |
		aPosition attribute isNil ifTrue: [
			^ SoilUnsupportedError signal: 'a position without a value of the property cannot start a query on #' , property asString ].
		order := self encoding compare: aValue with: aPosition attribute.
		order = 0 ifFalse: [ ^ order > 0 ] ].
	^ (collection primaryIndexKeyOf: (anObject perform: collection indexSelector))
		> (collection primaryIndexKeyOf: aPosition primary)
]

{ #category : #private }
SoilFullScanQuery >> isHit: anObject with: aValue before: aPosition [
	"whether the hit of anObject by aValue comes before the position: by the property, then by the primary key"
	| order |
	query property ifNotNil: [ :property |
		aPosition attribute isNil ifTrue: [
			^ SoilUnsupportedError signal: 'a position without a value of the property cannot start a query on #' , property asString ].
		order := self encoding compare: aValue with: aPosition attribute.
		order = 0 ifFalse: [ ^ order < 0 ] ].
	^ (collection primaryIndexKeyOf: (anObject perform: collection indexSelector))
		< (collection primaryIndexKeyOf: aPosition primary)
]

{ #category : #private }
SoilFullScanQuery >> isOrderedByPrimaryKey [
	"whether the primary key order is the order asked for: all hits have the one value of an equal comparison.
	A property with several values is read the long way"
	^ query isMultiKey not and: [ query comparison notNil and: [ query comparison isEqual ] ]
]

{ #category : #reading }
SoilFullScanQuery >> iterator [
	^ self isOrderedByPrimaryKey
		ifTrue: [ self unsortedIterator ]
		ifFalse: [ self sortedIterator ]
]

{ #category : #private }
SoilFullScanQuery >> matchingValuesOf: anObject [
	"the values of the property of anObject that the comparison lets through, equal values once, in the order
	the object has them. One for a property with one value, none when it does not fit"
	| encoding comparison property values |
	encoding := self encoding.
	comparison := query comparison.
	property := query property.
	values := query isMultiKey
		ifTrue: [ self valuesOf: anObject ]
		ifFalse: [ { anObject perform: property } ].
	^ (values select: [ :each |
		comparison isNil or: [
			[ comparison matches: each encoding: encoding ]
				on: SoilUnsupportedError
				do: [ :error |
					SoilUnsupportedError signal: 'property #' , property asString , ' of ' , anObject printString , ': ' , error messageText ] ] ])
		inject: OrderedCollection new
		into: [ :kept :each |
			(kept anySatisfy: [ :other | (encoding compare: other with: each) = 0 ]) ifFalse: [ kept add: each ].
			kept ]
]

{ #category : #private }
SoilFullScanQuery >> orderOf: aHit before: anotherHit [
	"whether the hit aHit, an association of an object and the value it comes by, comes before anotherHit: by the
	value through the encoding, then by the primary key"
	| indexSelector order |
	indexSelector := collection indexSelector.
	order := self encoding compare: aHit value with: anotherHit value.
	order = 0 ifFalse: [ ^ order < 0 ].
	^ (collection primaryIndexKeyOf: (aHit key perform: indexSelector))
		< (collection primaryIndexKeyOf: (anotherHit key perform: indexSelector))
]

{ #category : #private }
SoilFullScanQuery >> setQuery: aSoilQuery collection: aSoilIndexedCollection [
	query := aSoilQuery.
	collection := aSoilIndexedCollection
]

{ #category : #private }
SoilFullScanQuery >> sortedIterator [
	"reads every hit, sorts, then drops what is before the position and applies offset and limit. A hit is an
	object and the value it comes by"
	| hits sorted |
	hits := OrderedCollection new.
	(self indexQuery
		predicate: self hitBlock;
		yourself) iterator do: [ :each |
			(self matchingValuesOf: each) do: [ :value | hits add: each -> value ] ].
	sorted := hits asArray sort: [ :one :other | self orderOf: one before: other ].
	query start ifNotNil: [ :position |
		sorted := sorted select: [ :each |
			query isBackward
				ifTrue: [ self isHit: each key with: each value before: position ]
				ifFalse: [ self isHit: each key with: each value after: position ] ] ].
	query isBackward ifTrue: [ sorted := sorted reversed ].
	sorted := query offset
		ifNil: [ sorted ]
		ifNotNil: [ :offset | sorted allButFirst: (offset min: sorted size) ].
	query limit ifNotNil: [ :limit | sorted := sorted first: (limit min: sorted size) ].
	^ SoilFullScanIterator
		on: (sorted collect: [ :each | each key ])
		attributes: (sorted collect: [ :each | each value ])
]

{ #category : #private }
SoilFullScanQuery >> unsortedIterator [
	"the primary in its own order, which is the one asked for"
	| indexQuery |
	indexQuery := self indexQuery
		predicate: self hitBlock;
		offset: query offset;
		limit: query limit;
		yourself.
	query isBackward ifTrue: [ indexQuery backwards ].
	query start ifNotNil: [ :position | | key |
		key := collection primaryIndexKeyOf: position primary.
		query isBackward
			ifTrue: [ indexQuery before: key ]
			ifFalse: [ indexQuery after: key ] ].
	^ indexQuery iterator
]

{ #category : #private }
SoilFullScanQuery >> valuesOf: anObject [
	"the values of the property of anObject for a query that takes it as a collection of values. Not nil,
	not a string or a byte array, which are collections of other things"
	| values |
	values := anObject perform: query property.
	(values isCollection and: [ values isString not and: [ (values isKindOf: ByteArray) not ] ]) ifFalse: [
		^ SoilUnsupportedError signal: 'property #' , query property asString , ' of ' , anObject printString
			, ' is no collection of values: ' , values printString ].
	^ values
]
