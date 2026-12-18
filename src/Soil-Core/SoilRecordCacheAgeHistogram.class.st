"
I am what SoilRecordCache>>#ageHistogram answers: for each access and each age class the number of records and their weight. The age of a record is the number of epochs since it was last used. My boundaries are the upper limits of the classes, exclusive: with #(1 5 15) the classes are an age of 0, of 1 to 4, of 5 to 14, and 15 or more; there is one class more than there are boundaries. What an epoch is, is up to whoever advances it (about a minute in the default).
"
Class {
	#name : #SoilRecordCacheAgeHistogram,
	#superclass : #Object,
	#instVars : [
		'boundaries',
		'epoch',
		'counts',
		'weights'
	],
	#category : #'Soil-Core-Cache'
}

{ #category : #'instance creation' }
SoilRecordCacheAgeHistogram class >> boundaries: anArray [
	^ self new
		setBoundaries: anArray;
		yourself
]

{ #category : #accessing }
SoilRecordCacheAgeHistogram class >> defaultBoundaries [
	"in epochs, a minute each: now, five minutes, a quarter of an hour, an hour, four hours, a day"
	^ #(1 5 15 60 240 1440)
]

{ #category : #accessing }
SoilRecordCacheAgeHistogram >> accesses [
	^ counts keys
]

{ #category : #adding }
SoilRecordCacheAgeHistogram >> addAccess: anAccess age: anAge weight: aWeight [
	| class perClass |
	class := self classOfAge: anAge.
	perClass := counts at: anAccess ifAbsentPut: [ Array new: boundaries size + 1 withAll: 0 ].
	perClass at: class put: (perClass at: class) + 1.
	perClass := weights at: anAccess ifAbsentPut: [ Array new: boundaries size + 1 withAll: 0 ].
	perClass at: class put: (perClass at: class) + aWeight
]

{ #category : #accessing }
SoilRecordCacheAgeHistogram >> boundaries [
	^ boundaries
]

{ #category : #accessing }
SoilRecordCacheAgeHistogram >> classCount [
	^ boundaries size + 1
]

{ #category : #private }
SoilRecordCacheAgeHistogram >> classOfAge: anAge [
	"the index of the class: the first one whose boundary is above the age, a negative age is none"
	1 to: boundaries size do: [ :index |
		anAge < (boundaries at: index) ifTrue: [ ^ index ] ].
	^ boundaries size + 1
]

{ #category : #accessing }
SoilRecordCacheAgeHistogram >> countsFor: anAccess [
	"the number of records in each class, all zero for an access that holds none"
	^ counts at: anAccess ifAbsent: [ Array new: self classCount withAll: 0 ]
]

{ #category : #accessing }
SoilRecordCacheAgeHistogram >> epoch [
	"the epoch the last chunk was read at"
	^ epoch
]

{ #category : #accessing }
SoilRecordCacheAgeHistogram >> epoch: anInteger [
	epoch := anInteger
]

{ #category : #private }
SoilRecordCacheAgeHistogram >> setBoundaries: anArray [
	boundaries := anArray asArray.
	counts := IdentityDictionary new.
	weights := IdentityDictionary new
]

{ #category : #accessing }
SoilRecordCacheAgeHistogram >> totalCount [
	^ counts inject: 0 into: [ :sum :each | sum + each sum ]
]

{ #category : #accessing }
SoilRecordCacheAgeHistogram >> totalWeight [
	^ weights inject: 0 into: [ :sum :each | sum + each sum ]
]

{ #category : #accessing }
SoilRecordCacheAgeHistogram >> weightsFor: anAccess [
	"the weight of the records in each class, all zero for an access that holds none"
	^ weights at: anAccess ifAbsent: [ Array new: self classCount withAll: 0 ]
]
