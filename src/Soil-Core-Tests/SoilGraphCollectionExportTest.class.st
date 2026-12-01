Class {
	#name : #SoilGraphCollectionExportTest,
	#superclass : #TestCase,
	#instVars : [
		'soil',
		'targetSoil'
	],
	#category : #'Soil-Core-Tests-Visitor'
}

{ #category : #helpers }
SoilGraphCollectionExportTest >> exportCollectionSkipping: aBoolean [
	"the bytes of an export of the collection of the source, without the entries of its primary
	index when aBoolean says so"
	| exportTx bytes |
	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		| exporter |
		exporter := SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself.
		aBoolean ifTrue: [ exporter skipIndexes: { exportTx root primaryIndex } ].
		exporter
			stream: stream;
			export ].
	exportTx abort.
	^ bytes
]

{ #category : #helpers }
SoilGraphCollectionExportTest >> idsOf: aCollection [
	^ (aCollection collect: [ :each | each id ]) asArray
]

{ #category : #helpers }
SoilGraphCollectionExportTest >> importIntoTarget: bytes [
	"the collection of the stream becomes #copy of the root of a second database"
	| tx importTx importer |
	targetSoil := Soil createOnPath: self targetPath.
	tx := targetSoil newTransaction.
	tx root: SoilPersistentDictionary new.
	tx commit.
	importTx := targetSoil newTransaction.
	importer := SoilGraphImporter new
		transaction: importTx;
		stream: bytes readStream;
		yourself.
	importer import.
	importTx root at: #copy put: importer importedObjects first.
	importTx commit
]

{ #category : #helpers }
SoilGraphCollectionExportTest >> newSourceCollection [
	^ SoilIndexedCollection new
		primary: (SoilDerivedIndex uniqueSelector: #id keySize: 8);
		addIndex: (SoilDerivedIndex selector: #lastName);
		addIndex: (SoilDerivedIndex uniqueSelector: #firstName keySize: 16);
		yourself
]

{ #category : #accessing }
SoilGraphCollectionExportTest >> path [
	^ 'soil-tests'
]

{ #category : #helpers }
SoilGraphCollectionExportTest >> person: aRow [
	^ SoilPerson new id: aRow first; lastName: aRow second; firstName: aRow third; yourself
]

{ #category : #helpers }
SoilGraphCollectionExportTest >> rows [
	^ #( #( 'p01' 'Doe' 'John' ) #( 'p02' 'Doe' 'Jane' ) #( 'p03' 'Roe' 'Rick' )
		#( 'p04' 'Poe' 'Pat' ) #( 'p05' 'Doe' 'Dan' ) )
]

{ #category : #running }
SoilGraphCollectionExportTest >> setUp [
	super setUp.
	(Soil path: self targetPath) destroy.
	soil := Soil path: self path.
	soil
		destroy;
		initializeFilesystem
]

{ #category : #helpers }
SoilGraphCollectionExportTest >> sourcePrimaryId [
	| tx id |
	tx := soil newTransaction.
	id := tx root primaryIndex id.
	tx abort.
	^ id
]

{ #category : #helpers }
SoilGraphCollectionExportTest >> storeSourceCollection: aCollection with: someRows [
	| tx |
	tx := soil newTransaction.
	tx root: aCollection.
	someRows do: [ :each | tx root add: (self person: each) ].
	tx commit
]

{ #category : #accessing }
SoilGraphCollectionExportTest >> targetPath [
	^ self path , #target
]

{ #category : #running }
SoilGraphCollectionExportTest >> tearDown [
	super tearDown.
	soil ifNotNil: [ soil close ].
	targetSoil ifNotNil: [
		targetSoil
			close;
			destroy ]
]

{ #category : #tests }
SoilGraphCollectionExportTest >> testACollectionIsReadThroughThePrimaryAndEveryDerivedIndex [
	| tx copy query |
	self storeSourceCollection: self newSourceCollection with: self rows.
	self importIntoTarget: (self exportCollectionSkipping: false).

	tx := targetSoil newTransaction.
	copy := tx root at: #copy.
	self assert: (self idsOf: copy values) asSortedCollection asArray equals: #( 'p01' 'p02' 'p03' 'p04' 'p05' ).
	self assert: (copy at: 'p03') lastName equals: 'Roe'.
	query := copy query.
	query property: #lastName; equalTo: 'Doe'.
	"read through the index and not by a scan"
	self assert: query plan class equals: SoilIndexQuery.
	self assert: (self idsOf: query iterator upToEnd) equals: #( 'p01' 'p02' 'p05' ).
	query backwards.
	self assert: (self idsOf: query iterator upToEnd) equals: #( 'p05' 'p02' 'p01' ).
	query := copy query.
	query property: #firstName; equalTo: 'Pat'.
	self assert: query plan class equals: SoilIndexQuery.
	self assert: (self idsOf: query iterator upToEnd) equals: #( 'p04' ).
	self assert: ((copy indexFor: #firstName) query count) equals: 5.
	self assert: ((copy indexFor: #lastName) query count) equals: 5.
	tx abort
]

{ #category : #tests }
SoilGraphCollectionExportTest >> testACollectionWithoutDerivedIndexesIsExportedAndImported [
	| tx copy |
	self
		storeSourceCollection: (SoilIndexedCollection new
			primary: (SoilDerivedIndex uniqueSelector: #id keySize: 8);
			yourself)
		with: self rows.
	self importIntoTarget: (self exportCollectionSkipping: false).
	tx := targetSoil newTransaction.
	copy := tx root at: #copy.
	self assert: copy indexes isEmpty.
	self assert: (self idsOf: copy values) asSortedCollection asArray equals: #( 'p01' 'p02' 'p03' 'p04' 'p05' ).
	tx abort
]

{ #category : #tests }
SoilGraphCollectionExportTest >> testAddAfterTheImportMaintainsAllIndexes [
	| tx copy tx2 |
	self storeSourceCollection: self newSourceCollection with: self rows.
	self importIntoTarget: (self exportCollectionSkipping: false).
	tx := targetSoil newTransaction.
	copy := tx root at: #copy.
	copy add: (self person: #( 'p10' 'Doe' 'Dave' )).
	tx commit.
	tx2 := targetSoil newTransaction.
	copy := tx2 root at: #copy.
	self assert: (self idsOf: ((copy indexFor: #lastName) find: 'Doe')) equals: #( 'p01' 'p02' 'p05' 'p10' ).
	self assert: ((copy indexFor: #firstName) find: 'Dave') size equals: 1.
	tx2 abort
]

{ #category : #tests }
SoilGraphCollectionExportTest >> testAnExportWithoutElementsArrivesEmptyWithItsDefinitionsAndMaintainsAllIndexes [
	| tx copy tx2 |
	self storeSourceCollection: self newSourceCollection with: self rows.
	self importIntoTarget: (self exportCollectionSkipping: true).

	tx := targetSoil newTransaction.
	copy := tx root at: #copy.
	self assert: copy values isEmpty.
	self assert: (copy indexes collect: #selector) asArray equals: #( lastName firstName ).
	copy add: (self person: #( 'p10' 'Doe' 'Dave' )).
	copy add: (self person: #( 'p11' 'Roe' 'Ron' )).
	tx commit.

	tx2 := targetSoil newTransaction.
	copy := tx2 root at: #copy.
	self assert: copy values size equals: 2.
	self assert: (self idsOf: ((copy indexFor: #lastName) find: 'Doe')) equals: #( 'p10' ).
	self assert: (self idsOf: ((copy indexFor: #firstName) find: 'Ron')) equals: #( 'p11' ).
	"the unique index still refuses a double value"
	self should: [ copy add: (self person: #( 'p12' 'Zed' 'Ron' )) ] raise: SoilKeyAlreadyPresent.
	tx2 abort
]

{ #category : #tests }
SoilGraphCollectionExportTest >> testTheDefinitionsOfTheDerivedIndexesArriveWithTheCollection [
	| tx copy |
	self storeSourceCollection: self newSourceCollection with: self rows.
	self importIntoTarget: (self exportCollectionSkipping: false).
	tx := targetSoil newTransaction.
	copy := tx root at: #copy.
	self assert: (copy indexes collect: #selector) asArray equals: #( lastName firstName ).
	self assert: (copy indexes collect: #isUnique) asArray equals: #( false true ).
	self assert: copy primaryIndex selector equals: #id.
	self assert: copy primaryIndex isPrimary.
	self deny: copy indexes first isPrimary.
	"the imported collection has indexes of its own, not those of the source"
	self deny: copy primaryIndex id equals: (self sourcePrimaryId).
	tx abort
]

{ #category : #tests }
SoilGraphCollectionExportTest >> testTheImportedCollectionStaysRightAfterReopening [
	| tx copy |
	self storeSourceCollection: self newSourceCollection with: self rows.
	self importIntoTarget: (self exportCollectionSkipping: false).
	targetSoil close.
	targetSoil := Soil openOnPath: self targetPath.
	tx := targetSoil newTransaction.
	copy := tx root at: #copy.
	self assert: (self idsOf: ((copy indexFor: #lastName) find: 'Doe')) equals: #( 'p01' 'p02' 'p05' ).
	self assert: ((copy indexFor: #firstName) find: 'Jane') size equals: 1.
	tx abort
]
