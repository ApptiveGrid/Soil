"
I materialize an object graph written by SoilSerializer. I extend SoilBasicMaterializer with collections, arbitrary objects, classes, compiled code and references.

Identity. I add every non-immediate object to objects as I create it (#registerObject:), and before I read its contents, so an internal reference (an index into that list) can be resolved even within a cycle. The order has to match the order SoilSerializer wrote them in: when you add a reading method, register the object where the serializer added it to its table.

The registry. An object of a user class starts with the index of a behavior description in my externalObjectRegistry (index 0 means a class). When the description is not the current one for its class, I note that the graph contains migrated objects (#clusterCanBeMigrated).

What I find out about a class with a fixed layout that did not change and has no transient instance variables, I find out for its first instance only: fixedClasses has the class at the index of its behavior description, and #newObject reads the later instances without asking for the description again. The indexes belong to the registry, so setting another registry forgets them.

I am used in two ways:

Standalone, without a database. ByteArray>>#soilMaterialize reads the class names written by #soilSerialize into a SoilStandaloneObjectRegistry and then the graph. There are no external references to resolve, and I have no transaction and no soil.

	(Array with: 1 with: 'two') soilSerialize soilMaterialize.

In a Soil database. I read one cluster, created by SoilTransaction>>#newMaterializer, which sets the transaction and soil. The registry is the cluster version being read. An external reference is an index into its list of references: I answer a proxy for it from the transaction, so the other cluster is only read when it is used. I report each materialized object to soil's notification handler.
"
Class {
	#name : #SoilMaterializer,
	#superclass : #SoilBasicMaterializer,
	#instVars : [
		'objects',
		'transaction',
		'externalObjectRegistry',
		'soil',
		'includesMigratedObjects',
		'fixedClasses'
	],
	#category : #'Soil-Serializer-Serializer/Materializer'
}

{ #category : #private }
SoilMaterializer >> behaviorDescriptionAt: anIndex [
	| behaviorDescription |
	anIndex = 0 ifTrue: [ ^ SoilBehaviorDescription meta ].
	behaviorDescription := externalObjectRegistry behaviorDescriptionAt: anIndex.
	^ externalObjectRegistry
		behaviorDescriptionWithObjectId: behaviorDescription objectId
		andVersion: behaviorDescription version
]

{ #category : #public }
SoilMaterializer >> behaviorDescriptionIsNotCurrent: aSoilBehaviorDescription [ 
	includesMigratedObjects := true
]

{ #category : #public }
SoilMaterializer >> behaviorVersionsUpTo: aDescription [ 
	^ transaction behaviorVersionsUpTo: aDescription 
]

{ #category : #accessing }
SoilMaterializer >> clusterCanBeMigrated [ 
	^ includesMigratedObjects 
]

{ #category : #accessing }
SoilMaterializer >> externalObjectRegistry: anObject [

	externalObjectRegistry := anObject.
	"the indexes of the classes are those of the registry"
	fixedClasses := Array new: 8
]

{ #category : #accessing }
SoilMaterializer >> indexAt: indexId [ 
	^ externalObjectRegistry indexAt: indexId
]

{ #category : #initialization }
SoilMaterializer >> initialize [ 
	super initialize.
	objects := OrderedCollection new.
	includesMigratedObjects := false
]

{ #category : #private }
SoilMaterializer >> isReadAsStored: aBehaviorDescription [
	"whether all instance variables of an instance were stored, in the order the class has
	them now, and nothing else.
	Compare the layouts before asking #isCurrent: once that is known, a description does not
	check anymore whether the layouts are compatible, see SoilBehaviorDescription>>#basicNew"
	| class |
	aBehaviorDescription isFixedLayout ifFalse: [ ^ false ].
	class := aBehaviorDescription objectClass.
	^ class classLayout class == FixedLayout and: [
		  aBehaviorDescription isCurrent and: [ class hasSoilTransientInstVars not ] ]
]

{ #category : #'instance creation' }
SoilMaterializer >> newObject [
	"Most objects have a fixed layout and a class that did not change. What there is to find
	out about such a class is found out once, for its first instance: fixedClasses has the
	class at the index of its behavior description"
	| index description |
	index := self nextLengthEncodedInteger.
	(index between: 1 and: fixedClasses size) ifTrue: [
		(fixedClasses at: index) ifNotNil: [ :class | ^ self nextInstanceOf: class ] ].
	description := self behaviorDescriptionAt: index.
	(self isReadAsStored: description) ifFalse: [ ^ description newObjectWith: self ].
	self registerFixedClass: description objectClass at: index.
	^ self nextInstanceOf: description objectClass
]

{ #category : #reading }
SoilMaterializer >> nextArray: aClass [ 
	| array |
	array := aClass new: self nextLengthEncodedInteger.
	self registerObject: array.
	1 to: array size do: [ :index | array at: index put: self nextSoilObject ].
	^ array
]

{ #category : #reading }
SoilMaterializer >> nextAssociation: aClass [ 
	| association |
	association := aClass basicNew.
	self registerObject: association.
	^association
		key: self nextSoilObject
		value: self nextSoilObject
]

{ #category : #reading }
SoilMaterializer >> nextByteArray: aClass [ 

	^ self registerObject: (super nextByteArray: aClass)

]

{ #category : #reading }
SoilMaterializer >> nextClass [
	^ Smalltalk 
		at: self basicNextString asSymbol 
		ifAbsent: nil
]

{ #category : #reading }
SoilMaterializer >> nextCompiledBlock11: aClass header: header [

 	| bytecodesSize compiledBlock |

 	bytecodesSize := self nextLengthEncodedInteger.
	
 	compiledBlock := aClass
 		newMethod: bytecodesSize
 		header: header.
	
	self registerObject: compiledBlock.

 	"first the literals
 	note: the outer code is not stored, see #nextCompiledBlock:"
 	1 to: compiledBlock numLiterals - 1 do: [:i | 
 				compiledBlock literalAt: i put: self nextSoilObject ].			
	self relookupLiteralVariablesOf: compiledBlock.

 	compiledBlock initialPC 
 		to: compiledBlock size
 		do: [ :index |
 			compiledBlock
 				at: index
 				put: self nextByte ].

 	^compiledBlock
]

{ #category : #reading }
SoilMaterializer >> nextCompiledBlock12: aClass header: header [

	"Only used on Pharo 12 and newer. Pharo 11 does not implement #basicNew:header:"
	<ignoreNotImplementedSelectors: #(basicNew:header:)>
	| bytecodesSize compiledBlock |
	bytecodesSize := self nextLengthEncodedInteger.

	compiledBlock := aClass basicNew: bytecodesSize header: header.

	self registerObject: compiledBlock.

	"first the literals
 	note: the outer code is not stored, see #nextCompiledBlock:"
	1 to: compiledBlock numLiterals - 1 do: [ :i |
	compiledBlock literalAt: i put: self nextSoilObject ].
	self relookupLiteralVariablesOf: compiledBlock.

	compiledBlock initialPC to: compiledBlock size do: [ :index |
	compiledBlock at: index put: self nextByte ].

	^ compiledBlock
]

{ #category : #reading }
SoilMaterializer >> nextCompiledBlock: aClass [
	| header imageBlock index compiledBlock |
	header := self nextSoilObject.
	"a true instead of the header: the block was stored with its place in the image, see
	SoilSerializer>>#nextPutPathOfCompiledBlock:"
	header == true ifTrue: [
		imageBlock := self nextCompiledBlockInImage.
		header := self nextSoilObject ].
	index := objects size + 1.
	"API changed from version 12 on"
	compiledBlock := SystemVersion current major < 12
		ifTrue: [ self nextCompiledBlock11: aClass header: header ]
		ifFalse: [ self nextCompiledBlock12: aClass header: header ].
	(imageBlock isNotNil and: [ compiledBlock soilHasSameCodeAs: imageBlock ])
		ifFalse: [ ^ compiledBlock ].
	"The code did not change: answer the block of the image, it knows its outer code. Just
	setting the outer code of the new block is not enough, as the outer code would not have
	that block in its literals"
	objects at: index put: imageBlock.
	^ imageBlock
]

{ #category : #reading }
SoilMaterializer >> nextCompiledBlockInImage [
	"answer the compiled block that is now at the place a block was stored from, or nil if
	the class, the method or the block is gone"
	| className isClassSide selector path class method |
	className := self basicNextString asByteArray utf8Decoded.
	isClassSide := self nextByte = 1.
	selector := self basicNextString asByteArray utf8Decoded.
	path := self basicNextString asByteArray.

	class := Smalltalk globals at: className asSymbol ifAbsent: [ ^ nil ].
	class isBehavior ifFalse: [ ^ nil ].
	isClassSide ifTrue: [ class := class classSide ].
	method := class compiledMethodAt: selector asSymbol ifAbsent: [ ^ nil ].
	method isCompiledMethod ifFalse: [ ^ nil ].
	^ method soilCompiledBlockAtPath: path
]

{ #category : #reading }
SoilMaterializer >> nextCompiledMethod11: aClass [

	"Only used on Pharo 11 and older. Newer Pharo versions do not implement CompiledMethod>>#trailer"
	<ignoreNotImplementedSelectors: #(trailer)>
 	| header bytecodesPlusTrailerSize compiledMethod |

 	header :=  self nextSoilObject.
 	bytecodesPlusTrailerSize := self nextLengthEncodedInteger.

 	compiledMethod := aClass
 		newMethod: bytecodesPlusTrailerSize
 		header: header.

	self registerObject: compiledMethod.

 	"first the literals"
	1 to: compiledMethod numLiterals do: [ :i |		
		compiledMethod literalAt: i put: self nextSoilObject ].
	
	"LiteralVariables have been restored as new instances pointing to nil, we now do a pass to re-lookup. We have to do this as a second pass as the last literal encodes the class name we have to use to re-lookup"
	self relookupLiteralVariablesOfMethod: compiledMethod.

 	"then the bytecodes, we ignore the trailer for now"
 	compiledMethod initialPC 
 		to: compiledMethod size - compiledMethod trailer size
 		do: [ :index |
 			compiledMethod
 				at: index
 				put: self nextByte ].
	
 	^compiledMethod
]

{ #category : #reading }
SoilMaterializer >> nextCompiledMethod12: aClass [

	"Only used on Pharo 12 and newer. Pharo 11 implements neither #basicNew:header: nor #trailerSize"
	<ignoreNotImplementedSelectors: #(basicNew:header: trailerSize)>
	| header bytecodesPlusTrailerSize compiledMethod |
	header := self nextSoilObject.
	bytecodesPlusTrailerSize := self nextLengthEncodedInteger.

	compiledMethod := aClass
		                  basicNew: bytecodesPlusTrailerSize
		                  header: header.

	self registerObject: compiledMethod.

	"first the literals"
	1 to: compiledMethod numLiterals do: [ :i |		
		compiledMethod literalAt: i put: self nextSoilObject ].
	
	"LiteralVariables have been restored as new instances pointing to nil, we now do a pass to re-lookup. We have to do this as a second pass as the last literal encodes the class name we have to use to re-lookup"
	self relookupLiteralVariablesOfMethod: compiledMethod.

	"then the bytecodes, we ignore the trailer for now"
	compiledMethod initialPC 
		to: compiledMethod size - CompiledMethod trailerSize 
		do: [ :index | compiledMethod at: index put: self nextByte ].

	^ compiledMethod
]

{ #category : #reading }
SoilMaterializer >> nextCompiledMethod: aClass [

 	"API changed from version 12 on"
 	^ SystemVersion current major < 12
		ifTrue: [self nextCompiledMethod11: aClass]
		ifFalse: [self nextCompiledMethod12: aClass]
]

{ #category : #reading }
SoilMaterializer >> nextDate: aClass [ 
	
	^ self registerObject: (super nextDate: aClass).
]

{ #category : #reading }
SoilMaterializer >> nextDateAndTime [ 
	^ self registerObject: super nextDateAndTime
]

{ #category : #reading }
SoilMaterializer >> nextDictionary: aClass [ 
	| size dict key |
	size := self nextLengthEncodedInteger.
	dict := aClass new: size.
	self registerObject: dict.
	size timesRepeat: [
		key := self nextSoilObject.
		dict at: key put: self nextSoilObject.
	].
	^dict
]

{ #category : #reading }
SoilMaterializer >> nextExternalReference [
	| index |
	index := self nextLengthEncodedInteger.
	^ transaction proxyForObjectId: (externalObjectRegistry referenceAt: index) 
]

{ #category : #reading }
SoilMaterializer >> nextFloat: aClass [ 
	| float |
	float := super nextFloat: aClass.
	"Boxedfloat is a normal object (needs to be registered), SmallFloat is immediate"
	float isImmediateObject ifFalse: [self registerObject: float].
	^ float
]

{ #category : #reading }
SoilMaterializer >> nextFraction: aClass [
	
	^ self registerObject: (super nextFraction: aClass).
]

{ #category : #reading }
SoilMaterializer >> nextInstanceOf: aClass [
	"see #isReadAsStored: for the classes this can read"
	| object |
	object := aClass basicNew.
	self registerObject: object.
	1 to: aClass instSize do: [ :index |
		object instVarAt: index put: self nextSoilObject ].
	^ object
]

{ #category : #reading }
SoilMaterializer >> nextInternalReference [
	| index |
	index := self nextLengthEncodedInteger.
	^ objects at: index
]

{ #category : #reading }
SoilMaterializer >> nextLargeNegativeInteger [
	| integer |
	"Large Integers are normal objects (need to be registered), small integers are immediate"
	integer := super nextLargeNegativeInteger.
	integer isImmediateObject ifFalse: [ self registerObject: integer].
	^ integer
]

{ #category : #reading }
SoilMaterializer >> nextLargePositiveInteger [
	| integer |
	integer := super nextLargePositiveInteger.
	integer isImmediateObject ifFalse: [ self registerObject: integer].
	^ integer
]

{ #category : #reading }
SoilMaterializer >> nextNegativeFraction: aClass [

	^ self registerObject: (super nextNegativeFraction: aClass)
]

{ #category : #reading }
SoilMaterializer >> nextOrderedCollection: aClass [ 
	| size collection |
	size := self nextLengthEncodedInteger.
	collection := aClass new: size.
	self registerObject: collection.
	size timesRepeat: [ collection addLast: self nextSoilObject ].
	^ collection
]

{ #category : #reading }
SoilMaterializer >> nextPersistentDictionary: aClass [ 
	| size dict key |
	size := self nextLengthEncodedInteger.
	dict := aClass new: size.
	self registerObject: dict.
	size timesRepeat: [
		key := self nextSoilObject.
		dict at: key put: self nextSoilObject.
	].
	^dict
]

{ #category : #reading }
SoilMaterializer >> nextScaledDecimal: aClass [

	^ self registerObject: (super nextScaledDecimal: aClass)

]

{ #category : #reading }
SoilMaterializer >> nextString [

	^ self registerObject: super nextString
]

{ #category : #reading }
SoilMaterializer >> nextTime [

	^ self registerObject: super nextTime
]

{ #category : #reading }
SoilMaterializer >> nextUUID: aClass [ 
	
	^ self registerObject: (super nextUUID: aClass)
]

{ #category : #reading }
SoilMaterializer >> nextWideString [

	^ self registerObject: super nextWideString 
]

{ #category : #private }
SoilMaterializer >> registerFixedClass: aClass at: anIndex [
	anIndex > fixedClasses size ifTrue: [
		fixedClasses := fixedClasses grownBy: (anIndex max: fixedClasses size) ].
	fixedClasses at: anIndex put: aClass
]

{ #category : #registry }
SoilMaterializer >> registerObject: anObject [
	soil ifNotNil: [  
		soil notificationHandler objectMaterialized: anObject ].
	objects add: anObject.
	^ anObject 
]

{ #category : #reading }
SoilMaterializer >> relookup: aLiteralVariable in: aClassOrNil [
	aClassOrNil ifNotNil: [
		(aClassOrNil lookupVar: aLiteralVariable name) ifNotNil: [ :found | ^ found ] ].
	^ aLiteralVariable soilRelookup
]

{ #category : #reading }
SoilMaterializer >> relookupLiteralVariablesOf: aCompiledBlock [
	"literal variables come back without their values. Unlike a method, a block is
	stored without the code it is in, so it has no class of its own to look them up
	in: each variable is looked up where it lives. The last literal, the outer code,
	is not stored"
	1 to: aCompiledBlock numLiterals - 1 do: [ :index | | literal |
		literal := aCompiledBlock literalAt: index.
		(literal isKindOf: LiteralVariable) ifTrue: [
			aCompiledBlock literalAt: index put: literal soilRelookup ] ]
]

{ #category : #reading }
SoilMaterializer >> relookupLiteralVariablesOfMethod: aCompiledMethod [
	"literal variables come back without their values. Each is looked up in the class of
	the method, which the last literal names, as the compiler would. A variable the
	class does not know, or every variable when the class is gone, is looked up where
	it lives, and is undeclared if that fails too (see LiteralVariable>>#soilRelookup)"
	| class |
	class := Smalltalk globals
		at: (aCompiledMethod literalAt: aCompiledMethod numLiterals) name
		ifAbsent: [ nil ].
	1 to: aCompiledMethod numLiterals do: [ :index | | literal |
		literal := aCompiledMethod literalAt: index.
		(literal isKindOf: LiteralVariable) ifTrue: [
			aCompiledMethod
				literalAt: index
				put: (self relookup: literal in: class) ] ]
]

{ #category : #accessing }
SoilMaterializer >> segment [ 
	^ externalObjectRegistry objectId segment 
]

{ #category : #accessing }
SoilMaterializer >> soil [

	^ soil
]

{ #category : #accessing }
SoilMaterializer >> soil: anObject [

	soil := anObject
]

{ #category : #accessing }
SoilMaterializer >> stream [
	^stream
]

{ #category : #accessing }
SoilMaterializer >> transaction [ 
	^ transaction
]

{ #category : #accessing }
SoilMaterializer >> transaction: aSOTransaction [ 
	transaction := aSOTransaction 
]
