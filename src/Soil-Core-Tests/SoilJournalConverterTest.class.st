Class {
	#name : #SoilJournalConverterTest,
	#superclass : #TestCase,
	#instVars : [
		'soil'
	],
	#category : #'Soil-Core-Tests-Journal'
}

{ #category : #helpers }
SoilJournalConverterTest >> commitRoots: anInteger [
	"one transaction for each root, the last one stays"
	1 to: anInteger do: [ :each |
		soil newTransaction
			root: 'root ' , each printString;
			commit ]
]

{ #category : #helpers }
SoilJournalConverterTest >> convert [
	SoilJournalConverter new
		soil: soil;
		convert
]

{ #category : #helpers }
SoilJournalConverterTest >> importedTransactionIds [
	^ soil journal fragmentFiles
		inject: OrderedCollection new
		into: [ :ids :fragmentFile |
			fragmentFile openReadOnly.
			[ ids addAll: (fragmentFile transactionJournals collect: [ :each | each index ]) ]
				ensure: [ fragmentFile close ].
			ids ]
]

{ #category : #helpers }
SoilJournalConverterTest >> oldJournalFiles [
	^ (self path / #journal) allChildrenMatching: '*.journal'
]

{ #category : #accessing }
SoilJournalConverterTest >> path [
	^ 'soil-tests' asFileReference
]

{ #category : #helpers }
SoilJournalConverterTest >> reopen [
	soil close.
	soil := (Soil path: self path) open
]

{ #category : #helpers }
SoilJournalConverterTest >> rewriteJournalInTheOldLayout [
	"before fragment files, each transaction journal had a file of its own, named by
	its index and holding its entries. The database is closed, its journal written
	that way, and opened again"
	| transactionJournals journalDirectory |
	transactionJournals := soil journal fragmentFiles flatCollect: [ :fragmentFile |
		fragmentFile openReadOnly.
		[ fragmentFile transactionJournals ] ensure: [ fragmentFile close ] ].
	soil close.
	journalDirectory := self path / #journal.
	journalDirectory children do: [ :each | each delete ].
	transactionJournals do: [ :each |
		(journalDirectory / (each index printString , '.journal'))
			binaryWriteStreamDo: [ :stream |
				each entries do: [ :entry | entry writeOn: stream ] ] ].
	soil := (Soil path: self path) open
]

{ #category : #running }
SoilJournalConverterTest >> setUp [
	super setUp.
	soil := Soil path: self path.
	soil
		destroy;
		initializeFilesystem
]

{ #category : #running }
SoilJournalConverterTest >> tearDown [
	super tearDown.
	soil ifNotNil: [
		soil close ]
]

{ #category : #tests }
SoilJournalConverterTest >> testAConvertedDatabaseOpensAndCommits [
	| tx |
	self commitRoots: 3.
	self rewriteJournalInTheOldLayout.
	self convert.
	self reopen.
	tx := soil newTransaction.
	[ self assert: tx root equals: 'root 3' ] ensure: [ tx abort ].
	soil newTransaction
		root: 'root 4';
		commit.
	self reopen.
	self assert: self importedTransactionIds asArray equals: (1 to: 4) asArray.
	tx := soil newTransaction.
	[ self assert: tx root equals: 'root 4' ] ensure: [ tx abort ]
]

{ #category : #tests }
SoilJournalConverterTest >> testTheOldJournalFilesAreRemoved [
	self commitRoots: 3.
	self rewriteJournalInTheOldLayout.
	self convert.
	self assertEmpty: self oldJournalFiles.
	self denyEmpty: soil journal fragmentFiles
]

{ #category : #tests }
SoilJournalConverterTest >> testTheTransactionsAreImportedInTheOrderOfTheirNumbers [
	"with more than nine files, the order of their names is not that of their numbers:
	10.journal comes before 2.journal"
	self commitRoots: 12.
	self rewriteJournalInTheOldLayout.
	self assert: self oldJournalFiles size equals: 12.
	self convert.
	self assert: self importedTransactionIds asArray equals: (1 to: 12) asArray
]
