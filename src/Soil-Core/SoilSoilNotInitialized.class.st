"
I am signalled when a database is opened that has no directory for the segments. The database was not created, see Soil>>#initializeFilesystem, or the path is wrong.
"
Class {
	#name : #SoilSoilNotInitialized,
	#superclass : #SoilError,
	#category : #'Soil-Core-Error'
}
