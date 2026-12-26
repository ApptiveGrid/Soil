"
I am the superclass of the errors that prevent a transaction from being committed. Catch me to handle every such failure in one place.

- SoilObjectHasConcurrentChange, and SoilIndexHasConcurrentChange for a key of an index: another transaction was faster. Do the work again in a new transaction
- SoilWriteOnReadOnlyTransaction: the transaction must not write. Trying again does not help
- SoilCommitRefused: an observer of the transaction refused the commit

SoilWriteOnReadOnlyTransaction can be signalled before the commit, too, when an object is marked as dirty or made a root.
"
Class {
	#name : #SoilCommitError,
	#superclass : #SoilError,
	#category : #'Soil-Core-Error'
}
