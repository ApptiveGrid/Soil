"
I am signalled by SoilControlFile when the new database version is not larger than the one in memory and the one on disk. This is an internal check: every commit has to increase the version. If just the version on disk is larger, something else wrote to the database.
"
Class {
	#name : #SoilInvalidDatabaseVersion,
	#superclass : #SoilError,
	#category : #'Soil-Core-Error'
}
