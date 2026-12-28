Class {
	#name : #SoilStandaloneSerializationTest,
	#superclass : #TestCase,
	#instVars : [
		'soil'
	],
	#pools : [
		'SoilTypeCodes'
	],
	#category : #'Soil-Serializer-Tests'
}

{ #category : #helpers }
SoilStandaloneSerializationTest >> compiledBlockIn: aMethod [
	"answer the code of the first block of aMethod: depending on the Pharo version, the
	literal is a clean block or the compiled block itself"
	| literal |
	literal := aMethod literals detect: [ :each | each isBlock or: [ each isCompiledBlock ] ].
	^ literal isBlock ifTrue: [ literal compiledBlock ] ifFalse: [ literal ]
]

{ #category : #helpers }
SoilStandaloneSerializationTest >> installVariableOwnerWith: sharedVariables [
	^ (Object << #SoilTestVariableOwner
		sharedVariables: sharedVariables;
		package: 'Soil-Serializer-Tests') install
]

{ #category : #running }
SoilStandaloneSerializationTest >> setUp [
	super setUp.
	SoilTypeCodes initialize.

]

{ #category : #helpers }
SoilStandaloneSerializationTest >> skipWithoutPathOfLiteralIndexes [
	SystemVersion current major < 13 ifTrue: [
		self skip: 'the outer code is only stored from Pharo 13 on' ]
]

{ #category : #running }
SoilStandaloneSerializationTest >> tearDown [
	"the tests about variables that are gone leave nothing behind: no global, no class,
	nothing undeclared"
	(Smalltalk globals at: #SoilTestVariableOwner ifAbsent: [ nil ])
		ifNotNil: [ :class | class removeFromSystem ].
	Smalltalk globals removeKey: #SoilTestVanishingGlobal ifAbsent: [ ].
	#( #SoilTestVanishingGlobal #SoilTestClassVariable #SoilTestVariableOwner ) do: [ :each |
		Undeclared removeKey: each ifAbsent: [ ] ].
	super tearDown
]

{ #category : #'test-blocks' }
SoilStandaloneSerializationTest >> testMaterializationBlockStoredWithPath [
	"the same block, stored with its place: true, class name, 0 for the instance side,
	selector and path. All Pharo versions can read it, here the class does not exist"
	| bytes materialized |
	bytes := #[ 0 50 3 21 ] , 'SoilTestVariableOwner' asByteArray , #[ 0 8 ]
	         , 'soilTest' asByteArray , #[ 2 1 0 ] , #[ 5 2 4 5 2 81 32 96 94 ].

	materialized := bytes soilMaterialize.

	self assert: (materialized literalAt: 1) equals: 2.
	self assert: materialized bytecodes asByteArray equals: #[ 81 32 96 94 ].
	self assert: materialized outerCode isNil
]

{ #category : #'test-blocks' }
SoilStandaloneSerializationTest >> testMaterializationBlockStoredWithoutPath [
	"[ 1 + 2 ] compiledBlock, as all blocks were stored before the place of the block was
	added: the header follows the type code"
	| materialized |
	materialized := #[ 0 50 5 2 4 5 2 81 32 96 94 ] soilMaterialize.

	self assert: materialized class equals: CompiledBlock.
	self assert: (materialized literalAt: 1) equals: 2.
	self assert: materialized bytecodes asByteArray equals: #[ 81 32 96 94 ].
	self assert: materialized outerCode isNil
]

{ #category : #tests }
SoilStandaloneSerializationTest >> testMaterializationLargeFractionStoredAsObject [
	"fractions with large parts were stored like any other object before, they can still be read"
	| fraction registry body bytes |
	fraction := (2 ** 70) / 3.
	registry := SoilStandaloneObjectRegistry new.
	body := ByteArray streamContents: [ :stream | | serializer |
		serializer := SoilSerializer new
			stream: stream;
			externalObjectRegistry: registry;
			yourself.
		serializer
			registerObject: fraction
			ifAbsent: [ Fraction classLayout soilBasicSerialize: fraction with: serializer ] ].
	bytes := ByteArray streamContents: [ :stream |
		registry writeOn: stream.
		stream nextPutAll: body ].
	self assert: body first equals: TypeCodeObject.
	self assert: bytes soilMaterialize equals: fraction
]

{ #category : #tests }
SoilStandaloneSerializationTest >> testMaterializationUnknownTypeCode [

	| bytes |
	bytes := #( 1 2 ) soilSerialize copy.
	"the second byte holds the type code of the array, 200 is not a type code"
	bytes at: 2 put: 200.

	self
		should: [ bytes soilMaterialize ]
		raise: Error
		withExceptionDo: [ :error | self assert: error messageText equals: 'cannot find type code for 200' ]
]

{ #category : #tests }
SoilStandaloneSerializationTest >> testMaterializationWithReplacementTwice [
	"the object table holds the original object, so a reference has to be replaced, too"
	| object replacement materialized |
	replacement := SoilBaseTestObject new.
	object := SoilReplacmentTestObject new replaceOnMaterialization: replacement; yourself.
	materialized := { object. object } soilSerialize soilMaterialize.
	self assert: materialized first class equals: SoilBaseTestObject.
	self assert: materialized first identicalTo: materialized second
]

{ #category : #tests }
SoilStandaloneSerializationTest >> testMaterializedIsSentOncePerObject [
	| object materialized |
	object := SoilMaterializedCounterTestObject new.
	materialized := { object. object. object } soilSerialize soilMaterialize.
	self assert: materialized first identicalTo: materialized third.
	self assert: materialized first count equals: 1
]

{ #category : #'test-blocks' }
SoilStandaloneSerializationTest >> testSerializationBlockOfChangedMethod [
	"the method has another block now: we get the stored code, without outer code"
	| class serialized materialized |
	class := self installVariableOwnerWith: #(  ).
	class compile: 'soilTest ^ [ 1 + 2 ]'.
	serialized := (self compiledBlockIn: class >> #soilTest) soilSerialize.
	class compile: 'soilTest ^ [ 1 + 3 ]'.

	materialized := serialized soilMaterialize.

	self assert: materialized outerCode isNil.
	self assert: (materialized literalAt: 1) equals: 2
]

{ #category : #'test-blocks' }
SoilStandaloneSerializationTest >> testSerializationBlockOfMethodThatIsGone [
	| class serialized |
	class := self installVariableOwnerWith: #(  ).
	class compile: 'soilTest ^ [ 1 + 2 ]'.
	serialized := (self compiledBlockIn: class >> #soilTest) soilSerialize.

	class removeSelector: #soilTest.
	self assert: serialized soilMaterialize outerCode isNil.
	class removeFromSystem.
	self assert: serialized soilMaterialize outerCode isNil
]

{ #category : #'test-blocks' }
SoilStandaloneSerializationTest >> testSerializationBlockOfMethodWithoutTheBlock [
	"the path leads to something that is not a block, or behind the last literal"
	| class serialized |
	class := self installVariableOwnerWith: #(  ).
	class compile: 'soilTest ^ { #a -> #b . [ 1 + 2 ] }'.
	serialized := (self compiledBlockIn: class >> #soilTest) soilSerialize.

	class compile: 'soilTest ^ { #a . #b . #c . #d . #e . #f }'.
	self assert: serialized soilMaterialize outerCode isNil.
	class compile: 'soilTest'.
	self assert: serialized soilMaterialize outerCode isNil
]

{ #category : #'test-blocks' }
SoilStandaloneSerializationTest >> testSerializationBlockOfNotInstalledMethod [
	"there is no place to find the block again, so it is stored without. A DoIt is like that"
	| method block serialized |
	method := self class compiler compile: 'soilTest ^ [ 1 + 2 ]'.
	block := self compiledBlockIn: method.

	serialized := block soilSerialize.

	self assert: block soilPathInMethod isNil.
	self assert: serialized soilMaterialize outerCode isNil
]

{ #category : #'test-blocks' }
SoilStandaloneSerializationTest >> testSerializationBlockOuterCode [
	<compilerOptions: #(+ optionCleanBlockClosure)>
	| object materialized |
	self skipWithoutPathOfLiteralIndexes.
	object := [ 1 + 2 ].

	materialized := object soilSerialize soilMaterialize.

	self assert: materialized outerCode identicalTo: self class >> testSelector.
	self assert: materialized compiledBlock identicalTo: object compiledBlock.
	self assert: materialized value equals: 3
]

{ #category : #'test-blocks' }
SoilStandaloneSerializationTest >> testSerializationBlockOuterCodeClassSide [
	| class block |
	self skipWithoutPathOfLiteralIndexes.
	class := self installVariableOwnerWith: #(  ).
	class class compile: 'soilTest ^ [ 1 + 2 ]'.
	block := self compiledBlockIn: class class >> #soilTest.

	self assert: block soilSerialize soilMaterialize identicalTo: block
]

{ #category : #'test-blocks' }
SoilStandaloneSerializationTest >> testSerializationBlockOuterCodeNested [
	"the inner block is found in the outer one. Its outer code is a block, not the method"
	<compilerOptions: #(+ optionCleanBlockClosure)>
	| object materialized |
	self skipWithoutPathOfLiteralIndexes.
	object := [ [ 1 + 2 ] ].

	materialized := object soilSerialize soilMaterialize.
	self assert: materialized compiledBlock identicalTo: object compiledBlock.

	materialized := object value soilSerialize soilMaterialize.
	self assert: materialized outerCode identicalTo: object compiledBlock.
	self assert: materialized compiledBlock method identicalTo: self class >> testSelector
]

{ #category : #'test-blocks' }
SoilStandaloneSerializationTest >> testSerializationBlockOuterCodeSharedReferences [
	"what is stored after the block, and references to it, are not mixed up"
	<compilerOptions: #(+ optionCleanBlockClosure)>
	| block text materialized |
	block := [ #( 1 'two' ) size ] compiledBlock.
	text := 'after' copy.

	materialized := { block. text. block. text } soilSerialize soilMaterialize.

	self assert: materialized first identicalTo: materialized third.
	self assert: materialized second equals: 'after'.
	self assert: materialized second identicalTo: materialized fourth
]

{ #category : #'test-blocks' }
SoilStandaloneSerializationTest >> testSerializationBlockOuterCodeStoredAgain [
	"a block that was loaded is stored with its outer code, too"
	<compilerOptions: #(+ optionCleanBlockClosure)>
	| object materialized |
	self skipWithoutPathOfLiteralIndexes.
	object := [ 1 + 2 ].

	materialized := object soilSerialize soilMaterialize.

	self assert: materialized soilSerialize equals: object soilSerialize.
	self
		assert: materialized soilSerialize soilMaterialize outerCode
		identicalTo: self class >> testSelector
]

{ #category : #'tests-layouts' }
SoilStandaloneSerializationTest >> testSerializationByteLayout [
	| object serialized materialized |
	"We use SocketAddress as an exampe of a class with a ByteLayout but not specially encoded"
	object := SocketAddress fromDottedString: '127.0.0.1'.
	
	self assert: object class classLayout class equals: ByteLayout.
	serialized := object soilSerialize.

	materialized := serialized soilMaterialize.
	self assert: materialized equals: object.
	self assert: materialized class equals: SocketAddress.
	self assert: materialized class classLayout class equals: ByteLayout.
]

{ #category : #'test-blocks' }
SoilStandaloneSerializationTest >> testSerializationCleanBlockClosure [
	<compilerOptions: #(+ optionCleanBlockClosure)>
	| object serialized  materialized |
	object := [1+2].
	
	serialized := object soilSerialize.
	materialized := serialized soilMaterialize.
	self assert: materialized class equals: CleanBlockClosure.
	"and we can execute it!"
	self assert: materialized value equals: 3
]

{ #category : #tests }
SoilStandaloneSerializationTest >> testSerializationCleanBlockClosureWithGlobal [
	"the value of a global is not stored: the block reads the global of the image"
	<compilerOptions: #(+ optionCleanBlockClosure)>
	| object materialized |
	object := [ Smalltalk ].

	materialized := object soilSerialize soilMaterialize.

	self assert: materialized value identicalTo: Smalltalk
]

{ #category : #'tests-layouts' }
SoilStandaloneSerializationTest >> testSerializationCompiledMethodLayout [

	| object serialized materialized |
	"We use CompiledMethod as an exampe of a class with a CompiledMethodLayout"
	object := (OrderedCollection >> #do:) copy.

	self
		assert: object class classLayout class
		equals: CompiledMethodLayout.
	serialized := object soilSerialize.
	materialized := serialized soilMaterialize.

	self assert: materialized bytecodes equals: object bytecodes.
	self assert: materialized literals equals: object literals.
	"class binding has been re-looked up on materialize, too"
	self assert: materialized classBinding equals: object classBinding.
	self assert: materialized equals: object.
	self
		assert: materialized class classLayout class
		equals: CompiledMethodLayout
]

{ #category : #'tests-layouts' }
SoilStandaloneSerializationTest >> testSerializationCompiledMethodLayoutCompiledBlock [
	| object serialized materialized |
 	"This tests CompiledBlock. we use a clean block for now"
 	object := [1+2 "clean block"] compiledBlock.

 	self assert: object class classLayout class equals: CompiledMethodLayout.
 	serialized := object soilSerialize.

 	materialized := serialized soilMaterialize.

 	"for #= we need equal outercode to be the same, too"
	self assert: materialized bytecodes equals: object bytecodes.
 	self assert: materialized literals equals: object literals.
 	self assert: materialized class classLayout class equals: CompiledMethodLayout
]

{ #category : #tests }
SoilStandaloneSerializationTest >> testSerializationCompiledMethodOfAClassThatIsGone [
	"when the class of a method is gone, its variables are undeclared instead of stopping
	the materialization. The class binding is the one a removed class leaves in
	Undeclared: an UndeclaredVariable in newer Pharo versions, its GlobalVariable in
	Pharo 11"
	| class method block materializedMethod materializedBlock |
	class := self installVariableOwnerWith: { #SoilTestClassVariable }.
	method := (class compiler compile: 'soilTest ^ SoilTestClassVariable') soilSerialize.
	block := (class compiler compile: 'soilTest ^ [ SoilTestClassVariable ]') soilSerialize.
	class removeFromSystem.

	materializedMethod := method soilMaterialize.
	materializedBlock := block soilMaterialize.

	self assert: materializedMethod literals first isUndeclaredVariable.
	self
		assert: materializedMethod classBinding
		identicalTo: (Undeclared associationAt: #SoilTestVariableOwner).
	self assert: (materializedMethod valueWithReceiver: nil arguments: #()) isNil.
	self assert: (materializedBlock valueWithReceiver: nil arguments: #()) value isNil
]

{ #category : #tests }
SoilStandaloneSerializationTest >> testSerializationCompiledMethodWithBlockWithClassVariable [
	"a class variable is looked up in the class it belongs to, as the block is stored
	without the method that would name the class"
	| object materialized |
	object := Color compiler compile: 'soilTest ^ [ ComponentMask ]'.

	materialized := object soilSerialize soilMaterialize.

	self
		assert: (materialized valueWithReceiver: nil arguments: #()) value
		equals: (Color classVariableNamed: #ComponentMask) value
]

{ #category : #tests }
SoilStandaloneSerializationTest >> testSerializationCompiledMethodWithBlockWithGlobal [
	"the block in a method is stored without the method it is in, but reads the
	global of the image all the same"
	| object materialized |
	object := Object compiler compile: 'soilTest ^ [ Smalltalk ]'.

	materialized := object soilSerialize soilMaterialize.

	self
		assert: (materialized valueWithReceiver: nil arguments: #()) value
		identicalTo: Smalltalk
]

{ #category : #tests }
SoilStandaloneSerializationTest >> testSerializationCompiledMethodWithBlockWithGlobalThatIsGone [
	"a global the block reads that is not there is undeclared, and the block reads it
	once it is defined again"
	| object serialized materialized block |
	Smalltalk globals at: #SoilTestVanishingGlobal put: 42.
	object := Object compiler compile: 'soilTest ^ [ SoilTestVanishingGlobal ]'.
	serialized := object soilSerialize.
	Smalltalk globals removeKey: #SoilTestVanishingGlobal.

	materialized := serialized soilMaterialize.

	block := materialized valueWithReceiver: nil arguments: #().
	self assert: block value isNil.
	self assert: (Undeclared includesKey: #SoilTestVanishingGlobal).
	Smalltalk globals at: #SoilTestVanishingGlobal put: 7.
	self assert: block value equals: 7
]

{ #category : #tests }
SoilStandaloneSerializationTest >> testSerializationCompiledMethodWithClassVariableThatIsGone [
	"a class variable its class does not have any more is undeclared, in a block and in
	a method"
	| class method block materializedMethod materializedBlock |
	class := self installVariableOwnerWith: { #SoilTestClassVariable }.
	method := (class compiler compile: 'soilTest ^ SoilTestClassVariable') soilSerialize.
	block := (class compiler compile: 'soilTest ^ [ SoilTestClassVariable ]') soilSerialize.
	self installVariableOwnerWith: {}.

	materializedBlock := block soilMaterialize.
	self assert: (Undeclared includesKey: #SoilTestClassVariable).
	self assert: (materializedBlock valueWithReceiver: nil arguments: #()) value isNil.

	materializedMethod := method soilMaterialize.
	self assert: materializedMethod literals first isUndeclaredVariable.
	self assert: (materializedMethod valueWithReceiver: nil arguments: #()) isNil
]

{ #category : #'tests-layouts' }
SoilStandaloneSerializationTest >> testSerializationCompiledMethodWithGlobal [

	| object serialized materialized |
	"We use CompiledMethod as an exampe of a class with a CompiledMethodLayout"
	object := (Behavior>>#subclassDefinerClass) copy.

	self
		assert: object class classLayout class
		equals: CompiledMethodLayout.
	serialized := object soilSerialize.
	materialized := serialized soilMaterialize.

	self assert: materialized bytecodes equals: object bytecodes.
	self assert: materialized literals equals: object literals.
	"class binding has been re-looked up on materialize, too"
	self assert: materialized classBinding equals: object classBinding.
	self assert: materialized equals: object.
	self
		assert: materialized class classLayout class
		equals: CompiledMethodLayout
]

{ #category : #tests }
SoilStandaloneSerializationTest >> testSerializationCompiledMethodWithGlobalThatIsGone [
	"a global that is not there when the method is materialized is undeclared, and the
	method reads it once it is defined again"
	| object serialized materialized |
	Smalltalk globals at: #SoilTestVanishingGlobal put: 42.
	object := Object compiler compile: 'soilTest ^ SoilTestVanishingGlobal'.
	serialized := object soilSerialize.
	Smalltalk globals removeKey: #SoilTestVanishingGlobal.

	materialized := serialized soilMaterialize.

	"checked before the method runs: a literal that is nil would crash it"
	self assert: materialized literals first isUndeclaredVariable.
	self assert: (materialized valueWithReceiver: nil arguments: #()) isNil.
	Smalltalk globals at: #SoilTestVanishingGlobal put: 7.
	self assert: (materialized valueWithReceiver: nil arguments: #()) equals: 7
]

{ #category : #'test-blocks' }
SoilStandaloneSerializationTest >> testSerializationConstantBlockClosure [
	| object serialized  materialized |
	object := [1].
	
	serialized := object soilSerialize.
	materialized := serialized soilMaterialize.
	self assert: materialized class name equals: #ConstantBlockClosure.
	"and we can execute it!"
	self assert: materialized value equals: 1.
	"the outer code is restored, from Pharo 13 on"
	self assert: materialized outerCode identicalTo: (SystemVersion current major < 13
		ifTrue: [ nil ]
		ifFalse: [ object outerCode ])
]

{ #category : #'tests-layouts' }
SoilStandaloneSerializationTest >> testSerializationDoubleByteLayout [
	| object serialized materialized |
	"We use DoubleByteArray as an exampe of a class with a DoubleByteLayout but not specially encoded"
	object := DoubleByteArray newFrom: #(10 20 30 40).
	
	self assert: object class classLayout class equals: DoubleByteLayout.
	serialized := object soilSerialize.

	materialized := serialized soilMaterialize.
	self assert: materialized equals: object.
	self assert: materialized class equals: DoubleByteArray.
	self assert: materialized class classLayout class equals: DoubleByteLayout.
]

{ #category : #'tests-layouts' }
SoilStandaloneSerializationTest >> testSerializationDoubleByteLayoutAllValues [
	"the elements have 16 bits. The string checks that all elements are read, not more or less"
	| object materialized |
	object := DoubleByteArray newFrom: #(0 127 128 255 256 16383 16384 65535).
	materialized := { object. 'after' } soilSerialize soilMaterialize.
	self assert: materialized first class equals: DoubleByteArray.
	self assert: materialized first equals: object.
	self assert: materialized second equals: 'after'
]

{ #category : #'tests-layouts' }
SoilStandaloneSerializationTest >> testSerializationDoubleByteLayoutSmallValues [
	"values up to 127 are stored as one byte"
	| serialized |
	serialized := (DoubleByteArray newFrom: #(10 127)) soilSerialize.
	self assert: (serialized last: 3) equals: #[2 10 127]
]

{ #category : #'tests-layouts' }
SoilStandaloneSerializationTest >> testSerializationDoubleWordLayout [
	| object serialized materialized |
	"We use DoubleWordArray as an exampe of a class with a DoubleWordLayout but not specially encoded"
	object := DoubleWordArray newFrom: #(10 20 30 40).
	
	self assert: object class classLayout class equals: DoubleWordLayout.
	serialized := object soilSerialize.

	materialized := serialized soilMaterialize.
	self assert: materialized equals: object.
	self assert: materialized class equals: DoubleWordArray.
	self assert: materialized class classLayout class equals: DoubleWordLayout.
]

{ #category : #'tests-layouts' }
SoilStandaloneSerializationTest >> testSerializationFixedLayout [
	| object serialized materialized |
	"We use Point as an exampe of a class with a FixedLayout but not specially encoded"
	object := 4@3.
	
	self assert: object class classLayout class equals: FixedLayout.
	serialized := object soilSerialize .

	materialized := serialized soilMaterialize.
	self assert: materialized equals: object.
	self assert: materialized class equals: Point.
	self assert: materialized class classLayout class equals: FixedLayout.
]

{ #category : #tests }
SoilStandaloneSerializationTest >> testSerializationObject [
	| object serialized materialized |
	object := Object new.
	serialized := object soilSerialize.
	self assert: serialized equals:  #[1 6 79 98 106 101 99 116 1 1].
	self assert: (serialized at: 9) equals: TypeCodeObject.

	materialized := serialized soilMaterialize.
	self assert: materialized class equals: Object
]

{ #category : #'tests-twice' }
SoilStandaloneSerializationTest >> testSerializationObjectEqualTwice [
	| object array serialized materialized |

	"try to serialize an object that references two objects that are equal"
	object := 'test'.
	array := {object. object copy}.

	serialized := array soilSerialize.

	"First the Array"
	self assert: (serialized at: 2) equals: TypeCodeArray.
	"array of size 2"
	self assert: (serialized at: 3) equals: 2.
	materialized := serialized soilMaterialize.
	self deny: array first identicalTo: array second.
	self assert:  array first equals: array second.
	"we do store the two strings correctly"
	self assert:  materialized first equals: object.
	self assert:  materialized first equals: materialized second.
	"non-identity is preserved"
	self deny: materialized first identicalTo: materialized second
]

{ #category : #'tests-twice' }
SoilStandaloneSerializationTest >> testSerializationObjectTwice [
	| object array serialized materialized |
	
	"try to serialize an object that references twice one simple object"
	object := Object new.
	array := {object . object}.

	serialized := array soilSerialize.
	
	"First the Array"
	self assert: (serialized at: 9) equals: TypeCodeArray.
	"array of size 2"
	self assert: (serialized at: 10) equals: 2.
	"here the object ist stored (not tested)"
	"Then we get a reference to the second instance"
	self assert: (serialized at: 13) equals: TypeCodeInternalReference.
	materialized := serialized soilMaterialize.
	self assert: array first identicalTo: array second.
	"identity is preserved"
	self assert: materialized first identicalTo: materialized second.
]

{ #category : #tests }
SoilStandaloneSerializationTest >> testSerializationObjectWithTransient [
	| object serialized materialized |
	object := SoilTestClassWithTransient new.
	object one: 1; two: 2; three: 3.
	serialized := object soilSerialize.
	materialized := serialized soilMaterialize.
	self assert: materialized one equals: 1.
	self assert: materialized two isNil.
	self assert: materialized three equals: 3
]

{ #category : #'tests-hashed' }
SoilStandaloneSerializationTest >> testSerializationSet [
	"Set uses the hash to find elements, this might be identity, which changes"

	| set object2 serialized materialized |
	set := Set new.
	object2 := SoilTestClass1 new.
	set add: object2.

	serialized := set soilSerialize.
	materialized := serialized soilMaterialize.
	"rehashing fixes the Set but how to do?"
	"materialized rehash."
	self deny: materialized anyOne identicalTo: set.
	self assert: (materialized includes:  materialized anyOne)
]

{ #category : #tests }
SoilStandaloneSerializationTest >> testSerializationSetCyclic [
	"the element refers to the Set, which is not complete when that reference is read"
	| set element materialized |
	set := IdentitySet new.
	element := Array new: 1.
	element at: 1 put: set.
	set add: element.
	materialized := set soilSerialize soilMaterialize.
	self assert: materialized size equals: 1.
	self assert: materialized anyOne first identicalTo: materialized.
	self assert: (materialized includes: materialized anyOne)
]

{ #category : #'tests-encoded-subclasses' }
SoilStandaloneSerializationTest >> testSerializationSortedCollection [
	"SortedCollection is a subclass of OrderedCollection, make sure it works"

	| object serialized materialized |
	object := SortedCollection new.
	serialized := object soilSerialize.
	
	"this is NOT serialized using TypeCodeOrderedCollection"
	self deny: (serialized at: 1) equals: TypeCodeOrderedCollection.

	materialized := serialized soilMaterialize.
	self assert: materialized equals: object
]

{ #category : #tests }
SoilStandaloneSerializationTest >> testSerializationSortedCollectionWithSortBlock [
	"SortedCollection ixs a subclass of OrderedCollection, make sure it works"
	<compilerOptions: #(+ optionCleanBlockClosure)>

	| object serialized materialized |
	object := SortedCollection new sortBlock: [ :a :b | a > b ].
	serialized := object soilSerialize.
	
	"this is NOT serialized using TypeCodeOrderedCollection"
	self deny: (serialized at: 1) equals: TypeCodeOrderedCollection.

	materialized := serialized soilMaterialize.
	self assert: materialized class equals: object class.
	"not equal, as clean blocks are compared by identity, but the code is the same"
	self assert: materialized sortBlock compiledBlock bytecodes equals: object sortBlock compiledBlock bytecodes.	
]

{ #category : #'tests-encoded-subclasses' }
SoilStandaloneSerializationTest >> testSerializationTTLAssociation [
	"TTLAssociation is a subclass of Association, make sure it works"

	| object serialized materialized |
	object := TTLAssociation key: #t value: 1.
	serialized := object soilSerialize.
	
	"this is NOT serialized using TypeCodeAssociation"
	self deny: (serialized at: 1) equals: TypeCodeAssociation.

	materialized := serialized soilMaterialize.
	self assert: materialized class equals: object class.
	self assert: materialized equals: object

]

{ #category : #'tests-encoded-subclasses' }
SoilStandaloneSerializationTest >> testSerializationUUID [

	| object serialized materialized |
	object := UUID fromString: 'e42b03f8-3e9a-0d00-862e-bf1701b4bbce'.
	serialized := object soilSerialize.
	
	self  assert: serialized equals: #[0 54 16 228 43 3 248 62 154 13 0 134 46 191 23 1 180 187 206].

	materialized := serialized soilMaterialize.
	self assert: materialized equals: object
]

{ #category : #'tests-layouts' }
SoilStandaloneSerializationTest >> testSerializationVariableLayout [
	| object serialized materialized |
	"All Immediate classes are specially encoded, to have a test for every layout"
	object := Path root.
	
	self assert: object class classLayout class equals: VariableLayout.
	serialized := object soilSerialize.

	materialized := serialized soilMaterialize.
	self assert: materialized equals: object.
	self assert: materialized class equals: AbsolutePath.
	self assert: materialized class classLayout class equals: VariableLayout.
]

{ #category : #'tests-encoded-subclasses' }
SoilStandaloneSerializationTest >> testSerializationWeakArray [
	"WeakArray is a subclass of Array, make sure it works"

	| object serialized materialized |
	object := WeakArray new.
	serialized := object soilSerialize.
	
	"this is NOT serialized using TypeCodeArray"
	self deny: (serialized at: 1) equals: TypeCodeArray.

	materialized := serialized soilMaterialize.
	self assert: materialized equals: object
]

{ #category : #'tests-layouts' }
SoilStandaloneSerializationTest >> testSerializationWeakLayout [
	| object serialized materialized |
	"We use WeakArray as an exampe of a class with a WeakLayout"
	object := WeakArray with: 'String'.
	
	self assert: object class classLayout class equals: WeakLayout.
	serialized := object soilSerialize.

	materialized := serialized soilMaterialize.
	self assert: materialized equals: object.
	self assert: materialized class equals: WeakArray.
	self assert: materialized class classLayout class equals: WeakLayout.
]

{ #category : #'tests-layouts' }
SoilStandaloneSerializationTest >> testSerializationWordLayout [
	| object serialized materialized |
	"We use IntegerArray as an exampe of a class with a WordLayout but not specially encoded"
	object := IntegerArray new: 5 withAll: 2.
	
	self assert: object class classLayout class equals: WordLayout.
	serialized := object soilSerialize.

	materialized := serialized soilMaterialize.
	self assert: materialized equals: object.
	self assert: materialized class equals: IntegerArray.
	self assert: materialized class classLayout class equals: WordLayout.
]
