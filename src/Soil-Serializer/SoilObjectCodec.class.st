"
I am the abstract superclass of the Soil serializers and materializers. My subclasses turn objects into bytes and back. They are the format Soil stores its objects in, but they need no database: the Soil-Serializer package can be loaded and used on its own (Metacello group 'serializer').

I hold the stream that is written to or read from. Create an instance with #on: and a stream.

The format: every object starts with a one byte type code from the SoilTypeCodes pool, followed by its data. Integers such as sizes are written length encoded: seven bits per byte, the most significant bit saying that another byte follows.

On the class side I keep the character encoder used for wide strings and wide symbols (UTF-8 by default, see #characterEncoding:), along with #encodeString: and #decodeBytes:, which use it.

My subclasses come in pairs, one writer and one reader for each format:
- SoilBasicSerializer / SoilBasicMaterializer: a tree of simple values, without object identity
- SoilSerializer / SoilMaterializer: any object graph, with shared objects and cycles

To serialize a graph without a database:

	bytes := anObject soilSerialize.
	copy := bytes soilMaterialize.
"
Class {
	#name : #SoilObjectCodec,
	#superclass : #Object,
	#instVars : [
		'stream'
	],
	#classVars : [
		'CharacterEncoder'
	],
	#pools : [
		'SoilTypeCodes'
	],
	#category : #'Soil-Serializer-Serializer/Materializer'
}

{ #category : #accessing }
SoilObjectCodec class >> characterEncoder [

	^ CharacterEncoder
]

{ #category : #accessing }
SoilObjectCodec class >> characterEncoding: aString [
	CharacterEncoder := aString asZnCharacterEncoder 
]

{ #category : #convenience }
SoilObjectCodec class >> decodeBytes: aByteArray [ 
	^ CharacterEncoder decodeBytes: aByteArray
]

{ #category : #convenience }
SoilObjectCodec class >> encodeString: aString [ 
	^ CharacterEncoder encodeString: aString
]

{ #category : #'class initialization' }
SoilObjectCodec class >> initialize [
	<ignoreForCoverage>
	CharacterEncoder := #utf8 asZnCharacterEncoder
]

{ #category : #'instance creation' }
SoilObjectCodec class >> on: aStream [ 
	^ self new 
		stream: aStream 
]

{ #category : #accessing }
SoilObjectCodec >> stream: aStream [ 
	stream := aStream
]
