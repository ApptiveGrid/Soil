"
Signalled by SoilFileLockRegistry>>#unlockFrom:to:for: when there is no lock to give back. The lock has to match exactly: the same from, the same to and the same context as when it was taken. A range that is only a part of a lock is not found.
"
Class {
	#name : #SoilLockNotFound,
	#superclass : #Error,
	#category : #'Soil-File'
}
