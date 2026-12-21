Class {
	#name : #SoilBTreePageTest,
	#superclass : #TestCase,
	#category : #'Soil-Core-Tests-Index'
}

{ #category : #helper }
SoilBTreePageTest >> readPageFrom: aStream [ 
	| page |
	page := (SoilIndexPage readPageClassFrom: aStream) new.
	page 
		pageSize: 4096;
		keySize: 8;
		valueSize: 8.
	^ page readFrom: aStream
]

{ #category : #tests }
SoilBTreePageTest >> testCreation [ 
	| page |
	page := SoilBTreeDataPage new 
		offset: 1;
		pageSize: 4096;
		keySize: 16;
		valueSize: 8.
	self assert: page hasRoom
]

{ #category : #tests }
SoilBTreePageTest >> testCreationIndex [
	| page |
	page := SoilBTreeIndexPage new 
		offset: 1;
		pageSize: 4096;
		keySize: 16.
	self assert: page hasRoom
]

{ #category : #tests }
SoilBTreePageTest >> testDataPageSizeOfHeader [
	| page bytes |
	page := SoilBTreeDataPage new 
		keySize: 8;
		valueSize: 8;
		offset: 1;
		pageSize: 4096.
	bytes := ByteArray streamContents: [ :stream |
		page writeHeaderOn: stream ].
	self assert: bytes size equals: page headerSize 
]

{ #category : #tests }
SoilBTreePageTest >> testFindKey [
	"answer the item with the largest key that is not after the key we look for, for all
	page sizes: even, odd and just one item"
	1 to: 9 do: [ :size | | page items |
		items := (1 to: size) collect: [ :i | i * 10 -> i ].
		page := SoilBTreeIndexPage new.
		page setItems: items asOrderedCollection.
		0 to: size + 1 * 10 do: [ :key | | expected |
			expected := items reversed detect: [ :each | each key <= key ] ifNone: [ nil ].
			self assert: (page findKey: key) identicalTo: expected ] ]
]

{ #category : #tests }
SoilBTreePageTest >> testFindKeyEmptyPage [
	self assert: (SoilBTreeIndexPage new findKey: 1) isNil
]

{ #category : #tests }
SoilBTreePageTest >> testHeaderPageSizeOfHeader [
	| page bytes |
	page := SoilBTreeHeaderPage new 
		keySize: 8;
		valueSize: 8;
		offset: 1;
		pageSize: 4096;
		lastPageOffset: 2.
	bytes := ByteArray streamContents: [ :stream |
		page writeHeaderOn: stream ].
	self assert: bytes size equals: page headerSize 
]

{ #category : #tests }
SoilBTreePageTest >> testIndexPageSizeOfHeader [
	| page bytes |
	page := SoilBTreeIndexPage new 
		keySize: 8;
		valueSize: 8;
		offset: 1;
		pageSize: 4096.
	bytes := ByteArray streamContents: [ :stream |
		page writeHeaderOn: stream ].
	self assert: bytes size equals: page headerSize 
]

{ #category : #tests }
SoilBTreePageTest >> testRootIndexPageSizeOfHeader [
	| page bytes |
	page := SoilBTreeRootPage new 
		keySize: 8;
		valueSize: 8;
		offset: 1;
		pageSize: 4096.
	bytes := ByteArray streamContents: [ :stream |
		page writeHeaderOn: stream ].
	self assert: bytes size equals: page headerSize 
]

{ #category : #tests }
SoilBTreePageTest >> testWriteAndRead [
	| page bytes readPage |
	page := SoilBTreeDataPage new 
		offset: 1;
		valueSize: 8;
		keySize: 8.
		
	self assert: page needsWrite.
	bytes := ByteArray streamContents: [ :stream |
		page writeOn: stream ].
	self deny: page needsWrite.
	readPage := self readPageFrom: bytes readStream.
	self assert: readPage next equals: page next.
	self assert: readPage valueSize equals: page valueSize.
	self assert: readPage keySize equals: page keySize.
	
	self deny: readPage needsWrite 
]

{ #category : #tests }
SoilBTreePageTest >> testWriteAndReadIndex [
	| page bytes readPage |
	page := SoilBTreeIndexPage new 
		offset: 1;
		keySize: 8.
	self assert: page needsWrite.
	bytes := ByteArray streamContents: [ :stream |
		page writeOn: stream ].
	self deny: page needsWrite.
	readPage := self readPageFrom: bytes readStream.
	self deny: readPage needsWrite
]

{ #category : #tests }
SoilBTreePageTest >> testWriteAndReadPageCode [
	| page bytes readPage |
	page := SoilBTreeDataPage new 
		offset: 1;
		valueSize: 8;
		keySize: 8.
		
	self assert: page needsWrite.
	bytes := ByteArray streamContents: [ :stream |
		page writeOn: stream ].
	self deny: page needsWrite.
	readPage := self readPageFrom: bytes readStream.
	self assert: readPage next equals: page next.
	self assert: readPage valueSize equals: page valueSize.
	self assert: readPage keySize equals: page keySize.
	
	self deny: readPage needsWrite 
]
