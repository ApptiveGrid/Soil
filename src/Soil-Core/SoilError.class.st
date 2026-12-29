"
I am the abstract superclass of the errors of the Soil database. Catch me to handle any of them, or one of my subclasses for a specific case. Some methods still signal a plain Error, new code should not.

Opening, creating and claiming a database
- SoilDatabaseAlreadyPresent, SoilSoilNotInitialized, SoilIncompatibleDatabaseFormat
- SoilDatabaseNeedsRecovery, SoilDatabaseInMaintenance
- SoilDatabaseBusy, SoilDatabaseOwned, SoilGateClosed

Changing and committing
- SoilCommitError and its subclasses. SoilObjectHasConcurrentChange is the one to retry
- SoilNotAClusterRoot, SoilTransactionAlreadyAborted
- SoilKeyAlreadyPresent, SoilKeyNotPresent: a SoilIndexedCollection can not add or remove an element

Reading
- SoilUnreadableRecord: a record that can not be read, for a reason that is not one of my subclasses
- SoilObjectNotFound, SoilIndexOutOfRange, SoilInvalidSegmentIndex, SoilIndexNotFound: something that does not exist
- SoilDatabaseIsInconsistent: the files contradict each other

Export and import
- SoilIncompatibleExportFormat, SoilInvalidReplacement, SoilBehaviorShapeConflict

Everything else
- SoilUnsupportedError: something that Soil can not do. Use this before adding a new class
- SoilResidentError and SoilResidentsAlreadyLoaded, in the package Soil-Resident
- internal checks: SoilInvalidDatabaseVersion, SoilInvalidWriteVersion, SoilObjectIdAlreadyInitialized, SoilTruncatedRead, SoilUnknownRepairAction

Not my subclasses, as their packages are below Soil-Core and can be loaded without it: SoilSerializerError (Soil-Serializer), SoilAlreadyLocked and SoilLockNotFound (Soil-File). To catch them as well, they have to be named:

	[ ... ] on: SoilError, SoilSerializerError, SoilAlreadyLocked, SoilLockNotFound do: [ :error | ... ]
"
Class {
	#name : #SoilError,
	#superclass : #Error,
	#category : #'Soil-Core-Error'
}

{ #category : #testing }
SoilError class >> isAbstract [
	<ignoreForCoverage>
	^ self == SoilError
]
