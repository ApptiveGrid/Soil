"
I am signalled when an object is asked for by an index that a segment can not have: there is no object at the index, or it is not larger than zero. I am also signalled when a position to be stored in the object index is not larger than zero.

This is about the index of an object id (SoilObjectId), not about the indexes used by e.g. SoilIndexedDictionary, see SoilIndexNotFound.
"
Class {
	#name : #SoilIndexOutOfRange,
	#superclass : #SoilError,
	#category : #'Soil-Core-Error'
}
