"
I am signalled by SoilTransaction>>#setWriteVersion: when the write version is not larger than the read version. This is an internal check for transactions that are set up from a journal.
"
Class {
	#name : #SoilInvalidWriteVersion,
	#superclass : #SoilError,
	#category : #'Soil-Core-Error'
}
