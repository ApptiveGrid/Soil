"
I am signalled when an object is read from a transaction that was aborted. This is often a proxy that was kept after the abort: it still refers to its transaction. Read the object again in a new transaction.
"
Class {
	#name : #SoilTransactionAlreadyAborted,
	#superclass : #SoilError,
	#category : #'Soil-Core-Error'
}
