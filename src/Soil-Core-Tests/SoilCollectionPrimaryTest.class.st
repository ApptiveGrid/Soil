Class {
	#name : #SoilCollectionPrimaryTest,
	#superclass : #TestCase,
	#instVars : [
		'soil',
		'targetSoil'
	],
	#category : #'Soil-Core-Tests-Index'
}

{ #category : #helpers }
SoilCollectionPrimaryTest >> collectionOn: aDictionary [
	^ SoilIndexedCollection new
		primary: aDictionary selector: #id;
		yourself
]

{ #category : #helpers }
SoilCollectionPrimaryTest >> dictionaryOfKeySize: anInteger [
	^ (SoilIndexedDictionary newWithBackend: SoilSkipList)
		keySize: anInteger;
		maxLevel: 16;
		yourself
]

{ #category : #helpers }
SoilCollectionPrimaryTest >> idsOf: aCollection [
	^ (aCollection collect: [ :each | each id ]) asArray
]

{ #category : #accessing }
SoilCollectionPrimaryTest >> path [
	^ 'soil-tests'
]

{ #category : #helpers }
SoilCollectionPrimaryTest >> person: anId last: aLastName [
	^ SoilPerson new id: anId; lastName: aLastName; firstName: 'F' , anId printString; yourself
]

{ #category : #running }
SoilCollectionPrimaryTest >> setUp [
	super setUp.
	(Soil path: self targetPath) destroy.
	soil := Soil path: self path.
	soil
		destroy;
		initializeFilesystem
]

{ #category : #helpers }
SoilCollectionPrimaryTest >> snowflakes [
	"integers of the size an id of ApptiveGrid has, a few hundred billions"
	^ #( 1117294839045 1117294839046 1117294839101 1117294900000 )
]

{ #category : #accessing }
SoilCollectionPrimaryTest >> targetPath [
	^ self path , #target
]

{ #category : #running }
SoilCollectionPrimaryTest >> tearDown [
	super tearDown.
	soil ifNotNil: [ soil close ].
	targetSoil ifNotNil: [
		targetSoil
			close;
			destroy ]
]

{ #category : #tests }
SoilCollectionPrimaryTest >> testACollectionWithoutDerivedIndexesGoesThroughTheDictionaryExportAndImport [
	"the primary is a SoilSkipListDictionary, which the graph export knows"
	| tx exportTx bytes importTx importer tx2 copy |
	tx := soil newTransaction.
	tx root: (self collectionOn: SoilSkipListDictionary new).
	tx root primaryIndex keySize: 8; maxLevel: 16.
	self snowflakes do: [ :each | tx root add: (self person: each last: 'Doe') ].
	tx commit.
	exportTx := soil newTransaction.
	bytes := ByteArray streamContents: [ :stream |
		(SoilGraphExporter new
			transaction: exportTx;
			addObject: exportTx root;
			yourself)
				stream: stream;
				export ].
	exportTx abort.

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
	importTx commit.

	tx2 := targetSoil newTransaction.
	copy := tx2 root at: #copy.
	self assert: (self idsOf: copy values) equals: self snowflakes.
	self assert: copy primarySelector equals: #id.
	copy add: (self person: 1117294900002 last: 'Roe').
	self assert: copy values size equals: 5.
	tx2 abort
]

{ #category : #tests }
SoilCollectionPrimaryTest >> testAPrimaryKeyThatCannotBeTakenIsAnErrorBeforeAnythingIsWritten [
	| tx |
	tx := soil newTransaction.
	tx root: (self collectionOn: (self dictionaryOfKeySize: 8)).
	tx root addIndex: (SoilDerivedIndex selector: #lastName).
	self should: [ tx root add: (self person: nil last: 'Doe') ] raise: SoilUnsupportedError.
	self should: [ tx root add: (self person: -1 last: 'Doe') ] raise: SoilUnsupportedError.
	self should: [ tx root add: (self person: 'a string longer than eight' last: 'Doe') ] raise: SoilUnsupportedError.
	self assert: tx root values isEmpty.
	self assert: ((tx root indexFor: #lastName) find: 'Doe') isEmpty.
	tx abort
]

{ #category : #tests }
SoilCollectionPrimaryTest >> testATakenPrimaryKeyIsRefused [
	| tx error |
	tx := soil newTransaction.
	tx root: (self collectionOn: (self dictionaryOfKeySize: 8)).
	tx root add: (self person: 5 last: 'Doe').
	error := [ tx root add: (self person: 5 last: 'Roe'). nil ] on: SoilKeyAlreadyPresent do: [ :e | e ].
	self assert: error notNil.
	self assert: error indexSelector equals: #id.
	self assert: error value equals: 5.
	self assert: tx root values size equals: 1.
	tx abort
]

{ #category : #tests }
SoilCollectionPrimaryTest >> testAnIntegerPrimaryKeyOfWidthEightHoldsTheElementsInNumericOrder [
	| tx tx2 |
	tx := soil newTransaction.
	tx root: (self collectionOn: (self dictionaryOfKeySize: 8)).
	tx root addIndex: (SoilDerivedIndex selector: #lastName).
	#( 3 0 2 1 ) do: [ :each |
		tx root add: (self person: (self snowflakes at: each + 1) last: 'Doe') ].
	tx commit.

	tx2 := soil newTransaction.
	self assert: (self idsOf: tx2 root values) equals: self snowflakes.
	self assert: (tx2 root at: (self snowflakes at: 3)) lastName equals: 'Doe'.
	self assert: (self idsOf: ((tx2 root indexFor: #lastName) find: 'Doe')) equals: self snowflakes.
	self assert: (self idsOf: (tx2 root query property: #id; equalTo: (self snowflakes at: 2); yourself) iterator upToEnd)
		equals: { self snowflakes at: 2 }.
	tx2 abort
]

{ #category : #tests }
SoilCollectionPrimaryTest >> testAnUpdatedPrimaryKeyMovesTheElementInAllIndexes [
	| tx tx2 person |
	tx := soil newTransaction.
	tx root: (self collectionOn: (self dictionaryOfKeySize: 8)).
	tx root addIndex: (SoilDerivedIndex selector: #lastName).
	self snowflakes do: [ :each | tx root add: (self person: each last: 'Doe') ].
	tx commit.

	tx2 := soil newTransaction.
	person := tx2 root at: self snowflakes first.
	person id: 1117294900001.
	tx2 root update: person.
	self assert: (tx2 root at: 1117294900001 ifAbsent: [ nil ]) notNil.
	self assert: (tx2 root at: self snowflakes first ifAbsent: [ nil ]) isNil.
	tx2 commit.
	tx := soil newTransaction.
	self assert: (self idsOf: tx root values) equals: { 1117294839046. 1117294839101. 1117294900000. 1117294900001 }.
	self assert: (self idsOf: ((tx root indexFor: #lastName) find: 'Doe')) equals: { 1117294839046. 1117294839101. 1117294900000. 1117294900001 }.
	tx abort
]

{ #category : #tests }
SoilCollectionPrimaryTest >> testStringKeysOrderAsInADictionaryDoes [
	"a string shorter than the key size is packed as a number, so the shorter one comes first, and of two of one length the bytes decide"
	| tx |
	tx := soil newTransaction.
	tx root: (self collectionOn: (self dictionaryOfKeySize: 8)).
	#( 'p10' 'p9' 'p100' 'p2' ) do: [ :each | tx root add: (self person: each last: 'Doe') ].
	self assert: (self idsOf: tx root values) equals: #( 'p2' 'p9' 'p10' 'p100' ).
	"the derived index orders equal attributes the same way"
	tx root addIndex: (SoilDerivedIndex selector: #lastName).
	self assert: (self idsOf: ((tx root indexFor: #lastName) find: 'Doe')) equals: #( 'p2' 'p9' 'p10' 'p100' ).
	tx abort
]

{ #category : #tests }
SoilCollectionPrimaryTest >> testTheDerivedKeysCarryThePrimaryKeyAsBytes [
	| tx key |
	tx := soil newTransaction.
	tx root: (self collectionOn: (self dictionaryOfKeySize: 8)).
	tx root addIndex: (SoilDerivedIndex selector: #lastName).
	key := (tx root indexFor: #lastName) layout keyFor: 'Doe' primaryKey: (tx root primaryKeyBytesForValue: 258).
	self assert: key size equals: 16.
	self assert: (key last: 8) equals: #[0 0 0 0 0 0 1 2].
	tx abort
]

{ #category : #tests }
SoilCollectionPrimaryTest >> testThePrimaryAnswersAsADictionaryDoes [
	| tx tx2 primary |
	tx := soil newTransaction.
	tx root: (self collectionOn: (self dictionaryOfKeySize: 8)).
	self snowflakes do: [ :each | tx root add: (self person: each last: 'Doe') ].
	tx commit.

	tx2 := soil newTransaction.
	primary := tx2 root primaryIndex.
	self assert: primary size equals: 4.
	self assert: primary first id equals: self snowflakes first.
	self assert: primary last id equals: self snowflakes last.
	self assert: (self idsOf: (primary first: 2)) equals: (self snowflakes first: 2).
	self assert: (primary atIndex: 3) id equals: (self snowflakes at: 3).
	tx2 abort
]

{ #category : #tests }
SoilCollectionPrimaryTest >> testThePrimaryOfTheCollectionIsADictionary [
	| tx |
	tx := soil newTransaction.
	tx root: (self collectionOn: (self dictionaryOfKeySize: 8)).
	self assert: (tx root primaryIndex isKindOf: SoilIndexedDictionary).
	self assert: tx root primarySelector equals: #id.
	self assert: tx root primaryKeySize equals: 8.
	self should: [ tx root primary: (self dictionaryOfKeySize: 8) selector: #other ] raise: SoilUnsupportedError.
	tx abort
]
