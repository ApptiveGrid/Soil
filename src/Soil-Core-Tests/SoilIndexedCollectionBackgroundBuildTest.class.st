"
Tests for the build of a derived index in the background, SoilIndexedCollection>>#addIndexInBackground: and
#buildNextPortionOf:size:. The writers keep the index up to date from the commit that adds it, the portions fill
in what was there before, and the checks of the commits make the two meet without a gap: SoilIndexPortionCheck for a portion,
SoilIndexKeyMissingCheck for a writer that did not find the key it wanted to take out. At the end the index is the one
that #addIndex: builds at once from the same elements.
"
Class {
	#name : #SoilIndexedCollectionBackgroundBuildTest,
	#superclass : #TestCase,
	#instVars : [
		'soil'
	],
	#category : #'Soil-Core-Tests-Index'
}

{ #category : #helpers }
SoilIndexedCollectionBackgroundBuildTest >> assertCompleteIndexOn: aSelector isTheSynchronousBuildOf: aBlock [
	"the entries of the index in the database are those that #addIndex: builds from the elements, aBlock answers
	a new index on the same property"
	| tx built synchronous |
	tx := soil newTransaction.
	self deny: (tx root indexFor: aSelector) isBuilding.
	built := self hitsOf: (tx root indexFor: aSelector) query.
	tx root removeIndex: (tx root indexFor: aSelector).
	tx root addIndex: aBlock value.
	synchronous := self hitsOf: (tx root indexFor: aSelector) query.
	tx abort.
	self assert: built equals: synchronous.
	self assert: built isEmpty not
]

{ #category : #helpers }
SoilIndexedCollectionBackgroundBuildTest >> buildItemsStartedWith: someRows [
	"a collection of tagged items, rows are { id. tags }, and a multi key index on the tags that is added in the
	background, it is building"
	| tx |
	tx := soil newTransaction.
	tx root: (SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		yourself).
	someRows do: [ :each | tx root add: (SoilTaggedItem id: each first tags: each second) ].
	tx commit.
	tx := soil newTransaction.
	tx root addIndexInBackground: (SoilDerivedIndex multiKeySelector: #tags keySize: 24).
	tx commit
]

{ #category : #helpers }
SoilIndexedCollectionBackgroundBuildTest >> buildStartedWith: someRows [
	"a collection of persons, rows are { id. last name. first name }, and an index on the last name that is added in
	the background, it is building"
	| tx |
	tx := soil newTransaction.
	tx root: self newCollection.
	someRows do: [ :each | tx root add: (self person: each) ].
	tx commit.
	tx := soil newTransaction.
	tx root addIndexInBackground: (SoilDerivedIndex selector: #lastName).
	tx commit
]

{ #category : #helpers }
SoilIndexedCollectionBackgroundBuildTest >> hitsOf: aQuery [
	"the id and the whole key of every hit, in the order of the query"
	| iterator hits |
	iterator := aQuery iterator.
	hits := OrderedCollection new.
	[ iterator atEnd ] whileFalse: [ | item |
		item := iterator next.
		hits add: item id -> iterator position ].
	^ hits asArray
]

{ #category : #helpers }
SoilIndexedCollectionBackgroundBuildTest >> itemIn: aTransaction id: anId [
	^ aTransaction root values detect: [ :each | each id = anId ]
]

{ #category : #helpers }
SoilIndexedCollectionBackgroundBuildTest >> lastNameIndexIsTheSynchronousBuild [
	self
		assertCompleteIndexOn: #lastName
		isTheSynchronousBuildOf: [ SoilDerivedIndex selector: #lastName ]
]

{ #category : #helpers }
SoilIndexedCollectionBackgroundBuildTest >> newCollection [
	"a collection with the primary only"
	^ SoilIndexedCollection new
		index: ((SoilIndexedDictionary newWithBackend: SoilSkipList) keySize: 8; maxLevel: 16; yourself) selector: #id;
		yourself
]

{ #category : #accessing }
SoilIndexedCollectionBackgroundBuildTest >> path [
	^ 'soil-tests'
]

{ #category : #helpers }
SoilIndexedCollectionBackgroundBuildTest >> person: aRow [
	^ SoilPerson new id: aRow first; lastName: aRow second; firstName: aRow third; yourself
]

{ #category : #helpers }
SoilIndexedCollectionBackgroundBuildTest >> personIn: aTransaction id: anId [
	^ aTransaction root values detect: [ :each | each id = anId ]
]

{ #category : #helpers }
SoilIndexedCollectionBackgroundBuildTest >> rows [
	^ #( #( 'p01' 'Doe' 'John' ) #( 'p02' 'Doe' 'Jane' ) #( 'p03' 'Roe' 'Rick' ) #( 'p04' 'Poe' 'Pat' ) #( 'p05' 'Moe' 'Mo' ) )
]

{ #category : #helpers }
SoilIndexedCollectionBackgroundBuildTest >> runItemPortion: anInteger [
	| tx more |
	tx := soil newTransaction.
	more := tx root buildNextPortionOf: (tx root indexFor: #tags) size: anInteger.
	tx commit.
	^ more
]

{ #category : #helpers }
SoilIndexedCollectionBackgroundBuildTest >> runPortion: anInteger [
	"one portion of the build of the index on the last name in a transaction of its own, answers what it answers"
	| tx more |
	tx := soil newTransaction.
	more := tx root buildNextPortionOf: (tx root indexFor: #lastName) size: anInteger.
	tx commit.
	^ more
]

{ #category : #running }
SoilIndexedCollectionBackgroundBuildTest >> setUp [
	super setUp.
	soil := Soil path: self path.
	soil
		destroy;
		initializeFilesystem
]

{ #category : #helpers }
SoilIndexedCollectionBackgroundBuildTest >> tagsIndexIsTheSynchronousBuild [
	self
		assertCompleteIndexOn: #tags
		isTheSynchronousBuildOf: [ SoilDerivedIndex multiKeySelector: #tags keySize: 24 ]
]

{ #category : #running }
SoilIndexedCollectionBackgroundBuildTest >> tearDown [
	soil ifNotNil: [ soil close ].
	super tearDown
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testAQueryOnAnIndexThatIsBuildingIsAFullScan [
	| tx query |
	self buildStartedWith: self rows.
	self runPortion: 2.
	tx := soil newTransaction.
	query := tx root query property: #lastName; equalTo: 'Doe'; yourself.
	self assert: ((SoilQueryPlanner on: tx root) plan: query) class equals: SoilFullScanQuery.
	self assert: (query iterator upToEnd collect: [ :each | each id ]) asArray equals: #( 'p01' 'p02' ).
	tx abort.
	"p03 to p05 are not in the index yet, the scan finds a Doe among them that the index could not"
	tx := soil newTransaction.
	(self personIn: tx id: 'p05') lastName: 'Doe'.
	tx root update: (self personIn: tx id: 'p05').
	tx commit.
	tx := soil newTransaction.
	query := tx root query property: #lastName; equalTo: 'Doe'; yourself.
	self assert: (query iterator upToEnd collect: [ :each | each id ]) asArray equals: #( 'p01' 'p02' 'p05' ).
	tx abort.
	[ self runPortion: 2 ] whileTrue.
	tx := soil newTransaction.
	query := tx root query property: #lastName; equalTo: 'Doe'; yourself.
	self assert: ((SoilQueryPlanner on: tx root) plan: query) class equals: SoilIndexQuery.
	self assert: (query iterator upToEnd collect: [ :each | each id ]) asArray equals: #( 'p01' 'p02' 'p05' ).
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testAnIndexThatIsCompleteIsStrictAgain [
	| tx person |
	self buildStartedWith: self rows.
	[ self runPortion: 2 ] whileTrue.
	tx := soil newTransaction.
	person := self personIn: tx id: 'p01'.
	person lastName: 'Changed'.
	self should: [ tx root remove: person ] raise: SoilKeyNotPresent.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testBuildContinuesWhereTheLastPortionStoppedAfterACrash [
	| tx |
	self buildStartedWith: self rows.
	self assert: (self runPortion: 2).
	"a portion that is never committed, as if the process had died in it"
	tx := soil newTransaction.
	tx root buildNextPortionOf: (tx root indexFor: #lastName) size: 2.
	tx abort.
	soil close.
	soil := (Soil path: self path) open.
	tx := soil newTransaction.
	self assert: (tx root indexFor: #lastName) isBuilding.
	self
		assert: (tx root indexFor: #lastName) buildPosition
		equals: (tx root primaryKeyBytesForValue: 'p02').
	tx abort.
	self assert: (self runPortion: 2).
	self deny: (self runPortion: 2).
	self lastNameIndexIsTheSynchronousBuild
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testBuildFillsTheIndexInPortions [
	| tx |
	self buildStartedWith: self rows.
	tx := soil newTransaction.
	self assert: (tx root indexFor: #lastName) isBuilding.
	self assert: (tx root indexFor: #lastName) buildPosition isNil.
	self assert: (self hitsOf: (tx root indexFor: #lastName) query) isEmpty.
	tx abort.
	self assert: (self runPortion: 2).
	tx := soil newTransaction.
	self assert: (self hitsOf: (tx root indexFor: #lastName) query) size equals: 2.
	self assert: (tx root indexFor: #lastName) buildPosition equals: (tx root primaryKeyBytesForValue: 'p02').
	tx abort.
	self assert: (self runPortion: 2).
	self deny: (self runPortion: 2) description: 'the last portion answers false'.
	tx := soil newTransaction.
	self deny: (tx root indexFor: #lastName) isBuilding.
	self assert: (tx root indexFor: #lastName) buildPosition isNil.
	tx abort.
	self lastNameIndexIsTheSynchronousBuild.
	self deny: (self runPortion: 2) description: 'a complete index has nothing to build'
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testBuildOfAnEmptyCollectionIsDoneByTheFirstPortion [
	| tx |
	self buildStartedWith: #().
	self deny: (self runPortion: 10).
	tx := soil newTransaction.
	self deny: (tx root indexFor: #lastName) isBuilding.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testItemsBuildIsAMultiKeyBuild [
	self buildItemsStartedWith: {
		{ 'p1'. #( 'a' 'b' ) }. { 'p2'. #( 'b' ) }. { 'p3'. #( 'c' 'd' 'e' ) }. { 'p4'. #() }. { 'p5'. #( 'a' ) } }.
	self assert: (self runItemPortion: 2).
	self assert: (self runItemPortion: 2).
	self deny: (self runItemPortion: 2).
	self tagsIndexIsTheSynchronousBuild
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testItemsIndexIsNotReadWhileItIsBuilding [
	| tx query |
	self buildItemsStartedWith: { { 'p1'. #( 'a' 'b' ) }. { 'p2'. #( 'b' ) }. { 'p3'. #( 'c' ) } }.
	self assert: (self runItemPortion: 1).
	tx := soil newTransaction.
	query := tx root query property: #tags; beMultiKey; equalTo: 'b'; yourself.
	self assert: ((SoilQueryPlanner on: tx root) plan: query) class equals: SoilFullScanQuery.
	self assert: (query iterator upToEnd collect: [ :each | each id ]) asArray equals: #( 'p1' 'p2' ).
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testItemsTwoChangesOfAnElementInOneTransactionDuringTheBuild [
	"the written keys know the keys of the element after the first change, c was never in the index
	and is not taken out twice or found missing"
	| tx item |
	self buildItemsStartedWith: { { 'p1'. #( 'a' ) }. { 'p2'. #( 'c' 'd' ) } }.
	self assert: (self runItemPortion: 1).
	tx := soil newTransaction.
	item := self itemIn: tx id: 'p2'.
	item tags: #( 'd' 'f' ).
	tx root update: item.
	item tags: #( 'f' 'g' ).
	tx root update: item.
	tx commit.
	[ self runItemPortion: 1 ] whileTrue.
	self tagsIndexIsTheSynchronousBuild
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testItemsWriterThatDoesNotFindATagFailsWhenTheBuildPutsItInFirst [
	| writer item retry |
	self buildItemsStartedWith: { { 'p1'. #( 'a' 'b' ) }. { 'p2'. #( 'b' ) } }.
	writer := soil newTransaction.
	item := self itemIn: writer id: 'p1'.
	item tags: #( 'b' ).
	writer root update: item.
	self deny: (self runItemPortion: 10).
	self should: [ writer commit ] raise: SoilIndexHasConcurrentChange.
	retry := soil newTransaction.
	item := self itemIn: retry id: 'p1'.
	item tags: #( 'b' ).
	retry root update: item.
	retry commit.
	self tagsIndexIsTheSynchronousBuild
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testItemsWritersMaintainTheIndexDuringTheBuild [
	"written before, between and after the portions: an element the build has been at and one it has not"
	| tx item |
	self buildItemsStartedWith: {
		{ 'p1'. #( 'a' 'b' ) }. { 'p2'. #( 'b' ) }. { 'p3'. #( 'c' 'd' ) }. { 'p4'. #( 'x' ) } }.
	self assert: (self runItemPortion: 1).
	tx := soil newTransaction.
	"p1 is in the index, its tag a goes and e comes"
	item := self itemIn: tx id: 'p1'.
	item tags: #( 'b' 'e' ).
	tx root update: item.
	"p3 is not, c goes, d stays and f comes"
	item := self itemIn: tx id: 'p3'.
	item tags: #( 'd' 'f' ).
	tx root update: item.
	"p2 is not and goes"
	tx root remove: (self itemIn: tx id: 'p2').
	tx root add: (SoilTaggedItem id: 'p5' tags: #( 'a' 'z' )).
	tx commit.
	[ self runItemPortion: 1 ] whileTrue.
	self tagsIndexIsTheSynchronousBuild
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testNewElementInTheRangeOfARunningPortionIsInTheIndexOnce [
	"a writer adds an element between two the portion goes through and commits first, the portion does not fail
	for it: the writer keeps the index up to date"
	| portion writer |
	self buildStartedWith: self rows.
	portion := soil newTransaction.
	self deny: (portion root buildNextPortionOf: (portion root indexFor: #lastName) size: 10).
	writer := soil newTransaction.
	writer root add: (self person: #( 'p015' 'Doe' 'Ann' )).
	writer commit.
	portion commit.
	self lastNameIndexIsTheSynchronousBuild.
	writer := soil newTransaction.
	self assert: ((writer root indexFor: #lastName) find: 'Doe') size equals: 3.
	writer abort
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testPortionCommitsBeforeTheWriterWhoDoesNotFindTheOldKey [
	"the race of the question 21: the writer reads the index before the build has put the old key in, the build
	commits it first, and without the check the old entry would stay in the index"
	| writer person retry |
	self buildStartedWith: self rows.
	writer := soil newTransaction.
	person := self personIn: writer id: 'p01'.
	person lastName: 'Doo'.
	writer root update: person.
	self deny: (self runPortion: 10).
	self should: [ writer commit ] raise: SoilIndexHasConcurrentChange.
	retry := soil newTransaction.
	person := self personIn: retry id: 'p01'.
	person lastName: 'Doo'.
	retry root update: person.
	retry commit.
	self lastNameIndexIsTheSynchronousBuild.
	retry := soil newTransaction.
	self assert: ((retry root indexFor: #lastName) find: 'Doe') size equals: 1.
	self assert: ((retry root indexFor: #lastName) find: 'Doo') size equals: 1.
	retry abort
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testPortionCommitsBeforeTheWriterWhoRemoves [
	| writer retry |
	self buildStartedWith: self rows.
	writer := soil newTransaction.
	writer root remove: (self personIn: writer id: 'p03').
	self deny: (self runPortion: 10).
	self should: [ writer commit ] raise: SoilIndexHasConcurrentChange.
	retry := soil newTransaction.
	retry root remove: (self personIn: retry id: 'p03').
	retry commit.
	self lastNameIndexIsTheSynchronousBuild.
	retry := soil newTransaction.
	self assert: ((retry root indexFor: #lastName) find: 'Roe') isEmpty.
	retry abort
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testPortionDoesNotWriteWhatAWriterWroteAlready [
	"a portion repeated for elements a writer maintained does not write them twice"
	| tx |
	self buildStartedWith: self rows.
	tx := soil newTransaction.
	tx root add: (self person: #( 'p00' 'Doe' 'Ann' )).
	tx commit.
	[ self runPortion: 1 ] whileTrue.
	tx := soil newTransaction.
	self assert: (self hitsOf: (tx root indexFor: #lastName) query) size equals: 6.
	tx abort.
	self lastNameIndexIsTheSynchronousBuild
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testPortionFailsWhenAnElementOfItWasChanged [
	"the writer commits first: the portion read the old value and would put the old key in"
	| portion writer person |
	self buildStartedWith: self rows.
	portion := soil newTransaction.
	portion root buildNextPortionOf: (portion root indexFor: #lastName) size: 10.
	writer := soil newTransaction.
	person := self personIn: writer id: 'p01'.
	person lastName: 'Doo'.
	writer root update: person.
	writer commit.
	self should: [ portion commit ] raise: SoilIndexHasConcurrentChange.
	self deny: (self runPortion: 10).
	self lastNameIndexIsTheSynchronousBuild.
	writer := soil newTransaction.
	self assert: ((writer root indexFor: #lastName) find: 'Doe') size equals: 1.
	writer abort
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testPortionFailsWhenAnElementOfItWasRemoved [
	| portion writer |
	self buildStartedWith: self rows.
	portion := soil newTransaction.
	portion root buildNextPortionOf: (portion root indexFor: #lastName) size: 10.
	writer := soil newTransaction.
	writer root remove: (self personIn: writer id: 'p02').
	writer commit.
	self should: [ portion commit ] raise: SoilIndexHasConcurrentChange.
	self deny: (self runPortion: 10).
	self lastNameIndexIsTheSynchronousBuild.
	writer := soil newTransaction.
	self assert: ((writer root indexFor: #lastName) find: 'Doe') size equals: 1.
	writer abort
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testPortionIsNotDisturbedByAnElementItDoesNotHold [
	"unlike the build of #addIndex: it does not fail for any change of the primary, only for those of its elements"
	| portion writer |
	self buildStartedWith: self rows.
	self assert: (self runPortion: 2).
	portion := soil newTransaction.
	self assert: (portion root buildNextPortionOf: (portion root indexFor: #lastName) size: 1).
	writer := soil newTransaction.
	writer root remove: (self personIn: writer id: 'p05').
	writer root add: (self person: #( 'p06' 'Soe' 'Sue' )).
	(self personIn: writer id: 'p01') lastName: 'Doo'.
	writer root update: (self personIn: writer id: 'p01').
	writer commit.
	portion commit.
	[ self runPortion: 1 ] whileTrue.
	self lastNameIndexIsTheSynchronousBuild
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testUniqueIndexIsRefusedAndLeavesNothing [
	| tx |
	tx := soil newTransaction.
	tx root: self newCollection.
	tx root add: (self person: #( 'p01' 'Doe' 'John' )).
	tx commit.
	tx := soil newTransaction.
	self
		should: [ tx root addIndexInBackground: (SoilDerivedIndex uniqueSelector: #lastName keySize: 16) ]
		raise: SoilUnsupportedError.
	self assert: tx root derivedIndexes isEmpty.
	tx commit.
	tx := soil newTransaction.
	self assert: tx root derivedIndexes isEmpty.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testWriterThatReadTheIndexBuildingCommitsAfterItIsComplete [
	"the index has been complete for a while when the writer commits, it left the entries of its new element and
	nothing wrong"
	| writer tx |
	self buildStartedWith: self rows.
	writer := soil newTransaction.
	self assert: (writer root indexFor: #lastName) isBuilding.
	writer root add: (self person: #( 'p06' 'Zoe' 'Zed' )).
	[ self runPortion: 2 ] whileTrue.
	writer commit.
	self lastNameIndexIsTheSynchronousBuild.
	tx := soil newTransaction.
	self deny: (tx root indexFor: #lastName) isBuilding.
	self assert: ((tx root indexFor: #lastName) find: 'Zoe') size equals: 1.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testWriterThatReadTheIndexBuildingFailsForAnOldKeyTheBuildPutIn [
	"it is complete by the time the writer commits and holds the old key, which the writer did not take out"
	| writer person |
	self buildStartedWith: self rows.
	writer := soil newTransaction.
	self assert: (writer root indexFor: #lastName) isBuilding.
	person := self personIn: writer id: 'p04'.
	person lastName: 'Poo'.
	writer root update: person.
	[ self runPortion: 2 ] whileTrue.
	self should: [ writer commit ] raise: SoilIndexHasConcurrentChange.
	self lastNameIndexIsTheSynchronousBuild
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testWritersMaintainTheIndexDuringTheBuild [
	"written after the first portion: an element the build has been at and one it has not"
	| tx person |
	self buildStartedWith: self rows.
	self assert: (self runPortion: 2).
	tx := soil newTransaction.
	"p01 is in the index, its entry goes and a new one comes"
	person := self personIn: tx id: 'p01'.
	person lastName: 'Doo'.
	tx root update: person.
	"p03 is not, nothing to take out"
	person := self personIn: tx id: 'p03'.
	person lastName: 'Roo'.
	tx root update: person.
	"p02 is, p04 is not"
	tx root remove: (self personIn: tx id: 'p02').
	tx root remove: (self personIn: tx id: 'p04').
	tx root add: (self person: #( 'p06' 'Zoe' 'Zed' )).
	tx commit.
	[ self runPortion: 2 ] whileTrue.
	self lastNameIndexIsTheSynchronousBuild.
	tx := soil newTransaction.
	self assert: ((tx root indexFor: #lastName) find: 'Doe') isEmpty.
	self assert: ((tx root indexFor: #lastName) find: 'Poe') isEmpty.
	self assert: ((tx root indexFor: #lastName) find: 'Roo') size equals: 1.
	tx abort
]

{ #category : #tests }
SoilIndexedCollectionBackgroundBuildTest >> testWritersTwoChangesOfAnElementInOneTransactionDuringTheBuild [
	| tx person |
	self buildStartedWith: self rows.
	tx := soil newTransaction.
	person := self personIn: tx id: 'p03'.
	person lastName: 'Roo'.
	tx root update: person.
	person lastName: 'Rue'.
	tx root update: person.
	tx commit.
	[ self runPortion: 2 ] whileTrue.
	self lastNameIndexIsTheSynchronousBuild
]
