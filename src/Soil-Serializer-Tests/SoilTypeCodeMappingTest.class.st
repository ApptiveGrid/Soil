"
I test that every materializer class has its own table of type codes.
"
Class {
	#name : #SoilTypeCodeMappingTest,
	#superclass : #TestCase,
	#pools : [
		'SoilOtherTestTypeCodes',
		'SoilTestTypeCodes'
	],
	#category : #'Soil-Serializer-Tests'
}

{ #category : #helpers }
SoilTypeCodeMappingTest >> bytesWithPrivateTypeCode [
	^ (ByteArray with: TypeCodeFirst) , (SoilBasicSerializer serializeToBytes: 42)
]

{ #category : #tests }
SoilTypeCodeMappingTest >> testInitializingTheTypeCodesKeepsAddedTypeCodes [
	SoilTypeCodes initialize.
	self
		assert: (SoilTypeCodeTestMaterializer materializeFromBytes: self bytesWithPrivateTypeCode)
		equals: #first -> 42
]

{ #category : #tests }
SoilTypeCodeMappingTest >> testInitializingTheTypeCodesRebuildsTheTables [
	| before |
	before := SoilTypeCodeTestMaterializer typeCodeMapping.
	self assert: SoilTypeCodeTestMaterializer typeCodeMapping identicalTo: before.
	SoilTypeCodes initialize.
	self deny: SoilTypeCodeTestMaterializer typeCodeMapping identicalTo: before
]

{ #category : #tests }
SoilTypeCodeMappingTest >> testSameTypeCodeInTwoMaterializers [
	"both are used in the same image, each reads the code its own way"
	self assert: TypeCodeFirst equals: TypeCodeOther.
	self
		assert: (SoilTypeCodeTestMaterializer materializeFromBytes: self bytesWithPrivateTypeCode)
		equals: #first -> 42.
	self
		assert: (SoilOtherTypeCodeTestMaterializer materializeFromBytes: self bytesWithPrivateTypeCode)
		equals: #other -> 42
]

{ #category : #tests }
SoilTypeCodeMappingTest >> testSubclassReadsTheInheritedTypeCodes [
	| bytes |
	bytes := SoilBasicSerializer serializeToBytes: 'hello'.
	self assert: (SoilTypeCodeTestMaterializer materializeFromBytes: bytes) equals: 'hello'
]

{ #category : #tests }
SoilTypeCodeMappingTest >> testTypeCodeOfASubclassIsUnknownToItsSuperclass [
	"build the table of the subclass first: it must not add to the one of its superclass"
	SoilTypeCodeTestMaterializer typeCodeMapping.
	self
		should: [ SoilMaterializer materializeFromBytes: self bytesWithPrivateTypeCode ]
		raise: Error
		withExceptionDo: [ :error |
			self
				assert: error messageText
				equals: 'cannot find type code for ' , TypeCodeFirst asString ]
]
