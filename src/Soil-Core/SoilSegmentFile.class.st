Class {
	#name : #SoilSegmentFile,
	#superclass : #SoilBinaryFile,
	#instVars : [
		'segment',
		'mutex'
	],
	#category : #'Soil-Core-Files'
}

{ #category : #testing }
SoilSegmentFile class >> isAbstract [
	<ignoreForCoverage>
	^ self == SoilSegmentFile
]

{ #category : #'open/close' }
SoilSegmentFile >> openStream [
	^ super openStream
		sizeReadBuffer: self readBufferSize;
		yourself
]

{ #category : #accessing }
SoilSegmentFile >> path [
	^ self subclassResponsibility
]

{ #category : #accessing }
SoilSegmentFile >> readBufferSize [
	"My files are read at random positions, and #position: discards what is in the read
	buffer. The buffer is filled for each read, so with the default of 64 KB reading the
	8 bytes of an index entry read up to 64 KB"
	^ 4096
]

{ #category : #accessing }
SoilSegmentFile >> segment: aSOObjectSegment [ 
	segment := aSOObjectSegment 
]

{ #category : #accessing }
SoilSegmentFile >> soil [
	^ segment soil
]
