Class {
	#name : #SoilObjectVisitorTest,
	#superclass : #TestCase,
	#instVars : [
		'soil'
	],
	#category : #'Soil-Core-Tests-Visitor'
}

{ #category : #helpers }
SoilObjectVisitorTest >> commitGraph [
	"a root holding an embedded object, which refers to a second cluster root with an
	embedded object of its own"
	| tx graph |
	tx := soil newTransaction.
	graph := SoilTestGraphRoot new
		nested: (SoilTestNestedObject new
			label: 'nested under root';
			reference: (SoilTestClusterRoot new
				nested: (SoilTestNestedObject new label: 'nested under cluster'));
			yourself);
		yourself.
	tx makeRoot: graph nested reference.
	tx root: graph.
	tx commit
]

{ #category : #accessing }
SoilObjectVisitorTest >> path [
	^ 'soil-tests' asFileReference
]

{ #category : #running }
SoilObjectVisitorTest >> setUp [
	super setUp.
	soil := Soil path: self path.
	soil
		destroy;
		initializeFilesystem
]

{ #category : #running }
SoilObjectVisitorTest >> tearDown [
	super tearDown.
	soil ifNotNil: [
		soil close ]
]

{ #category : #tests }
SoilObjectVisitorTest >> testEveryClusterIsMaterializedAndProcessed [
	"each cluster comes to #processObject: once, as the object it holds. What is embedded
	in a cluster comes with it, not on its own"
	| visitor roots clusters |
	self commitGraph.
	visitor := SoilTestObjectCollectingVisitor new
		soil: soil;
		yourself.
	visitor visitWithTransaction: soil.
	roots := visitor objectsOfClass: SoilTestGraphRoot.
	self assert: roots size equals: 1.
	self assert: roots first nested label equals: 'nested under root'.
	clusters := visitor objectsOfClass: SoilTestClusterRoot.
	self assert: clusters size equals: 1.
	self assert: clusters first nested label equals: 'nested under cluster'.
	self assertEmpty: (visitor objectsOfClass: SoilTestNestedObject)
]

{ #category : #tests }
SoilObjectVisitorTest >> testObjectsAreReadAtTheVersionOfTheTransaction [
	"the objects are materialized in the transaction of the visitor: a commit after it
	started is not seen"
	| tx reader writer visitor roots latest |
	tx := soil newTransaction.
	tx root: (SoilTestGraphRoot new nested: 'before'; yourself).
	tx commit.
	reader := soil newTransaction.
	writer := soil newTransaction.
	writer root nested: 'after'.
	writer markDirty: writer root.
	writer commit.
	latest := soil newTransaction.
	[ self assert: latest root nested equals: 'after' ] ensure: [ latest abort ].
	visitor := SoilTestObjectCollectingVisitor new
		soil: soil;
		transaction: reader;
		yourself.
	[ visitor visit: soil ] ensure: [ reader abort ].
	roots := visitor objectsOfClass: SoilTestGraphRoot.
	self assert: roots size equals: 1.
	self assert: roots first nested equals: 'before'
]

{ #category : #tests }
SoilObjectVisitorTest >> testTheJournalIsNotRead [
	"an object visitor is about the objects: it leaves the journal of the database alone,
	which a SoilVisitor reads"
	| visitor |
	self commitGraph.
	self denyEmpty: soil journal fragmentFiles.
	visitor := SoilTestObjectCollectingVisitor new
		soil: soil;
		yourself.
	visitor visitWithTransaction: soil.
	self assert: visitor visitedTransactionJournals equals: 0
]

{ #category : #tests }
SoilObjectVisitorTest >> testWithoutASubclassNothingIsDone [
	"#processObject: is for a subclass to fill in: on its own, the visitor walks the
	database and does nothing with what it finds"
	| visitor |
	self commitGraph.
	visitor := SoilObjectVisitor new
		soil: soil;
		yourself.
	visitor visitWithTransaction: soil.
	self assert: (visitor seen includes: SoilObjectId root)
]
