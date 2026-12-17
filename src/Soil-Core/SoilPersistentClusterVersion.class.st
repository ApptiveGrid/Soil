Class {
	#name : #SoilPersistentClusterVersion,
	#superclass : #SoilClusterRecord,
	#instVars : [
		'fingerprint',
		'length'
	],
	#category : #'Soil-Core-Model'
}

{ #category : #'cache weight' }
SoilPersistentClusterVersion class >> cacheWeightBase [
	"bytes in memory of an empty record: the record, its object id and three empty collections.
	One of the three constants of #cacheWeight. They were fitted against #soilSizeInMemory on
	real databases (Soil Archiv, Global Cache, J and L), and SoilClusterVersionTest
	>> #testCacheWeightFollowsSoilSizeInMemory keeps them there: change them together"
	^ 270
]

{ #category : #'cache weight' }
SoilPersistentClusterVersion class >> cacheWeightPerBehaviorDescription [
	"net bytes in memory per entry of behaviorDescriptions, see #cacheWeightBase"
	^ 40
]

{ #category : #'cache weight' }
SoilPersistentClusterVersion class >> cacheWeightPerReference [
	"net bytes in memory per entry of references, see #cacheWeightBase"
	^ 25
]

{ #category : #visiting }
SoilPersistentClusterVersion >> acceptSoil: aSoilVisitor [ 
	^ aSoilVisitor visitPersistentClusterVersion: self
]

{ #category : #converting }
SoilPersistentClusterVersion >> asNewClusterVersion [
	^ SoilNewClusterVersion new 
		object: object;
		objectId: objectId;
		transaction: transaction;
		previousVersionPosition: position;
		previousVersionRecord: self
]

{ #category : #'cache weight' }
SoilPersistentClusterVersion >> cacheWeight [
	"my estimated size in memory in bytes, the weight in a SoilRecordCache. It is the size on
	disk plus a share for each reference and each behavior description plus a fixed share, a
	few percent off #soilSizeInMemory at 6 ns and without allocation instead of microseconds
	and kilobytes. It depends on state that does not change while I am cached (a cached record
	is replaced, not changed), so it answers the same every time. Needs #length, that is a
	record read with #readFrom: or #readWithoutPayloadFrom:"
	^ length
		+ (references size * self class cacheWeightPerReference)
		+ (behaviorDescriptions size * self class cacheWeightPerBehaviorDescription)
		+ self class cacheWeightBase
]

{ #category : #accessing }
SoilPersistentClusterVersion >> ensureFingerprint [
	fingerprint ifNil: [ 
		fingerprint := object soilRecursiveHash ]
]

{ #category : #testing }
SoilPersistentClusterVersion >> hasChanged [
	^ fingerprint ~= object soilRecursiveHash 
]

{ #category : #accessing }
SoilPersistentClusterVersion >> length [
	"how many bytes the record takes in the file, head and payload"
	^ length
]

{ #category : #accessing }
SoilPersistentClusterVersion >> location [
	^ SoilRecordLocation position: position length: length
]

{ #category : #accessing }
SoilPersistentClusterVersion >> materializeObject [
	^ self materializeObjectUsing: self newMaterializer 
]

{ #category : #accessing }
SoilPersistentClusterVersion >> materializeObjectUsing: aMaterializer [
	object := aMaterializer 
		stream: bytes readStream;
		externalObjectRegistry: self;
		materialize.
	^ object
]

{ #category : #'instance creation' }
SoilPersistentClusterVersion >> newMaterializer [ 
	^ transaction newMaterializer
]

{ #category : #accessing }
SoilPersistentClusterVersion >> position [
	^ position 
]

{ #category : #printing }
SoilPersistentClusterVersion >> printOn: aStream [ 
	aStream << 'persistent record: '.
	objectId ifNotNil: [  
		aStream << 'oid='.
		objectId printOn: aStream ].
	object ifNotNil: [  
		aStream << ' '.
		object printOn: aStream ].
	aStream 
		<< 'version=' << version asString 
		<< ',previous=' << previousVersionPosition asString.
	

]

{ #category : #'instance creation' }
SoilPersistentClusterVersion >> readFrom: stream [ 
	| objectSize |
	objectSize := self readHeadFrom: stream.
	bytes := stream next: objectSize.
	length := stream position - position
]

{ #category : #'instance creation' }
SoilPersistentClusterVersion >> readHeadFrom: stream [
	"everything before the payload; answers how many bytes of payload follow"
	| numberOfReferences numberOfBehaviorDescriptions numberOfIndexIds |
	position := stream position.
	version := stream nextLengthEncodedInteger.
	previousVersionPosition := stream nextLengthEncodedInteger.
	
	"behavior descriptions"
	numberOfBehaviorDescriptions := stream nextLengthEncodedInteger.
	behaviorDescriptions := OrderedCollection new: numberOfBehaviorDescriptions.
	1 to: numberOfBehaviorDescriptions do: [:n |
		behaviorDescriptions add: ((SoilVersionedObjectId segment: 0 index: stream nextLengthEncodedInteger)
			version: stream nextLengthEncodedInteger) ]. 
	"references"
	numberOfReferences := stream nextLengthEncodedInteger.
	references := OrderedCollection new: numberOfReferences.
	1 to: numberOfReferences do: [:n | 
		"reading without guard"
		self basicAddReference: (SoilObjectId readFrom: stream)]. 
	"indexes"
	numberOfIndexIds := stream nextLengthEncodedInteger.
	indexIds := OrderedCollection new: numberOfIndexIds.
	1 to: numberOfIndexIds do: [:n | | idSize |
		idSize := stream next.
		indexIds add: (stream next: idSize) asString ]. 
	"the size of the object in bytes that follow"
	^ stream nextLengthEncodedInteger
]

{ #category : #'instance creation' }
SoilPersistentClusterVersion >> readWithoutPayloadFrom: stream [
	"The record up to its payload, which is not read: enough to know its version, its
	previous version and how long it is"
	length := (self readHeadFrom: stream) + stream position - position
]

{ #category : #initialization }
SoilPersistentClusterVersion >> resetBytes [
	bytes := nil 
]

{ #category : #comparing }
SoilPersistentClusterVersion >> soilSizeInMemory [
	"recursive #sizeInMemory for Soil. 
	Note: only works for some objects, e.g. SoilPersistentClusterVersion"
	^ self sizeInMemory 
		+ objectId soilSizeInMemory 
		+ references soilSizeInMemory
		+ bytes sizeInMemory 
		"+ committed sizeInMemory" "boolean: shared"
		+ previousVersionPosition sizeInMemory 
		+ version sizeInMemory 
		+ behaviorDescriptions soilSizeInMemory
		+ indexIds soilSizeInMemory
		+ position sizeInMemory
		"+ changed sizeInMemory" "boolean: shared"
]
