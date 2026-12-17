"
I am a SoilRecordCacheAccess for tests that stops the first directory lookup after #armGate in the middle of the lock of the cache: #entered is signaled when a process stands there, and it goes on after #openGate.
"
Class {
	#name : #SoilRecordCacheGatedAccess,
	#superclass : #SoilRecordCacheAccess,
	#instVars : [
		'gate',
		'blocker',
		'entered'
	],
	#category : #'Soil-Core-Tests-Cache'
}

{ #category : #gating }
SoilRecordCacheGatedAccess >> armGate [
	entered := Semaphore new.
	blocker := Semaphore new.
	gate := true
]

{ #category : #gating }
SoilRecordCacheGatedAccess >> entered [
	^ entered
]

{ #category : #gating }
SoilRecordCacheGatedAccess >> openGate [
	blocker signal
]

{ #category : #private }
SoilRecordCacheGatedAccess >> slotAt: anIndex [
	gate ifNotNil: [
		gate := nil.
		entered signal.
		blocker wait ].
	^ super slotAt: anIndex
]
