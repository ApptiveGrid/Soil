Class {
	#name : #SoilSignalTest,
	#superclass : #TestCase,
	#category : #'Soil-Core-Tests-Model'
}

{ #category : #helpers }
SoilSignalTest >> signalsEmittedDuring: aBlock [
	"Subscribe directly, as a MemoryLogger names its collected signals differently across Pharo versions"

	| signals |
	signals := OrderedCollection new.
	Beacon instance when: SoilSignal send: #add: to: signals.
	aBlock ensure: [ Beacon instance unsubscribe: signals ].
	^ signals
]

{ #category : #tests }
SoilSignalTest >> testAsSoilSignal [

	| target signal |
	target := Object new.
	signal := target asSoilSignal.
	self assert: signal class equals: SoilSignal.
	self assert: signal target identicalTo: target
]

{ #category : #tests }
SoilSignalTest >> testAsSoilSignalDoesNotEmit [

	self assertEmpty: (self signalsEmittedDuring: [ Object new asSoilSignal ])
]

{ #category : #tests }
SoilSignalTest >> testSoilEmit [

	| target signals |
	target := Object new.
	signals := self signalsEmittedDuring: [ target soilEmit ].
	self assert: signals size equals: 1.
	self assert: signals first class equals: SoilSignal.
	self assert: signals first target identicalTo: target
]
