"
Signalled when a range of a file cannot be locked because somebody else holds a conflicting lock.

There are two places it comes from, and the message text says which:

- SoilFileLockRegistry>>#addLock: when another context in this image holds the range ('cannot memory lock')
- SoilRangeLock>>#lockOn: when the operating system refuses the lock, normally because another process holds the range ('cannot file lock')

Locking never waits: whoever asks gets this error at once and decides whether to retry or give up.
"
Class {
	#name : #SoilAlreadyLocked,
	#superclass : #Error,
	#category : #'Soil-File'
}
