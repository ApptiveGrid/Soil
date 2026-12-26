"
I serialize an object graph: a root object and every object it reaches. I extend SoilBasicSerializer with collections, arbitrary objects, classes, compiled code and references.

Identity. Objects come to me through #soilSerialize:, which asks me to register them (#registerObject:ifAbsent:) and only then writes them with #soilBasicSerialize:. I add each object to my objectIdTable the first time I write it. When I reach it again I write an internal reference (its index in that table), so shared objects and cycles survive. The root goes in first.

The registry. My externalObjectRegistry knows the classes of what I write: an object of a user class starts with the index of its class's behavior description in the registry (#serializeBehaviorDescriptionFor:). The registry also decides which objects are not mine to write: those I write as external references, an index into its list of references, instead of embedding them.

Every object, the root included, is written as its #soilSerializationReplacement (which return self by default).

I am used in two ways:

Standalone, without a database. #soilSerialize and #soilSerializeOn: write anObject with a SoilStandaloneObjectRegistry. That registry takes no external references, so the whole graph is embedded; its list of class names is written in front of my bytes, and ByteArray>>#soilMaterialize reads both back. I have no transaction and no soil then. As with most serializers, the classes are assumed to be the same when reading as when writing.

	(Array with: 1 with: 'two') soilSerialize.

In a Soil database. I write one cluster, created by SoilTransaction>>#newSerializer, which sets the transaction and soil. The registry is the cluster version being written: the roots of other clusters become external references, and a proxy that was never loaded is written as one too, without loading it (#nextPutProxy:). Behavior descriptions are versioned, so objects can be read after their class has changed. I report each serialized object to soil's notification handler. The class is configurable (Soil>>#serializerClass); SoilGraphExportSerializer is one variant.

SoilMaterializer reads what I write.
"
Class {
	#name : #SoilSerializer,
	#superclass : #SoilBasicSerializer,
	#instVars : [
		'clusterRoot',
		'transaction',
		'objectIdTable',
		'externalObjectRegistry',
		'soil'
	],
	#category : #'Soil-Serializer-Serializer/Materializer'
}

{ #category : #accessing }
SoilSerializer >> externalObjectRegistry: anObject [

	externalObjectRegistry := anObject
]

{ #category : #initialization }
SoilSerializer >> initialize [ 
	super initialize.
	objectIdTable := SoilObjectTable new
]

{ #category : #writing }
SoilSerializer >> nextPutArray: anArray [ 
	self 
		nextPutByte: TypeCodeArray;
		nextPutLengthEncodedInteger: anArray size.
	1 to: anArray size do: [:i | 
		(anArray at: i) soilSerialize: self ].
]

{ #category : #writing }
SoilSerializer >> nextPutAssociation: anAssociation [ 
	self nextPutByte: TypeCodeAssociation.
	anAssociation key soilSerialize: self.
	anAssociation value soilSerialize: self.
]

{ #category : #writing }
SoilSerializer >> nextPutClass: aClass [ 

	self 
		nextPutByte: TypeCodeClass; 
		basicNextPutString: aClass name asString
]

{ #category : #writing }
SoilSerializer >> nextPutClassBinding: aBinding [
	"the last literal of a method. For a class it is a GlobalVariable, which is stored by name.
	For a metaclass it has no name, just the metaclass as the value. It can be a LiteralVariable,
	which does not store the value, so we always write an Association"
	aBinding key ifNotNil: [ ^ aBinding soilSerialize: self ].
	(nil -> aBinding value) soilSerialize: self
]

{ #category : #writing }
SoilSerializer >> nextPutCompiledBlock: aCompiledBlock [
	
	| bytecodesPlusTrailerSize |
	bytecodesPlusTrailerSize := aCompiledBlock size
	                            - aCompiledBlock initialPC + 1.

	self nextPutByte: TypeCodeCompiledBlock.
	self nextPutPathOfCompiledBlock: aCompiledBlock.
	self
		nextPutInteger: aCompiledBlock header;
		nextPutLengthEncodedInteger: bytecodesPlusTrailerSize.
	"literals
	the last one is the outer code. We do not store it, but where to find the block in the
	image, see #nextPutPathOfCompiledBlock:"

	1 to: aCompiledBlock numLiterals -1  do: [ :i | 
		(aCompiledBlock literalAt: i) soilSerialize: self ].
	
	"variable part"
	self nextPutBytesFrom: aCompiledBlock bytecodes
]

{ #category : #writing }
SoilSerializer >> nextPutCompiledMethod: aCompiledMethod [

	| bytecodesPlusTrailerSize |
	bytecodesPlusTrailerSize := aCompiledMethod size
	                            - aCompiledMethod initialPC + 1.

	self
		nextPutByte: TypeCodeCompiledMethod;
		nextPutInteger: aCompiledMethod header;
		nextPutLengthEncodedInteger: bytecodesPlusTrailerSize.
	"we store all literals"
	"LiteralVariable (and subclasses) do not store the value, we will re-lookup by name (or create an Undeclared) on materialization."
	1 to: aCompiledMethod numLiterals - 1 do: [ :i | 
		(aCompiledMethod literalAt: i) soilSerialize: self ].
	self nextPutClassBinding: (aCompiledMethod literalAt: aCompiledMethod numLiterals).
	"variable part, we do *not* store the sourcePointer for now"
	self nextPutBytesFrom: aCompiledMethod bytecodes
]

{ #category : #writing }
SoilSerializer >> nextPutDictionary: aDictionary [ 
	self 
		nextPutByte: TypeCodeDictionary;
		nextPutLengthEncodedInteger: aDictionary size.
	aDictionary keysAndValuesDo: [:key :value |
		key soilSerialize: self.
		value soilSerialize: self ]
]

{ #category : #registry }
SoilSerializer >> nextPutExternalReference: anInteger [
	self 
		nextPutByte: TypeCodeExternalReference; 
		nextPutLengthEncodedInteger: anInteger 
]

{ #category : #writing }
SoilSerializer >> nextPutIdentityDictionary: anIdentityDictionary [ 
	self 
		nextPutByte: TypeCodeIdentityDictionary;
		nextPutLengthEncodedInteger: anIdentityDictionary size.
	anIdentityDictionary keysAndValuesDo: [:key :value |
		key soilSerialize: self.
		value soilSerialize: self ]
]

{ #category : #writing }
SoilSerializer >> nextPutInternalReference: anInteger [ 
	self 
		nextPutByte: TypeCodeInternalReference; 
		nextPutLengthEncodedInteger: anInteger 
]

{ #category : #writing }
SoilSerializer >> nextPutMetaclass: aMetaclass [
	"stored with the name of its class, see #nextPutClass:"
	self
		nextPutByte: TypeCodeMetaclass;
		basicNextPutString: aMetaclass instanceSide name asString
]

{ #category : #writing }
SoilSerializer >> nextPutObjectType [
	self nextPutByte: TypeCodeObject 
]

{ #category : #writing }
SoilSerializer >> nextPutOrderedCollection: aCollection [ 
	self
		nextPutByte: TypeCodeOrderedCollection;
		nextPutLengthEncodedInteger: aCollection size.
	aCollection do: [:each | each soilSerialize: self ].
]

{ #category : #writing }
SoilSerializer >> nextPutPathOfCompiledBlock: aCompiledBlock [
	"store where the block is in the image: class, selector and the path in the method. With
	that the materializer can restore the outer code, needed for debugging and printing, but
	not for execution.
	A true announces it. Without it the header follows, which is always an integer: this is
	how all blocks were stored before"
	| path method |
	path := aCompiledBlock soilPathInMethod ifNil: [ ^ self ].
	method := aCompiledBlock method.
	self
		nextPutTrue: true;
		basicNextPutString: method methodClass instanceSide name utf8Encoded;
		nextPutByte: (method methodClass isClassSide ifTrue: [ 1 ] ifFalse: [ 0 ]);
		basicNextPutString: method selector utf8Encoded;
		basicNextPutString: path
]

{ #category : #writing }
SoilSerializer >> nextPutPersistentDictionary: aPersistentDictionary [ 
	self 
		nextPutByte: TypeCodePersistentDictionary;
		nextPutLengthEncodedInteger: aPersistentDictionary size.
	aPersistentDictionary keysAndValuesDo: [:key :value |
		key soilSerialize: self.
		value soilSerialize: self ]
]

{ #category : #writing }
SoilSerializer >> nextPutProcessorScheduler: aProcessorScheduler [ 
	self nextPutByte: TypeCodeProcessScheduler 
]

{ #category : #registry }
SoilSerializer >> nextPutProxy: aProxy [
	"A proxy is a reference that has not been read. Writing it as one is the whole point:
	resolving it first reads the cluster it points at, only to throw that object away
	again and write its id - one read per reference, every time an object is written back.

	If there is no registry, or it will not take the proxy, there is nothing to write a
	reference into and the object itself has to go in."
	| index |
	index := externalObjectRegistry
		ifNil: [ 0 ]
		ifNotNil: [ externalObjectRegistry indexOfExternalReference: aProxy ].
	index = 0 ifTrue: [ ^ aProxy soilRealObject soilSerialize: self ].
	self nextPutExternalReference: index
]

{ #category : #writing }
SoilSerializer >> nextPutSmalltalkImage: aCollection [ 
	self nextPutByte: TypeCodeSmalltalkImage
]

{ #category : #writing }
SoilSerializer >> nextPutSystemDictionary: aCollection [ 
	self nextPutByte: TypeCodeSystemDictionary 
]

{ #category : #writing }
SoilSerializer >> nextPutUUID: aUUID [
	"The Pharo 12+ branch uses UUID>>#uuidData, which Pharo 11 does not implement"
	<ignoreNotImplementedSelectors: #(uuidData)>
	| uuidData |
	uuidData := SystemVersion current major < 12 ifTrue: [ aUUID ] ifFalse: [ aUUID uuidData ].
	self 
		nextPutByte: TypeCodeUUID; 
		nextPutLengthEncodedInteger: uuidData size;
		nextPutBytesFrom: uuidData
]

{ #category : #writing }
SoilSerializer >> notSupportedError: anObject [ 
	Error signal: 'serialization of class ', anObject class name asString , ' is not supported'
]

{ #category : #registry }
SoilSerializer >> registerIndex: anIndex [ 
	externalObjectRegistry registerIndex: anIndex
]

{ #category : #registry }
SoilSerializer >> registerObject: anObject ifAbsent: aBlock [
	| index externalIndex |
	"one lookup for an object seen before: it becomes an internal reference"
	index := objectIdTable identityIndexOf: anObject.
	(index > 0) ifTrue: [
		self nextPutInternalReference: index.
		^ self ].
	objectIdTable isEmpty ifTrue: [
		"the cluster root is serialized first so we put it in the object table
		for later references. As the table was empty, later references to the
		cluster root will become an internal reference"
		objectIdTable addNew: anObject.
		^ aBlock value ].
	externalIndex := externalObjectRegistry
		ifNotNil: [ externalObjectRegistry indexOfExternalReference: anObject ]
		ifNil: [
			"if there is no external object repository we cannot
			resolve external objects, hence we treat them as
			internal. This might be too dangerous later and might
			be removed"
			0 ].
	(anObject ~~ clusterRoot and: [ externalIndex > 0 ])
		ifTrue: [
			self nextPutExternalReference: externalIndex ]
		ifFalse: [
			"we know from the lookup above that anObject is not in the table"
			objectIdTable addNew: anObject.
			soil ifNotNil: [  
				soil notificationHandler objectSerialized: anObject ].
			aBlock value ]
]

{ #category : #public }
SoilSerializer >> serializeBehaviorDescriptionFor: anObject [
	| index |
	index := externalObjectRegistry indexOfBehaviorDescription: anObject class.
	self nextPutObjectType.
	self nextPutLengthEncodedInteger: index.
	^ externalObjectRegistry behaviorDescriptionAt: index
]

{ #category : #public }
SoilSerializer >> serializeToBytes: anObject [ 

	^ (self stream: ByteArray new writeStream) 
		serialize: anObject

]

{ #category : #accessing }
SoilSerializer >> soil [

	^ soil
]

{ #category : #accessing }
SoilSerializer >> soil: anObject [

	soil := anObject
]

{ #category : #accessing }
SoilSerializer >> transaction [
	^ transaction 
]

{ #category : #accessing }
SoilSerializer >> transaction: aSOTransaction [ 
	transaction := aSOTransaction 
]

{ #category : #private }
SoilSerializer >> write: anObject [
	"Write anObject to the stream without answering a copy of what was written"

	| objectToSerialize |
	objectToSerialize := anObject soilSerializationReplacement.
	clusterRoot := objectToSerialize.
	clusterRoot soilSerialize: self.
	stream flush
]
