"
I am signalled in two cases:
- there is no segment with the id
- the last object index of a segment would not grow. Object ids are never given out twice, so it must always be larger than the one in memory and the one on disk
"
Class {
	#name : #SoilInvalidSegmentIndex,
	#superclass : #SoilError,
	#category : #'Soil-Core-Error'
}
