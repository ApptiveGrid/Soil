"
NOTE: Deprecated ! 
Instead of using this class, create a SoilIndexedDictionary with a SoilBTree as a backend:

SoilIndexedDictionary newWithBackend: SoilBTree
"
Class {
	#name : #SoilBTreeDictionary,
	#superclass : #SoilIndexedDictionary,
	#category : #'Soil-Core-Index-Deprecated'
}

{ #category : #visiting }
SoilBTreeDictionary >> acceptSoil: aSoilVisitor [
	^ aSoilVisitor visitBTreeDictionary: self
]

{ #category : #initialization }
SoilBTreeDictionary >> initialize [ 
	<ignoreForCoverage> "class deprecated"
	super initialize.
	self createIndexWith: SoilBTree
]
