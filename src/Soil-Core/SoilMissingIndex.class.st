"
An index a record names that cannot be opened: there is no file of that id in the indexes of the segment, or the id is not one - a record another one was written over has a head of bytes that only read as one, and the ids of its indexes are what the other record held there. In 689b5eaa they were '' and a lone pound sign padded with blanks.

Nothing is repaired here. Whether the index is gone or the id is garbage, and what the object was that should hold it, is for a person to find out; that the record is damaged is usually named beside it (SoilEmptyRecord, SoilUnreadableRecordFinding).
"
Class {
	#name : #SoilMissingIndex,
	#superclass : #SoilIndexFinding,
	#instVars : [
		'reason'
	],
	#category : #'Soil-Core-Consistency'
}

{ #category : #'instance creation' }
SoilMissingIndex class >> segment: anInteger indexId: anIndexId reason: aString [
	^ self new
		segment: anInteger indexId: anIndexId;
		reason: aString;
		yourself
]

{ #category : #accessing }
SoilMissingIndex >> asDictionary [
	^ super asDictionary
		at: #reason put: reason;
		yourself
]

{ #category : #accessing }
SoilMissingIndex >> description [
	^ 'index ', indexId printString, ' of segment ', segment printString, ' cannot be opened: ', reason
]

{ #category : #accessing }
SoilMissingIndex >> kind [
	^ #missingIndex
]

{ #category : #accessing }
SoilMissingIndex >> reason [
	^ reason
]

{ #category : #accessing }
SoilMissingIndex >> reason: aString [
	reason := aString
]
