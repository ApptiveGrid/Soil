"
I am signalled by Soil>>#initializeFilesystem when the directory for the new database is not empty. Usually there is a database already: use #open for it, or #destroy to delete it first. #destroy deletes everything in the directory.
"
Class {
	#name : #SoilDatabaseAlreadyPresent,
	#superclass : #SoilError,
	#category : #'Soil-Core-Error'
}
