Extension { #name : #ZnBufferedReadWriteStream }

{ #category : #'*Soil-File' }
ZnBufferedReadWriteStream >> fileStream [
	^ writeStream fileStream
]

{ #category : #'*Soil-File' }
ZnBufferedReadWriteStream >> sizeReadBuffer: anInteger [
	"only the read buffer, #sizeBuffer: sets the one for writing, too"
	readStream sizeBuffer: anInteger
]
