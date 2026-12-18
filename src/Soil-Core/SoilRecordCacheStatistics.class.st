"
I count what the hand and the lock of a SoilRecordCache do: the runs of the hand, the slots it visited, and the entries into the lock that found it owned. All three are written under the lock of the cache, except the last one, which is written just before the lock is asked for, by the process that found it owned. Its increment contains no send, where a process could be switched, so two processes cannot lose a count of each other; the others write other fields.

A reader that wants numbers that belong together takes a #copy while it holds the lock (SoilRecordCache>>#critical:).
"
Class {
	#name : #SoilRecordCacheStatistics,
	#superclass : #Object,
	#instVars : [
		'handRuns',
		'handSteps',
		'contendedEntries'
	],
	#category : #'Soil-Core-Cache'
}

{ #category : #accessing }
SoilRecordCacheStatistics >> contendedEntries [
	"how often a process found the lock owned when it came for it"
	^ contendedEntries
]

{ #category : #counting }
SoilRecordCacheStatistics >> countContendedEntry [
	contendedEntries := contendedEntries + 1
]

{ #category : #counting }
SoilRecordCacheStatistics >> countHandRun [
	"the hand has to run because a record does not fit"
	handRuns := handRuns + 1
]

{ #category : #counting }
SoilRecordCacheStatistics >> countHandStep [
	"the hand visits a slot, free or not"
	handSteps := handSteps + 1
]

{ #category : #accessing }
SoilRecordCacheStatistics >> handRuns [
	^ handRuns
]

{ #category : #accessing }
SoilRecordCacheStatistics >> handSteps [
	^ handSteps
]

{ #category : #initialization }
SoilRecordCacheStatistics >> initialize [
	super initialize.
	handRuns := 0.
	handSteps := 0.
	contendedEntries := 0
]
