"
I am signalled by SoilDatabaseRecovery when a journal file ends within a transaction, e.g. after a crash while writing. I am internal: the recovery handles me for the last journal file. For any other file it signals SoilDatabaseIsInconsistent.
"
Class {
	#name : #SoilTruncatedRead,
	#superclass : #SoilError,
	#category : #'Soil-Core-Error'
}
