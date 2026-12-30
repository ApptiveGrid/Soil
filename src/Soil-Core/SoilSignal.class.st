"
I am the Beacon signal Soil uses to report what it is doing, for example opening, closing, backup or recovery. I wrap the reported object, usually a String, as my target.

Code in Soil should not create me directly but send #emit: to the database (see Soil>>#emit:). It adds the name of the database, and embedders can override it to collect the reports elsewhere.

To see the signals, start a logger for me:

```
TranscriptLogger new
	runFor: SoilSignal
	during: [ (SoilSignal on: 'something happened') databaseName: 'example'; emit ]
```

Any object can be wrapped with #asSoilSignal, or wrapped and emitted with #soilEmit. These do not set a database name.

Instance Variables
	databaseName:	name of the database that reports, nil if not known
	id:		number of the signal, counted from 1 since image startup. Printed modulo 1000
	message:	optional text printed before the target. Prefer #on: over #emit:, which only sets the message and leaves the target nil
"
Class {
	#name : #SoilSignal,
	#superclass : #WrapperSignal,
	#instVars : [
		'message',
		'id',
		'databaseName'
	],
	#classVars : [
		'IdCounter'
	],
	#category : #'Soil-Core-Model'
}

{ #category : #initialization }
SoilSignal class >> initialize [
	IdCounter := 0.
	self environment 
		at: #SessionManager 
		ifPresent: [ :manager | manager default registerUserClassNamed: self name ]
		ifAbsent: [ Smalltalk addToStartUpList: self ]
]

{ #category : #'system startup' }
SoilSignal class >> nextId [
	^ IdCounter := IdCounter + 1
]

{ #category : #'system startup' }
SoilSignal class >> startUp [
	IdCounter := 0
]

{ #category : #accessing }
SoilSignal >> databaseName [
	^ databaseName
]

{ #category : #accessing }
SoilSignal >> databaseName: anObject [
	databaseName := anObject
]

{ #category : #'instance creation' }
SoilSignal >> emit: aString [ 
	message := aString.
	self emit
]

{ #category : #initialization }
SoilSignal >> initialize [ 
	super initialize.
	id := self nextId
]

{ #category : #accessing }
SoilSignal >> message [
	^ message
]

{ #category : #accessing }
SoilSignal >> message: anObject [
	message := anObject
]

{ #category : #initialization }
SoilSignal >> nextId [
	^ self class nextId
]

{ #category : #printing }
SoilSignal >> printOneLineOn: stream [
	self timestamp printYMDOn: stream.
	stream space.
	self timestamp rounded printHMSOn: stream.
	stream space.
	id \\ 1000 printOn: stream base: 10 length: 3 padded: true.
	stream space.
	self processId printOn: stream base: 10 length: 6 padded: true.
	stream space.
	databaseName ifNotNil: [ 
		stream << (databaseName asString padRightTo: 24).
		stream space ].
	message ifNotNil: [  
		message printOn: stream.
		stream space ].
	self printOneLineContentsOn: stream
]

{ #category : #printing }
SoilSignal >> processId [
	^ Processor activeProcess hash \\ 999999
]
