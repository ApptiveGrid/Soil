"
I am the abstract superclass of database format migrations. Each of my subclasses upgrades a database on disk from one database format version to the next (see Soil class>>#databaseFormatVersion and SoilControlFile>>#databaseFormatVersion).

Usage: open the database with Soil>>#migrateDatabaseFormat instead of #open. It resumes the SoilIncompatibleDatabaseFormat that opening an old database signals, picks the matching subclass with #migratesVersion: and sends it #migrate.

#migrate checks that the database is at the version the class migrates from, walks the database as a SoilVisitor so the subclass can rewrite what changed, and then writes the next version number to the control file.

To add a migration, create a subclass that answers the version it migrates from in class-side #migratesFormatVersion and overrides the visit methods it needs. Subclasses are found reflectively, never by name, which is why my class side answers true to #isUsed.
"
Class {
	#name : #SoilDatabaseMigration,
	#superclass : #SoilVisitor,
	#category : #'Soil-Core-Visitor'
}

{ #category : #testing }
SoilDatabaseMigration class >> isUsed [
	"Migrations are not referenced by name: Soil>>#migrateDatabaseFormat finds them
	reflectively via #migratesVersion:, which searches allSubclasses for the one
	matching the persisted database format version"
	^ true
]

{ #category : #accessing }
SoilDatabaseMigration class >> migratesFormatVersion [ 
	self subclassResponsibility 
]

{ #category : #testing }
SoilDatabaseMigration class >> migratesVersion: anInteger [ 
	^ self allSubclasses 
		detect: [ :each | each migratesFormatVersion = anInteger ]
]

{ #category : #actions }
SoilDatabaseMigration >> migrate [ 
	(soil control databaseFormatVersion = self class migratesFormatVersion) ifFalse: [ 
		self error: 'setup problem. this class cannot upgrade this soil instance' ]. 
	self visit: soil.
	soil control databaseFormatVersion: self class migratesFormatVersion + 1
]
