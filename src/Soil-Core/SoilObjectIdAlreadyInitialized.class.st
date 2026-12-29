"
I am signalled when an object id that has an index already should get a new one. This is an internal check: it would give an object a second identity.
"
Class {
	#name : #SoilObjectIdAlreadyInitialized,
	#superclass : #SoilError,
	#category : #'Soil-Core-Error'
}
