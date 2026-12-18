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
	"but otherCode is nil, we need to improve that somehow"
	self assert: materialized outerCode isNil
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
	"not yet equal as the blocks have wrong outerCode, but ok for execution"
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
