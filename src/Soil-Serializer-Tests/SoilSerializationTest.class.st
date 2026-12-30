Class {
	#name : #SoilSerializationTest,
	#superclass : #TestCase,
	#instVars : [
		'soil',
		'transaction'
	],
	#pools : [
		'SoilTypeCodes'
	],
	#category : #'Soil-Serializer-Tests'
}

{ #category : #'tests-layouts' }
SoilSerializationTest >> materializeFromBytes: aByteArray [
	^ (transaction newPersistentClusterVersion 
		readFrom: aByteArray readStream)
		materializeObject 
]

{ #category : #'instance creation' }
SoilSerializationTest >> newMaterializer [
	^ transaction newMaterializer
]

{ #category : #'instance creation' }
SoilSerializationTest >> newSerializer [ 
	^ transaction newSerializer
]

{ #category : #'tests-layouts' }
SoilSerializationTest >> serializeToBytes: object [
	| bytes record |
	record := transaction newClusterVersion
		version: 1;
		object: object;
		serializeObject;
		yourself.
	transaction resetLastObjectIndexes.
	record initializeObjectIdsIn: transaction.
	bytes := record serialize.
	transaction commit.
	transaction := soil newTransaction.
	^ bytes
]

{ #category : #running }
SoilSerializationTest >> setUp [
	super setUp.
	SoilTypeCodes initialize.
	soil := (Soil path: 'soil-tests') destroy; initializeFilesystem.
	transaction := soil newTransaction
]

{ #category : #tests }
SoilSerializationTest >> testMaterializationWithReplacement [
	| object serialized materialized |
	object := SoilTestObject new 
		reference: (SoilReplacmentTestObject new 
			replaceOnMaterialization: SoilBaseTestObject new).	
				
	serialized := self serializeToBytes: object.

	materialized := self materializeFromBytes: serialized.
	self assert: materialized reference class  equals: SoilBaseTestObject 
]

{ #category : #tests }
SoilSerializationTest >> testMaterializationWithReplacementRoot [
	| object serialized materialized |
	object := SoilReplacmentTestObject new replaceOnMaterialization: SoilBaseTestObject new.
	serialized := self serializeToBytes: object.

	materialized := self materializeFromBytes: serialized.
	self assert: materialized class equals: SoilBaseTestObject 
]

{ #category : #'test-blocks' }
SoilSerializationTest >> testSerializationCleanBlockClosure [
	<compilerOptions: #(+ optionCleanBlockClosure)>
	| object serialized  materialized |
	object := [1+2].
	
	serialized := self serializeToBytes: object.
	materialized := self materializeFromBytes: serialized.
	self assert: materialized class equals: CleanBlockClosure.
	"and we can execute it!"
	self assert: materialized value equals: 3
]

{ #category : #'tests-layouts' }
SoilSerializationTest >> testSerializationCompiledMethodLayout [

	| object serialized materialized |
	"We use CompiledMethod as an exampe of a class with a CompiledMethodLayout"
	object := (OrderedCollection >> #do:) copy.

	self
		assert: object class classLayout class
		equals: CompiledMethodLayout.
	serialized := self serializeToBytes: object.
	materialized := self materializeFromBytes: serialized.

	self assert: materialized bytecodes equals: object bytecodes.
	self assert: materialized literals equals: object literals.
	self assert: materialized equals: object.
	self
		assert: materialized class classLayout class
		equals: CompiledMethodLayout
]

{ #category : #'tests-layouts' }
SoilSerializationTest >> testSerializationCompiledMethodLayoutCompiledBlock [
	| object serialized materialized |
	
 	object := [1+2 "clean block"] compiledBlock.

 	self assert: object class classLayout class equals: CompiledMethodLayout.
 	serialized := self serializeToBytes: object.

 	materialized := self materializeFromBytes: serialized.

	self assert: materialized bytecodes equals: object bytecodes.
 	self assert: materialized literals equals: object literals.
 	self assert: materialized class classLayout class equals: CompiledMethodLayout
]

{ #category : #'test-blocks' }
SoilSerializationTest >> testSerializationCompiledMethodLayoutCompiledBlockWithGlobal [
	| object serialized materialized |
 	"This tests CompiledBlock serialization"
 	object := [Object] compiledBlock.

 	self assert: object class classLayout class equals: CompiledMethodLayout.
 	serialized := self serializeToBytes: object.

 	materialized := self materializeFromBytes: serialized.
	
	self assert: object literals first identicalTo: materialized  literals first.

	self assert: materialized bytecodes equals: object bytecodes.
 	self assert: materialized literals equals: object literals.
 	self assert: materialized class classLayout class equals: CompiledMethodLayout
]

{ #category : #'test-blocks' }
SoilSerializationTest >> testSerializationConstantBlockClosure [
	| object serialized  materialized |
	object := [1].
	
	serialized := self serializeToBytes: object.
	materialized := self materializeFromBytes: serialized.
	self assert: materialized class name equals: #ConstantBlockClosure.
	"and we can execute it!"
	self assert: materialized value equals: 1.
	"the outer code is restored, from Pharo 13 on"
	self assert: materialized outerCode identicalTo: (SystemVersion current major < 13
		ifTrue: [ nil ]
		ifFalse: [ object outerCode ])
]

{ #category : #'tests-layouts' }
SoilSerializationTest >> testSerializationEphemeronLayout [

	| object serialized materialized |
	object := WeakKeyAssociation new.
	self assert: object class classLayout class equals: EphemeronLayout.
	
	serialized := self serializeToBytes: object.

	materialized := self materializeFromBytes: serialized.
	self assert: materialized equals: object.
	
	self assert: materialized class classLayout class equals: EphemeronLayout.
]

{ #category : #tests }
SoilSerializationTest >> testSerializationObject [
	| object serialized materialized |
	object := Object new.
	serialized := self serializeToBytes: object.
	self assert: serialized equals:  #[1 0 1 3 1 0 0 2 1 1].
	self assert: (serialized at: 5) equals: TypeCodeObject.

	materialized := self materializeFromBytes: serialized.
	self assert: materialized class equals: Object
]

{ #category : #'tests-twice' }
SoilSerializationTest >> testSerializationObjectEqualTwice [
	| object array serialized materialized |

	"try to serialize an object that references two objects that are equal"
	object := 'test'.
	array := {object. object copy}.

	serialized := self serializeToBytes: array.

	"First the Array"
	self assert: (serialized at: 7) equals: TypeCodeArray.
	"array of size 2"
	self assert: (serialized at: 8) equals: 2.
	materialized := self materializeFromBytes: serialized.
	self deny: array first identicalTo: array second.
	self assert:  array first equals: array second.
	"we do store the two strings correctly"
	self assert:  materialized first equals: object.
	self assert:  materialized first equals: materialized second.
	"non-identity is preserved"
	self deny: materialized first identicalTo: materialized second
]

{ #category : #tests }
SoilSerializationTest >> testSerializationObjectReferencingItsOwnClass [
	"the second instance is read while the first one is not complete, and refers back to it"
	| first second materialized |
	first := SoilTestClass1 new.
	second := SoilTestClass1 new.
	first one: second.
	second one: first.
	materialized := self materializeFromBytes: (self serializeToBytes: first).

	self assert: materialized one class equals: SoilTestClass1.
	self deny: materialized one identicalTo: materialized.
	self assert: materialized one one identicalTo: materialized
]

{ #category : #'tests-twice' }
SoilSerializationTest >> testSerializationObjectTwice [
	| object array serialized materialized |
	
	"try to serialize an object that references twice one simple object"
	object := Object new.
	array := {object . object}.

	serialized := self serializeToBytes: array.
	
	"First the Array"
	self assert: (serialized at: 9) equals: TypeCodeArray.
	"array of size 2"
	self assert: (serialized at: 10) equals: 2.
	"here the object ist stored (not tested)"
	"Then we get a reference to the second instance"
	self assert: (serialized at: 13) equals: TypeCodeInternalReference.
	materialized := self materializeFromBytes: serialized.
	self assert: array first identicalTo: array second.
	"identity is preserved"
	self assert: materialized first identicalTo: materialized second.
]

{ #category : #tests }
SoilSerializationTest >> testSerializationObjectWithTransient [
	| object serialized materialized |
	object := SoilTestClassWithTransient new.
	object one: 1; two: 2; three: 3.
	serialized := self serializeToBytes: object.
	materialized := self materializeFromBytes: serialized.
	self assert: materialized one equals: 1.
	self assert: materialized two isNil.
	self assert: materialized three equals: 3
]

{ #category : #tests }
SoilSerializationTest >> testSerializationObjectsOfSeveralClasses [
	"more than one instance of each class: the materializer reads the later instances of a class
	with what it found out for the first one"
	| objects materialized |
	objects := (1 to: 3) flatCollect: [ :i |
		{ (SoilTestClass1 new one: i).
		(SoilTestClassWithTransient new one: i; two: i; three: i * 10).
		(i @ (i + 1)).
		(Set with: i) } ].
	materialized := self materializeFromBytes: (self serializeToBytes: objects asArray).

	self assert: (materialized collect: [ :each | each class ]) equals: (objects collect: [ :each | each class ]) asArray.
	1 to: 3 do: [ :i | | offset |
		offset := i - 1 * 4.
		self assert: (materialized at: offset + 1) one equals: i.
		self assert: (materialized at: offset + 2) one equals: i.
		self assert: (materialized at: offset + 2) two isNil.
		self assert: (materialized at: offset + 2) three equals: i * 10.
		self assert: (materialized at: offset + 3) equals: i @ (i + 1).
		self assert: (materialized at: offset + 4) equals: (Set with: i) ]
]

{ #category : #'tests-hashed' }
SoilSerializationTest >> testSerializationSet [
	"Set uses the hash to find elements, this might be identity, which changes"

	| set object2 serialized materialized |
	set := Set new.
	object2 := SoilTestClass1 new.
	set add: object2.

	serialized := self serializeToBytes: set.
	materialized := self  materializeFromBytes: serialized.
	"rehashing fixes the Set but how to do?"
	"materialized rehash."
	self deny: materialized anyOne identicalTo: set.
	self assert: (materialized includes:  materialized anyOne)
]

{ #category : #'tests-encoded-subclasses' }
SoilSerializationTest >> testSerializationSoilPersistentDictionary [
	"SortedCollection is a subclass of OrderedCollection, make sure it works"

	| object serialized materialized |
	object := SoilPersistentDictionary new.
	serialized := self serializeToBytes: object.
	
	"this is serialized using TypeCodePersistentDictionary"
	self assert: (serialized at: 7) equals: TypeCodePersistentDictionary.

	materialized := self materializeFromBytes: serialized.
	self assert: materialized dict equals: object dict
]

{ #category : #'tests-encoded-subclasses' }
SoilSerializationTest >> testSerializationSortedCollection [
	"SortedCollection is a subclass of OrderedCollection, make sure it works"

	| object serialized materialized |
	object := SortedCollection new.
	serialized := self serializeToBytes: object.
	
	"this is NOT serialized using TypeCodeOrderedCollection"
	self deny: (serialized at: 1) equals: TypeCodeOrderedCollection.

	materialized := self materializeFromBytes: serialized.
	self assert: materialized equals: object
]

{ #category : #tests }
SoilSerializationTest >> testSerializationSortedCollectionWithSortBlock [
	"SortedCollection ixs a subclass of OrderedCollection, make sure it works"
	<compilerOptions: #(+ optionCleanBlockClosure)>

	| object serialized materialized |
	object := SortedCollection new sortBlock: [ :a :b | a > b ].
	serialized := self serializeToBytes: object.
	
	"this is NOT serialized using TypeCodeOrderedCollection"
	self deny: (serialized at: 1) equals: TypeCodeOrderedCollection.

	materialized := self materializeFromBytes: serialized.
	self assert: materialized class equals: object class.
	"not equal, as clean blocks are compared by identity, but the code is the same"
	self assert: materialized sortBlock compiledBlock bytecodes equals: object sortBlock compiledBlock bytecodes.	
]

{ #category : #'tests-encoded-subclasses' }
SoilSerializationTest >> testSerializationTTLAssociation [
	"TTLAssociation is a subclass of Association, make sure it works"

	| object serialized materialized |
	object := TTLAssociation key: #t value: 1.
	serialized := self serializeToBytes: object.
	
	"this is NOT serialized using TypeCodeAssociation"
	self deny: (serialized at: 1) equals: TypeCodeAssociation.

	materialized := self materializeFromBytes: serialized.
	self assert: materialized class equals: object class.
	self assert: materialized equals: object

]

{ #category : #'tests-encoded-subclasses' }
SoilSerializationTest >> testSerializationUUID [

	| object serialized materialized |
	object := UUID fromString: 'e42b03f8-3e9a-0d00-862e-bf1701b4bbce'.
	serialized := self serializeToBytes: object.
	
	self  assert: serialized equals: #[1 0 0 0 0 18 54 16 228 43 3 248 62 154 13 0 134 46 191 23 1 180 187 206].

	materialized := self materializeFromBytes: serialized.
	self assert: materialized equals: object
]

{ #category : #'tests-layouts' }
SoilSerializationTest >> testSerializationVariableLayout [
	| object serialized materialized |
	"All Immediate classes are specially encoded, to have a test for every layout"
	object := Path root.
	
	self assert: object class classLayout class equals: VariableLayout.
	serialized := self  serializeToBytes: object.

	materialized := self materializeFromBytes: serialized.
	self assert: materialized equals: object.
	self assert: materialized class equals: AbsolutePath.
	self assert: materialized class classLayout class equals: VariableLayout.
]

{ #category : #'tests-encoded-subclasses' }
SoilSerializationTest >> testSerializationWeakArray [
	"WeakArray is a subclass of Array, make sure it works"

	| object serialized materialized |
	object := WeakArray new.
	self assert: object class classLayout class equals: WeakLayout.
	serialized := self serializeToBytes: object.
	
	"this is NOT serialized using TypeCodeArray"
	self deny: (serialized at: 1) equals: TypeCodeArray.

	materialized := self materializeFromBytes: serialized.
	self assert: materialized equals: object.
	self assert: materialized class classLayout class equals: WeakLayout
]

{ #category : #'tests-layouts' }
SoilSerializationTest >> testSerializationWeakLayout [
	| object serialized materialized |
	"We use WeakArray as an exampe of a class with a WeakLayout"
	object := WeakArray with: 'String'.
	
	self assert: object class classLayout class equals: WeakLayout.
	serialized := self serializeToBytes: object.

	materialized := self  materializeFromBytes: serialized.
	self assert: materialized equals: object.
	self assert: materialized class equals: WeakArray.
	self assert: materialized class classLayout class equals: WeakLayout.
]

{ #category : #tests }
SoilSerializationTest >> testSerializationWithReplacement [
	| object serialized materialized |
	object := SoilTestObject new 
		reference: (SoilReplacmentTestObject new 
			replaceOnSerialization: SoilBaseTestObject new).	serialized := self serializeToBytes: object.

	materialized := self materializeFromBytes: serialized.
	self assert: materialized reference class  equals: SoilBaseTestObject 
]

{ #category : #tests }
SoilSerializationTest >> testSerializationWithReplacementRoot [
	| object serialized materialized |
	object := SoilReplacmentTestObject new replaceOnSerialization: SoilBaseTestObject new.
	serialized := self serializeToBytes: object.

	materialized := self materializeFromBytes: serialized.
	self assert: materialized class equals: SoilBaseTestObject 
]

{ #category : #'tests-layouts' }
SoilSerializationTest >> testSerializationWordLayout [
	| object serialized materialized |
	"We use IntegerArray as an exampe of a class with a WordLayout but not specially encoded"
	object := IntegerArray new: 5 withAll: 2.
	
	self assert: object class classLayout class equals: WordLayout.
	serialized := self serializeToBytes: object.

	materialized := self materializeFromBytes: serialized.
	self assert: materialized equals: object.
	self assert: materialized class equals: IntegerArray.
	self assert: materialized class classLayout class equals: WordLayout.
]
