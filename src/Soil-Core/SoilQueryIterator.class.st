"
A SoilQueryIterator is what a SoilQuery answers to #iterator. It reads through the iterator of
whatever the planner chose and adds the position as values, which is the same for an index and a scan.
It answers the reading protocol of an index iterator: #next, #next:, #do:, #atEnd, #upToEnd and #first,
and #position, the SoilQueryPosition of the hit delivered last, nil before the first.
"
Class {
	#name : #SoilQueryIterator,
	#superclass : #Object,
	#instVars : [
		'query',
		'iterator',
		'last'
	],
	#category : #'Soil-Core-Query'
}

{ #category : #'instance creation' }
SoilQueryIterator class >> on: aSoilQuery plan: anIterator [
	^ self new
		setQuery: aSoilQuery iterator: anIterator;
		yourself
]

{ #category : #testing }
SoilQueryIterator >> atEnd [
	^ iterator atEnd
]

{ #category : #private }
SoilQueryIterator >> attributeOfLast [
	"the value of the property the hit delivered last comes by. The value the element has, but for a
	property with several values: the one the hit was found by"
	| selector index |
	selector := query property.
	index := query collection indexFor: selector.
	((index ifNil: [ query isMultiKey ] ifNotNil: [ index isMultiKey ]) )
		ifFalse: [ ^ last perform: selector ].
	^ iterator attributeOf: last
]

{ #category : #enumerating }
SoilQueryIterator >> do: aBlock [
	iterator do: [ :each |
		last := each.
		aBlock value: each ]
]

{ #category : #accessing }
SoilQueryIterator >> first [
	^ last := iterator first
]

{ #category : #accessing }
SoilQueryIterator >> next [
	| next |
	next := iterator next.
	next ifNotNil: [ last := next ].
	^ next
]

{ #category : #accessing }
SoilQueryIterator >> next: anInteger [
	| result next |
	result := OrderedCollection new: anInteger.
	[ result size < anInteger and: [ (next := self next) notNil ] ] whileTrue: [ result add: next ].
	^ result
]

{ #category : #accessing }
SoilQueryIterator >> position [
	"the place of the hit delivered last, as values: its property and its primary value. For a property
	with several values per element the value the hit was found by"
	| indexSelector |
	last ifNil: [ ^ nil ].
	indexSelector := query collection indexSelector.
	^ query property
		ifNil: [ SoilQueryPosition primary: (last perform: indexSelector) ]
		ifNotNil: [
			SoilQueryPosition
				attribute: self attributeOfLast
				primary: (last perform: indexSelector) ]
]

{ #category : #accessing }
SoilQueryIterator >> query [
	^ query
]

{ #category : #initialization }
SoilQueryIterator >> setQuery: aSoilQuery iterator: anIterator [
	query := aSoilQuery.
	iterator := anIterator
]

{ #category : #enumerating }
SoilQueryIterator >> upToEnd [
	| result next |
	result := OrderedCollection new.
	[ (next := self next) notNil ] whileTrue: [ result add: next ].
	^ result
]
