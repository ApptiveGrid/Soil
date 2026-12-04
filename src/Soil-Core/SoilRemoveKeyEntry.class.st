"
Logs removal of a key (or key-value in multikey mode).

Removal is Logged by the indexed dictionary when overriding an entry with a SoilRemovedID.
"
Class {
	#name : #SoilRemoveKeyEntry,
	#superclass : #SoilIndexJournalEntry,
	#instVars : [
		'key',
		'oldValue'
	],
	#category : #'Soil-Core-Journal'
}

{ #category : #'accessing - defaults' }
SoilRemoveKeyEntry class >> journalTypeCode [
	^ 4
]

{ #category : #accessing }
SoilRemoveKeyEntry >> address [
	^ self key asByteArray asString
]

{ #category : #committing }
SoilRemoveKeyEntry >> commitIn: soil recovery: aBoolean [
	| iterator index |
	index := ((soil objectRepository segmentAt: self segment) indexAt: id).
	iterator := index newIterator.
	"on recovery we ignore a missing key because it can be removed already and the replay
	would fail always. But we still want to fail in a regular commit"
	aBoolean 
		ifTrue: [ 
			index hasUniqueKeys 
				ifTrue: [ iterator removeKey: self key ifAbsent: [ "ignore missing key" ] ]
				ifFalse: [ iterator removeKey: self key value: oldValue ifAbsent: [ "ignore missing key" ] ] ]
		ifFalse: [ 
			index hasUniqueKeys 
				ifTrue: [ iterator removeKey: self key ]
				ifFalse: [ iterator removeKey: self key value: oldValue ]
			 ].
	iterator updateCurrentTransaction: transactionId 
]

{ #category : #accessing }
SoilRemoveKeyEntry >> context [ 
	^ id 
]

{ #category : #testing }
SoilRemoveKeyEntry >> isForItem: anItem index: indexId [
	id = indexId ifFalse: [ ^false ].
	
	^ self key = anItem key and: [
		anItem value isRemoved and: [
			anItem value isRestorable and: [
				SoilIndexItemsPage value: anItem value removedId matches: oldValue ] ] ]

]

{ #category : #accessing }
SoilRemoveKeyEntry >> key [
	"the key may be given as a block or as a SoilLateKey, like the key of a SoilAddKeyEntry, for a key that depends on
	the id of a new object, which is only set when the transaction commits"
	^ key value
]

{ #category : #accessing }
SoilRemoveKeyEntry >> key: aString [ 
	key := aString 
]

{ #category : #testing }
SoilRemoveKeyEntry >> modifiesIndex [
	^ true
]

{ #category : #accessing }
SoilRemoveKeyEntry >> objectIds [
	^ { oldValue }
]

{ #category : #accessing }
SoilRemoveKeyEntry >> oldValue [

	^ oldValue
]

{ #category : #accessing }
SoilRemoveKeyEntry >> oldValue: aString [ 
	oldValue := aString
]

{ #category : #testing }
SoilRemoveKeyEntry >> providesObjectIds [ 
	^ true
]

{ #category : #'instance creation' }
SoilRemoveKeyEntry >> readFrom: aStream [
	| idSize |
	super readFrom: aStream.
	idSize := aStream next.
	id := (aStream next: idSize) asString.
	key := (aStream next: aStream nextLengthEncodedInteger) asInteger.
	oldValue := (aStream next: aStream nextLengthEncodedInteger) asSoilObjectId .
]

{ #category : #resolving }
SoilRemoveKeyEntry >> resolveLateKey [
	"see SoilAddKeyEntry>>#resolveLateKey"
	key := (key isKindOf: SoilLateKey)
		ifTrue: [ key resolve ]
		ifFalse: [ key value ]
]

{ #category : #writing }
SoilRemoveKeyEntry >> writeOn: aStream [ 
	| keyByteArray oldValueByteArray |
	keyByteArray := self key asByteArray.
	oldValueByteArray := oldValue asByteArray.
	super writeOn: aStream.
	aStream 
		nextPut: id size; 
		nextPutAll: id asByteArray;
		nextPutLengthEncodedInteger: keyByteArray size;
		nextPutAll: keyByteArray;
		nextPutLengthEncodedInteger: oldValueByteArray size;
		nextPutAll: oldValueByteArray
		
]
