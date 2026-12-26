"
I am signalled when a database is opened that has another format version than the one this code writes (Soil class>>#databaseFormatVersion).

I am resumable: Soil>>#migrateDatabaseFormat opens the database by resuming me, and then migrates it, see SoilDatabaseMigration.
"
Class {
	#name : #SoilIncompatibleDatabaseFormat,
	#superclass : #SoilError,
	#category : #'Soil-Core-Error'
}

{ #category : #'private - testing' }
SoilIncompatibleDatabaseFormat >> isResumable [ 
	^ true 
]
