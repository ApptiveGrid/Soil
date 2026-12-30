"
A SoilBehaviorDescription is a flat, versioned view of a class. It describes the shape that the instances had when they were serialized.

- Flat: it models the class with all instance variables, including those of the superclasses (what #allInstVarNames returns), but without the transient ones (see #soilTransientInstVars)
- Names, not offsets: objects are serialized in the order of instVarNames, and when the class has changed since, the values are matched by name

Together, this allows us to read data from disk even though the code was changed (e.g. the order of the instance variables, or variables moved in the hierarchy). The value of a variable that was removed is read and ignored, a variable that was added is nil. The layout is recorded, too: #compatibilityCheck: raises an error if instances can not be read with the layout that the class has now.

Descriptions are stored in the database as objects of their own, in the meta segment. When the shape of a class has changed, the next write of an instance stores a new version of the description. The older versions are kept, as records refer to the version they were written with. The description of SoilBehaviorDescription itself is predefined to break the recursion (see #meta).

Who creates the instances:

- Reading from the database: the stored versions are loaded once and cached in the SoilBehaviorRegistry, shared by all transactions
- Writing to the database: each transaction uses its own description of the current class (see SoilTransaction>>#behaviorDescriptionFor:)
- The standalone serializer stores just the names of the classes. The materializer creates descriptions for the classes as they are now in the image, without a version. Thus it can not read data if the shape of a class was changed

Instance variables:

- behaviorIdentifier: the name of the class
- instVarNames: the names of the persistent instance variables, in the order they are serialized
- classLayout: the name of the class of the layout, e.g. #FixedLayout
- version: starts with 1, nil if standalone
- objectId: the id of the description (transient)
- objectClass: cache for the class in the image (transient)
- current: cache for #isCurrent, does the description match the class in the image? nil if not yet checked (transient)
"
Class {
	#name : #SoilBehaviorDescription,
	#superclass : #Object,
	#instVars : [
		'instVarNames',
		'behaviorIdentifier',
		'objectId',
		'classLayout',
		'version',
		'objectClass',
		'current'
	],
	#category : #'Soil-Common-Model'
}

{ #category : #'instance creation' }
SoilBehaviorDescription class >> for: aClass [ 
	^ self basicNew 
		initializeFromBehavior: aClass
]

{ #category : #'instance creation' }
SoilBehaviorDescription class >> isSoilClusterRoot [ 
	^ true
]

{ #category : #accessing }
SoilBehaviorDescription class >> soilTransientInstVars [ 
	^ #( objectId objectClass current) 
]

{ #category : #converting }
SoilBehaviorDescription >> asSoilObjectId [
	^ objectId 
]

{ #category : #'object creation' }
SoilBehaviorDescription >> basicNew [
	current 
		ifNil: [self compatibilityCheck: self objectClass classLayout].
	^ self objectClass basicNew
]

{ #category : #'object creation' }
SoilBehaviorDescription >> basicNew: size [
	current
		ifNil: [self compatibilityCheck: self objectClass classLayout].
	^ self objectClass basicNew: size
]

{ #category : #versions }
SoilBehaviorDescription >> beFirstVersion [
	version := 1
]

{ #category : #accessing }
SoilBehaviorDescription >> behaviorIdentifier [ 
	^ behaviorIdentifier 
]

{ #category : #accessing }
SoilBehaviorDescription >> classLayout [
	^ classLayout
]

{ #category : #versions }
SoilBehaviorDescription >> clearCurrent [
	current := nil
]

{ #category : #versions }
SoilBehaviorDescription >> incrementVersion [ 
	version := version + 1
]

{ #category : #initialization }
SoilBehaviorDescription >> initializeFromBehavior: aClass [
	behaviorIdentifier := aClass soilBehaviorIdentifier.
	"we record only the persistent ivar names, in order"
	instVarNames := aClass soilPersistentInstVars.
	"we record the Layout to be able to detect if the layout changed"
	classLayout := aClass classLayout class name.
	"we are created for a class that is current in the system"
	current := true
]

{ #category : #accessing }
SoilBehaviorDescription >> instVarNames [

	^ instVarNames
]

{ #category : #testing }
SoilBehaviorDescription >> isCurrent [
	^ current ifNil: [current := self isMeta
		ifTrue: [
			"this assumption is only valid until SOBehaviorDescription changes
			shape itselt. But this is unlikely to be handled automatically"
			true ]
	ifFalse: [ self matchesBehavior: self objectClass ]]
]

{ #category : #testing }
SoilBehaviorDescription >> isFixedLayout [
	^ classLayout == #FixedLayout
]

{ #category : #testing }
SoilBehaviorDescription >> isMeta [
	^ behaviorIdentifier = self class name
]

{ #category : #testing }
SoilBehaviorDescription >> isVariableLayout [
	"WeakLayout and EphemeronLayout answer implement isVariable, too"

	^ classLayout == #VariableLayout or: [
		  classLayout == #WeakLayout or: [ classLayout == #EphemeronLayout ] ]
]

{ #category : #testing }
SoilBehaviorDescription >> matchesBehavior: aBehavior [
	(classLayout = aBehavior classLayout class name) ifFalse: [ ^ false ].
	(behaviorIdentifier = aBehavior soilBehaviorIdentifier) ifFalse: [ ^ false ].
	(instVarNames = aBehavior soilPersistentInstVars) ifFalse: [ ^ false ].
	^ true
]

{ #category : #testing }
SoilBehaviorDescription >> matchesDescription: description [
	(classLayout = description classLayout) ifFalse: [ ^ false ].
	(behaviorIdentifier = description behaviorIdentifier) ifFalse: [ ^ false ].
	(instVarNames = description instVarNames) ifFalse: [ ^ false ].
	^ true
]

{ #category : #'object creation' }
SoilBehaviorDescription >> newObjectWith: aSerializer [
	^ self objectClass classLayout soilBasicMaterialize: self with: aSerializer
]

{ #category : #accessing }
SoilBehaviorDescription >> objectClass [
	^ objectClass ifNil: [ 
		objectClass := Smalltalk at: behaviorIdentifier ]
]

{ #category : #accessing }
SoilBehaviorDescription >> objectId [
	^ objectId
]

{ #category : #accessing }
SoilBehaviorDescription >> objectId: aSOObjectId [
	objectId := aSOObjectId
]

{ #category : #printing }
SoilBehaviorDescription >> printOn: aStream [ 
	aStream << 'behavior: ' << behaviorIdentifier asString
]

{ #category : #comparing }
SoilBehaviorDescription >> soilSizeInMemory [
	"recursive #sizeInMemory for Soil. 
	Note: only works for some objects, e.g. SoilPersistentClusterVersion"
	^ self sizeInMemory 
		+ instVarNames soilSizeInMemory
		+ behaviorIdentifier soilSizeInMemory
		+ objectId soilSizeInMemory 
		+ classLayout soilSizeInMemory
		+ version soilSizeInMemory
		"objectClass is shared"
]

{ #category : #accessing }
SoilBehaviorDescription >> version [
	^ version
]

{ #category : #accessing }
SoilBehaviorDescription >> version: anObject [

	version := anObject
]
