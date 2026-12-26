Class {
	#name : #SoilGraphCollectionExportTest,
	#superclass : #TestCase,
	#instVars : [
		'soil',
		'targetSoil',
		'unknownClass'
	],
	#category : #'Soil-Core-Tests-Visitor'
}

{ #category : #helpers }
SoilGraphCollectionExportTest >> exportCollectionSkipping: aBoolean [
	"the bytes of an export of the collection of the source, without the entries of its index when
	aBoolean says so"
	| exportTx bytes |
	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		| exporter |
		exporter := SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself.
		aBoolean ifTrue: [ exporter skipIndexes: { exportTx root index } ].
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
	^ self newSourceCollectionOf: SoilIndexedCollection on: self stringKeyDictionary
]

{ #category : #helpers }
SoilGraphCollectionExportTest >> newSourceCollectionOf: aClass on: aDictionary [
	^ aClass new
		index: aDictionary selector: #id;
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

{ #category : #helpers }
SoilGraphCollectionExportTest >> rowsWithIntegerIds [
	^ #( #( 1117294839045 'Doe' 'John' ) #( 1117294839046 'Doe' 'Jane' ) #( 1117294839101 'Roe' 'Rick' )
		#( 1117294900000 'Poe' 'Pat' ) #( 1117294900001 'Doe' 'Dan' ) )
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
SoilGraphCollectionExportTest >> skipListDictionary [
	"the index of the entities of a grid: a SoilSkipListDictionary of key size 8"
	^ SoilSkipListDictionary new
		keySize: 8;
		maxLevel: 16;
		yourself
]

{ #category : #helpers }
SoilGraphCollectionExportTest >> storeSourceCollection: aCollection with: someRows [
	| tx |
	tx := soil newTransaction.
	tx root: aCollection.
	someRows do: [ :each | tx root add: (self person: each) ].
	tx commit
]

{ #category : #helpers }
SoilGraphCollectionExportTest >> stringKeyDictionary [
	^ (SoilIndexedDictionary newWithBackend: SoilSkipList)
		keySize: 8;
		maxLevel: 16;
		yourself
]

{ #category : #accessing }
SoilGraphCollectionExportTest >> targetPath [
	^ self path , #target
]

{ #category : #running }
SoilGraphCollectionExportTest >> tearDown [
	super tearDown.
	soil ifNotNil: [ soil close ].
	unknownClass ifNotNil: [ unknownClass isObsolete ifFalse: [ unknownClass removeFromSystem ] ].
	targetSoil ifNotNil: [
		targetSoil
			close;
			destroy ]
]

{ #category : #tests }
SoilGraphCollectionExportTest >> testAClassThisImageDoesNotKnowThatIsNoCollectionDoesNotStopTheImport [
	"next to a collection that is known, an object of a class that is not here runs through, and the derived
	indexes of the collection are built"
	| tx thingId exportTx bytes importTx importer tx2 copy |
	unknownClass := (Object << #SoilTestUnknownThing
		layout: FixedLayout;
		slots: {};
		package: 'Soil-Core-Tests-Index') install.
	tx := soil newTransaction.
	tx root: self newSourceCollection.
	self rows do: [ :each | tx root add: (self person: each) ].
	"the object id is set when the transaction commits"
	thingId := tx makeRoot: unknownClass new.
	tx commit.
	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			addObjectId: thingId;
			yourself)
				stream: stream;
				export ].
	exportTx abort.
	soil close.
	soil := Soil path: self path.
	unknownClass removeFromSystem.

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
	"the object of the class that is not here cannot be read, only the collection is asked for"
	importTx root at: #copy put: (importTx objectWithId: importer importedOids first).
	importTx commit.
	tx2 := targetSoil newTransaction.
	copy := tx2 root at: #copy.
	self assert: (self idsOf: ((copy indexFor: #lastName) find: 'Doe')) equals: #( 'p01' 'p02' 'p05' ).
	self assert: ((copy indexFor: #firstName) query count) equals: 5.
	tx2 abort
]

{ #category : #tests }
SoilGraphCollectionExportTest >> testAClassThisImageDoesNotKnowWithDerivedIndexesIsSaidNotLeftEmpty [
	"the collection of a class that is not here cannot be told from another object, and its derived indexes
	would stay empty. The import says how many it could not build instead"
	| bytes message |
	unknownClass := (SoilIndexedCollection << #SoilTestUnknownCollection
		layout: FixedLayout;
		slots: {};
		package: 'Soil-Core-Tests-Index') install.
	self
		storeSourceCollection: (self newSourceCollectionOf: unknownClass on: self stringKeyDictionary)
		with: self rows.
	bytes := self exportCollectionSkipping: false.
	soil close.
	soil := Soil path: self path.
	unknownClass removeFromSystem.
	message := [ self importIntoTarget: bytes. nil ]
		on: SoilUnsupportedError
		do: [ :error | error messageText ].
	self assert: message notNil.
	self assert: (message includesSubstring: 'the export holds 2 derived indexes').
	self assert: (message includesSubstring: 'only 0 of them')
]

{ #category : #tests }
SoilGraphCollectionExportTest >> testACollectionIsReadThroughItsIndexAndEveryDerivedIndex [
	| tx copy query |
	self storeSourceCollection: self newSourceCollection with: self rows.
	self importIntoTarget: (self exportCollectionSkipping: false).

	tx := targetSoil newTransaction.
	copy := tx root at: #copy.
	self assert: (self idsOf: copy values) equals: #( 'p01' 'p02' 'p03' 'p04' 'p05' ).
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
SoilGraphCollectionExportTest >> testACollectionOnASkipListDictionaryWithIntegerKeysTravels [
	"the way AGEntitiesCollection holds its entities"
	| tx copy |
	self
		storeSourceCollection: (self newSourceCollectionOf: SoilIndexedCollection on: self skipListDictionary)
		with: self rowsWithIntegerIds.
	self importIntoTarget: (self exportCollectionSkipping: false).
	tx := targetSoil newTransaction.
	copy := tx root at: #copy.
	self assert: (self idsOf: copy values) equals: (self rowsWithIntegerIds collect: #first).
	self
		assert: (self idsOf: ((copy indexFor: #lastName) find: 'Doe'))
		equals: { 1117294839045. 1117294839046. 1117294900001 }.
	self assert: (copy at: 1117294839101) lastName equals: 'Roe'.
	copy add: (self person: #( 1117294900002 'Zed' 'Zoe' )).
	self assert: copy values size equals: 6.
	tx abort
]

{ #category : #tests }
SoilGraphCollectionExportTest >> testACollectionWithoutDerivedIndexesTravelsAsADictionaryDoes [
	| tx copy |
	self
		storeSourceCollection: (SoilIndexedCollection new
			index: self stringKeyDictionary selector: #id;
			yourself)
		with: self rows.
	self importIntoTarget: (self exportCollectionSkipping: false).
	tx := targetSoil newTransaction.
	copy := tx root at: #copy.
	self assert: copy derivedIndexes isEmpty.
	self assert: (self idsOf: copy values) equals: #( 'p01' 'p02' 'p03' 'p04' 'p05' ).
	tx abort
]

{ #category : #tests }
SoilGraphCollectionExportTest >> testADictionaryOnABTreeTravelsWithItsDerivedIndexes [
	| tx copy dictionary |
	dictionary := (SoilIndexedDictionary newWithBackend: SoilBTree)
		keySize: self stringKeyDictionary index keySize;
		yourself.
	self
		storeSourceCollection: (self newSourceCollectionOf: SoilIndexedCollection on: dictionary)
		with: self rows.
	self importIntoTarget: (self exportCollectionSkipping: false).
	tx := targetSoil newTransaction.
	copy := tx root at: #copy.
	self assert: copy index index isBTree.
	self assert: (self idsOf: copy values) equals: #( 'p01' 'p02' 'p03' 'p04' 'p05' ).
	self assert: (self idsOf: ((copy indexFor: #lastName) find: 'Doe')) equals: #( 'p01' 'p02' 'p05' ).
	self assert: ((copy indexFor: #firstName) query count) equals: 5.
	tx abort
]

{ #category : #tests }
SoilGraphCollectionExportTest >> testAnExportWithoutElementsArrivesEmptyWithItsDefinitionsAndMaintainsAllIndexes [
	| tx copy tx2 |
	self storeSourceCollection: self newSourceCollection with: self rows.
	self importIntoTarget: (self exportCollectionSkipping: true).

	tx := targetSoil newTransaction.
	copy := tx root at: #copy.
	self assert: copy values isEmpty.
	self assert: (copy derivedIndexes collect: #selector) asArray equals: #( lastName firstName ).
	self assert: (copy derivedIndexes collect: #isUnique) asArray equals: #( false true ).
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
SoilGraphCollectionExportTest >> testAnInstanceOfASubclassHasItsDerivedIndexesBuilt [
	| tx copy |
	self
		storeSourceCollection: (self newSourceCollectionOf: SoilTestIndexedCollection on: self stringKeyDictionary)
		with: self rows.
	self importIntoTarget: (self exportCollectionSkipping: false).
	tx := targetSoil newTransaction.
	copy := tx root at: #copy.
	self assert: copy theNonSoilProxy class equals: SoilTestIndexedCollection.
	self assert: (self idsOf: ((copy indexFor: #lastName) find: 'Doe')) equals: #( 'p01' 'p02' 'p05' ).
	self assert: ((copy indexFor: #firstName) query count) equals: 5.
	tx abort
]

{ #category : #tests }
SoilGraphCollectionExportTest >> testTheDefinitionsOfTheDerivedIndexesArriveWithTheCollection [
	| tx copy sourceId |
	self storeSourceCollection: self newSourceCollection with: self rows.
	tx := soil newTransaction.
	sourceId := tx root index id.
	tx abort.
	self importIntoTarget: (self exportCollectionSkipping: false).
	tx := targetSoil newTransaction.
	copy := tx root at: #copy.
	self assert: (copy derivedIndexes collect: #selector) asArray equals: #( lastName firstName ).
	self assert: (copy derivedIndexes collect: #isUnique) asArray equals: #( false true ).
	self assert: copy indexSelector equals: #id.
	"the imported collection has indexes of its own, not those of the source"
	self deny: copy index id equals: sourceId.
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
