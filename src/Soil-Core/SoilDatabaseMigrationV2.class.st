"
I migrate a database from format version 1 to version 2.

Format version 2 brought index version 3, which adds back links to pages. Old and new pages cannot be mixed, so I compact every index (and the behavior registry index), which reads the old format and writes the new one. The journal stays as it is.
"
Class {
	#name : #SoilDatabaseMigrationV2,
	#superclass : #SoilDatabaseMigration,
	#category : #'Soil-Core-Visitor'
}

{ #category : #accessing }
SoilDatabaseMigrationV2 class >> migratesFormatVersion [
	^ 1
]

{ #category : #visiting }
SoilDatabaseMigrationV2 >> visitDatabaseJournal: aSoilJournal [ 
	"we don't need to go into the journal"
]

{ #category : #visiting }
SoilDatabaseMigrationV2 >> visitIndex: anIndex [ 
	"for version 2 of the database the indexes change to version 3 which is not 
	backward compatible. It introduced back links for pages so that a mixed 
	version of pages is not possible. But the mechanics for migrating is still 
	doing a compact which reads the index in its old format and writes the new
	one"
	super visitIndex: anIndex.
	anIndex compact.
]

{ #category : #visiting }
SoilDatabaseMigrationV2 >> visitSoil: aSoil [ 
	super visitSoil: aSoil.
	aSoil behaviorRegistry index compact
]
