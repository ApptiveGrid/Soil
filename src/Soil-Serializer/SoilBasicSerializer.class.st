"
I serialize a tree of simple objects: nil, booleans, numbers, characters, strings, symbols, byte arrays, dates and times. See the nextPut* methods in the ""writing"" protocol for exactly what I can write.

I do not track object identity. An object that is reached twice is written twice, and a cycle would never end, which is why I only handle values. In exchange I am fast, my output is compact, and I need nothing but a stream: no registry, no database. Soil uses me for plain values kept outside of a cluster, such as file header fields (SoilFileWithLayout).

Writing uses double dispatch: I send #soilBasicSerialize: to the object, which calls back the matching nextPut* method, which writes the type code and then the data.

	SoilBasicSerializer serializeToBytes: 42.

SoilBasicMaterializer reads what I write. SoilSerializer extends me to write whole object graphs.
"
Class {
	#name : #SoilBasicSerializer,
	#superclass : #SoilObjectCodec,
	#category : #'Soil-Serializer-Serializer/Materializer'
}

{ #category : #public }
SoilBasicSerializer class >> serializeToBytes: anObject [ 

	^ (self on: ByteArray new writeStream) 
		serialize: anObject

]

{ #category : #'writing - basic' }
SoilBasicSerializer >> basicNextPutString: aString [ 
	self
		nextPutLengthEncodedInteger: aString size;
		nextPutBytesFrom: aString
]

{ #category : #writing }
SoilBasicSerializer >> basicNextPutSymbol: aSymbol [ 
	self
		nextPutLengthEncodedInteger: aSymbol size;
		nextPutBytesFrom: aSymbol
]

{ #category : #'writing - basic' }
SoilBasicSerializer >> nextPutByte: anInteger [ 
	stream nextPut: anInteger
]

{ #category : #writing }
SoilBasicSerializer >> nextPutByteArray: aByteArray [
	self 
		nextPutByte: TypeCodeByteArray; 
		nextPutLengthEncodedInteger: aByteArray size;
		nextPutBytesFrom: aByteArray
]

{ #category : #'writing - basic' }
SoilBasicSerializer >> nextPutBytesFrom: aByteArray [
	stream soilNextBytesPutAll: aByteArray 

]

{ #category : #writing }
SoilBasicSerializer >> nextPutCharacter: aCharacter [
	self nextPutByte: TypeCodeCharacter.
	self nextPutLengthEncodedInteger: aCharacter asInteger
]

{ #category : #writing }
SoilBasicSerializer >> nextPutDate: aDate [ 
	self 
		nextPutByte: TypeCodeDate; 
		nextPutInteger: aDate julianDayNumber - 2415386; 
		nextPutInteger: ((aDate offset hours * 60) + aDate offset minutes)
]

{ #category : #writing }
SoilBasicSerializer >> nextPutDateAndTime: aDateAndTime [ 
	self 
		nextPutByte: TypeCodeDateAndTime; 
		nextPutInteger: aDateAndTime julianDayNumberUTC - 2415386; 
		nextPutLengthEncodedInteger: aDateAndTime secondsSinceMidnightUTC;
		nextPutLengthEncodedInteger: aDateAndTime nanoSecond;
		nextPutInteger: ((aDateAndTime offset hours * 60) + aDateAndTime offset minutes)
]

{ #category : #writing }
SoilBasicSerializer >> nextPutFalse: aBoolean [ 
	self nextPutByte: TypeCodeFalse 
]

{ #category : #writing }
SoilBasicSerializer >> nextPutFloat: aFloat [ 
	self
		nextPutByte: TypeCodeFloat;
		nextPutLengthEncodedInteger: (aFloat at: 1);
		nextPutLengthEncodedInteger: (aFloat at: 2)
]

{ #category : #writing }
SoilBasicSerializer >> nextPutFraction: aNumber [
	"we know that numerator and denominator are integers and that the denominator is positive.
	The length encoding has no sign, a negative numerator has its own type code"
	| numerator |
	numerator := aNumber numerator.
	numerator < 0
		ifTrue: [
			self
				nextPutByte: TypeCodeNegativeFraction;
				nextPutLengthEncodedInteger: 0 - numerator ]
		ifFalse: [
			self
				nextPutByte: TypeCodeFraction;
				nextPutLengthEncodedInteger: numerator ].
	self nextPutLengthEncodedInteger: aNumber denominator
]

{ #category : #writing }
SoilBasicSerializer >> nextPutInteger: anInteger [ 
	(anInteger < 0)
		ifTrue: [ self nextPutLargeNegativeInteger: anInteger ] 
		ifFalse: [ self nextPutLargePositiveInteger: anInteger ]
]

{ #category : #writing }
SoilBasicSerializer >> nextPutLargeNegativeInteger: anInteger [ 
	self 
		nextPutByte: TypeCodeNegativeInteger;
		nextPutLengthEncodedInteger: 0 - anInteger
]

{ #category : #writing }
SoilBasicSerializer >> nextPutLargePositiveInteger: anInteger [ 
	self 
		nextPutByte: TypeCodePositiveInteger;
		nextPutLengthEncodedInteger: anInteger
]

{ #category : #'writing - basic' }
SoilBasicSerializer >> nextPutLengthEncodedInteger: anInteger [ 
	"store length of integer encoded in a way that the presence of a
	most significant bit indicates that the next byte is part of
	the value"
	stream nextPutLengthEncodedInteger: anInteger 
]

{ #category : #writing }
SoilBasicSerializer >> nextPutNil: anUndefinedObject [ 
	self nextPutByte: TypeCodeUndefined 
]

{ #category : #writing }
SoilBasicSerializer >> nextPutScaledDecimal: aNumber [
	"we know that numerator, denominator and scale are SmallIntegers"
	self
		nextPutByte: TypeCodeScaledDecimal;
		nextPutInteger: aNumber numerator;
		nextPutLengthEncodedInteger: aNumber denominator;
		nextPutLengthEncodedInteger: aNumber scale 
]

{ #category : #writing }
SoilBasicSerializer >> nextPutString: aString [ 
	self
		nextPutByte: TypeCodeString;
		basicNextPutString: aString
]

{ #category : #writing }
SoilBasicSerializer >> nextPutSymbol: aSymbol [ 
	self
		nextPutByte: TypeCodeSymbol;
		basicNextPutSymbol: aSymbol
]

{ #category : #writing }
SoilBasicSerializer >> nextPutTime: aTime [ 
	self
		nextPutByte: TypeCodeTime;
		nextPutLengthEncodedInteger: aTime asSeconds;
		nextPutLengthEncodedInteger: aTime nanoSecond 
]

{ #category : #writing }
SoilBasicSerializer >> nextPutTrue: aBoolean [ 
	self nextPutByte: TypeCodeTrue 
]

{ #category : #writing }
SoilBasicSerializer >> nextPutWideString: aWideString [ 
	| buf |
	buf := self class encodeString: aWideString.
	self
		nextPutByte: TypeCodeWideString;
		nextPutLengthEncodedInteger: buf size;
		nextPutBytesFrom: buf
]

{ #category : #writing }
SoilBasicSerializer >> nextPutWideSymbol: aSymbol [
	| buf |
	buf := self class encodeString: aSymbol.
	self
		nextPutByte: TypeCodeWideSymbol;
		nextPutLengthEncodedInteger: buf size;
		nextPutBytesFrom: buf
]

{ #category : #private }
SoilBasicSerializer >> serialize: anObject [

	self write: anObject.
	^ stream contents
]

{ #category : #private }
SoilBasicSerializer >> write: anObject [
	"Write anObject to the stream without answering a copy of what was written"

	anObject soilBasicSerialize: self.
	stream flush
]
