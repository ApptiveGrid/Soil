"
A SoilTransactionConsumed is signalled by every use of a transaction whose commit failed after it had written the entries
it held back for the object ids of new objects, see SoilDeferredKey. The commit had already put them into the index pages
and the journal of the transaction, and the transaction does not take them back, so it is not rolled back and not
repeated: it can only be aborted. The caller starts a new transaction and does the work again.

A commit that fails before that, a conflict for instance, leaves the transaction as it was and is not this error.
"
Class {
	#name : #SoilTransactionConsumed,
	#superclass : #SoilError,
	#category : #'Soil-Core-Error'
}
