"
I am a record cache that the databases of an image share. My class side holds the one of the image (#default), made when first asked for. I weigh in bytes (#cacheWeight) and start with a budget of 512 MiB and at most 64 MiB for one record; the embedder sets both on me. The access of a database at me refuses to change them (SoilRecordCacheAccess>>#maximumWeight: and the like), because that would change them for all. See SoilSetup>>#cacheObjectRecordsShared.
"
Class {
	#name : #SoilSharedRecordCache,
	#superclass : #SoilRecordCache,
	#classInstVars : [
		'default'
	],
	#category : #'Soil-Core-Cache'
}

{ #category : #accessing }
SoilSharedRecordCache class >> default [
	^ default ifNil: [ default := self new ]
]

{ #category : #accessing }
SoilSharedRecordCache class >> reset [
	"forget the store of the image, #default answers a new one from now on. The accesses that
	are still at the old one stay there: they keep working and counting against it, nothing
	closes them, and it is collected when the last of them is gone. For tests, and for an
	embedder that wants a new budget at a time when no database is open"
	default := nil
]

{ #category : #initialization }
SoilSharedRecordCache >> initialize [
	super initialize.
	self
		maximumWeight: 512 * 1024 * 1024;
		maximumEntryWeight: 64 * 1024 * 1024
]

{ #category : #testing }
SoilSharedRecordCache >> isShared [
	^ true
]
