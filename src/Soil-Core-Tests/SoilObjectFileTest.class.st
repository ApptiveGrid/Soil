Class {
	#name : #SoilObjectFileTest,
	#superclass : #TestCase,
	#category : #'Soil-Core-Tests-Files'
}

{ #category : #asserting }
SoilObjectFileTest >> assertSmallReadBufferIn: aSoil [
	| segment |
	segment := aSoil objectRepository segmentAt: 1.
	{ segment instVarNamed: #indexFile. segment instVarNamed: #objectFile } do: [ :file | | readStream |
		readStream := (file stream instVarNamed: #fileStream) instVarNamed: #readStream.
		self assert: (readStream instVarNamed: #buffer) size equals: file readBufferSize ]
]

{ #category : #'instance creation' }
SoilObjectFileTest >> streamContents: aBlock [ 
	| stream |
	stream := ReadWriteStream on: ByteArray new.
	aBlock value: stream.
	^ stream contents.

]

{ #category : #tests }
SoilObjectFileTest >> testInitializeOnStream [
	| index bytes prefix |
	bytes := ByteArray streamContents: [ :stream |
		index := SoilObjectFile new stream: stream.
		index initializeFilesystem ].
	self assert: bytes size equals: index headerSize.
	prefix := bytes copyFrom: 1 to: index prefix size.
	self assert: prefix equals: 'SOIL|OBJECT ' asByteArray
]

{ #category : #tests }
SoilObjectFileTest >> testReadBufferIsSmallAfterCreatingAndOpening [
	"creating a database and opening it get the stream in different ways"
	| soil |
	soil := (Soil path: 'soil-tests') destroy; initializeFilesystem; yourself.
	[
	self assertSmallReadBufferIn: soil.
	soil close.
	soil open.
	self assertSmallReadBufferIn: soil ] ensure: [ soil close; destroy ]
]

{ #category : #tests }
SoilObjectFileTest >> testReadRecordsAroundTheReadBufferSize [
	"a record can end before, at and after the end of the read buffer, or be many times longer"
	| soil strings size |
	size := SoilObjectFile new readBufferSize.
	strings := ((size - 60 to: size + 60) , { size * 2. size * 20 }) collect: [ :each |
		String new: each withAll: $a ].
	soil := (Soil path: 'soil-tests') destroy; initializeFilesystem; yourself.
	[
	| tx ids |
	tx := soil newTransaction.
	tx root: OrderedCollection new.
	strings do: [ :each | | holder |
		holder := Array with: each.
		tx makeRoot: holder.
		tx root add: holder ].
	ids := tx root collect: [ :each | tx objectIdOf: each ].
	tx commit.
	soil close.
	soil open.
	tx := soil newReadOnlyTransaction.
	ids with: strings do: [ :id :string |
		self assert: (tx objectWithId: id) first equals: string ].
	tx abort ] ensure: [ soil close; destroy ]
]

{ #category : #tests }
SoilObjectFileTest >> testWriteAndReadFirstObject [
	| index bytes newIndex n2 |
	bytes := self streamContents: [ :stream |
		index := SoilObjectIndexFile new stream: stream.
		index initializeFilesystem ].
	newIndex := SoilObjectIndexFile new 
		stream: (ReadWriteStream with: bytes);
		readHeader.
	newIndex lastObjectIndex: 2.
	newIndex at: 1 putPosition: 1000.
	n2 := SoilObjectIndexFile new 
		stream: (ReadWriteStream with: bytes);
		readHeader.
	self assert: n2 lastObjectIndex equals: 2
]
