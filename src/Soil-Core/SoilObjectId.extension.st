Extension { #name : #SoilObjectId }

{ #category : #'*Soil-Core' }
SoilObjectId >> asSoilObjectProxy [
	^ SoilObjectProxy basicNew 
		objectId: self
]

{ #category : #'*Soil-Core' }
SoilObjectId >> findReferencesIn: aDatabase [
	^ SoilReferenceFinder new
		soil: aDatabase;
		find: self;
		references 
]

{ #category : #'*Soil-Core' }
SoilObjectId >> hasKeyBytes [
	^ self isInitialized
]

{ #category : #'*Soil-Core' }
SoilObjectId >> isSoilKeyPart [
	"an id that has no index yet is no part of a key: it has neither bytes nor a number. SoilTransaction>>#keyPartOf: gives
	the part of an object that is new"
	^ self isInitialized
]

{ #category : #'*Soil-Core' }
SoilObjectId >> keyByteSize [
	^ 8
]

{ #category : #'*Soil-Core' }
SoilObjectId >> keyBytes [
	^ self asByteArray
]
