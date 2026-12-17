Class {
	#name : #SoilClusterVersionTest,
	#superclass : #TestCase,
	#category : #'Soil-Core-Tests-Model'
}


{ #category : #running }
SoilClusterVersionTest >> persistentRecordWithPayload: aNumber references: numberOfReferences behaviorDescriptions: numberOfDescriptions [
	"a record as it is read from disk: written out and read back like in
	SoilCachedObjectSegment>>#at:putBytes:, with its object id set"
	| record bytes |
	record := SoilPersistentClusterVersion new
		version: 12;
		previousVersionPosition: 100;
		bytes: (ByteArray new: aNumber withAll: 7);
		behaviorDescriptions: ((1 to: numberOfDescriptions) collect: [ :each | SoilBehaviorDescription new
			objectId: each asSoilObjectId;
			version: 10 ]);
		references: ((1 to: numberOfReferences) collect: [ :each | (each + 3) asSoilObjectId ]) asOrderedCollection.
	bytes := record serialize.
	^ (SoilPersistentClusterVersion readFrom: bytes readStream)
		objectId: (SoilObjectId segment: 1 index: 5);
		position: 4096;
		yourself
]

{ #category : #tests }
SoilClusterVersionTest >> testCacheWeightFollowsSoilSizeInMemory [
	"The constants of #cacheWeight were fitted on real databases (Soil Archiv, Global Cache, J
	and K): the error against soilSizeInMemory per record is 4.5 to 5.0 % at the 99th
	percentile and 6.0 % at most, over four databases, largest for very small records (38 to
	95 bytes), which the formula overestimates. The bound is 7 %, above that maximum. If the
	shape of the record changes and this goes red, fit the three constants (class side of
	SoilPersistentClusterVersion) again."
	#( #(0 0 0) #(10 0 0) #(100 3 3) #(300 40 0) #(300 0 40) #(2000 20 5) #(50000 200 20) #(1000000 5 5) ) do: [ :each | | record estimate actual |
		record := self
			persistentRecordWithPayload: each first
			references: each second
			behaviorDescriptions: each third.
		estimate := record cacheWeight.
		actual := record soilSizeInMemory.
		self
			assert: (estimate - actual) abs / actual <= 0.07
			description: 'weight ' , estimate printString , ' against ' , actual printString , ' for ' , each printString ]
]

{ #category : #tests }
SoilClusterVersionTest >> testCacheWeightFormula [
	| record |
	record := self persistentRecordWithPayload: 100 references: 4 behaviorDescriptions: 2.
	self
		assert: record cacheWeight
		equals: record length + (4 * SoilPersistentClusterVersion cacheWeightPerReference) + (2 * SoilPersistentClusterVersion cacheWeightPerBehaviorDescription) + SoilPersistentClusterVersion cacheWeightBase.
	"the weight of a record that is not changed does not change"
	self assert: record cacheWeight equals: record cacheWeight
]

{ #category : #tests }
SoilClusterVersionTest >> testLengthOfRecordWrittenThrough [
	"as SoilCachedObjectSegment>>#at:putBytes: builds the record it caches"
	| bytes record |
	bytes := (self persistentRecordWithPayload: 300 references: 3 behaviorDescriptions: 2) serialize.
	record := (SoilPersistentClusterVersion readFrom: bytes readStream)
		objectId: (SoilObjectId segment: 1 index: 5);
		position: 4096;
		yourself.
	self assert: record length equals: bytes size
]

{ #category : #tests }
SoilClusterVersionTest >> testPersistentClusterVersionMemory [
	| record |
	record := SoilPersistentClusterVersion new
		version: 12;
		previousVersionPosition: 100;
		bytes: #[ 9 8 7 6 5 4 3 2 1];
		behaviorDescriptions: ({ 1 . 2 . 3 } collect: [ : each | SoilBehaviorDescription new 
			objectId: each asSoilObjectId;
			version: 10 atRandom;
			initializeFromBehavior: Point]);
		references: ({ 4 . 5 . 6 } collect: #asSoilObjectId).
		

	"1128 since a record keeps its length in the file (8 bytes for the slot)"
	self assert: record soilSizeInMemory equals: 1128
]

{ #category : #tests }
SoilClusterVersionTest >> testPersistentClusterVersionRoundtrip [
	| record bytes read |
	record := SoilPersistentClusterVersion new
		version: 12;
		previousVersionPosition: 100;
		bytes: #[ 9 8 7 6 5 4 3 2 1];
		behaviorDescriptions: ({ 1 . 2 . 3 } collect: [ : each | SoilBehaviorDescription new 
			objectId: each asSoilObjectId;
			version: 10 atRandom ]);
		references: ({ 4 . 5 . 6 } collect: #asSoilObjectId).
	bytes := ByteArray streamContents: [ :stream |
		record serializeOn: stream ].
	read := SoilPersistentClusterVersion new readFrom: bytes readStream.
	self assert: read version equals: 12.
	self assert: read previousVersionPosition equals: 100.
	self assert: read bytes equals: #[ 9 8 7 6 5 4 3 2 1].
	self assertCollection: (read behaviorDescriptions collect: #index) hasSameElements: ({ 1 . 2 . 3 }).
	self assertCollection: (read references collect: #index) hasSameElements: ({ 4 . 5 . 6 })
		
		
]
