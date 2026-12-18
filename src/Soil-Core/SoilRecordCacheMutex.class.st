"
I am the Mutex of a SoilRecordCache, with one question more: #isOwned. A process that comes for the lock asks it first, to count the entries that find the lock taken. Mutex has no such question in Pharo 11 to 14 (Pharo 15 has #owner). It does have the instance variable owner in all of them, which #critical: sets while a process is inside and clears when it leaves, so #isOwned reads that.
"
Class {
	#name : #SoilRecordCacheMutex,
	#superclass : #Mutex,
	#category : #'Soil-Core-Cache'
}

{ #category : #testing }
SoilRecordCacheMutex >> isOwned [
	"whether a process is inside #critical: now, the one asking included"
	^ owner notNil
]
