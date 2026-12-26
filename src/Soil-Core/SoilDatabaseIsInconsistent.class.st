"
I am signalled when the files of the database contradict each other in a way that a crash does not explain: the chain of versions of an object leads back to itself, or a truncated journal file is followed by another one.
"
Class {
	#name : #SoilDatabaseIsInconsistent,
	#superclass : #SoilError,
	#category : #'Soil-Core-Error'
}
