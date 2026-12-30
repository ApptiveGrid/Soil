Class {
	#name : #SoilMacOSFileLockTest,
	#superclass : #TestCase,
	#category : #'Soil-File-Tests'
}

{ #category : #tests }
SoilMacOSFileLockTest >> testStructLayout [
	"The layout has to be the one of struct flock in sys/fcntl.h of macOS, where l_type and l_whence are short.
	This does not call the system, it can run on all platforms"

	| lock |
	self assert: SoilMacOSFileLock byteSize equals: 24.
	lock := SoilMacOSFileLock new.
	lock
		l_type: 3;
		l_whence: 2.
	"offsets 20 and 22 in C, counted from 0"
	self assert: (lock getHandle signedShortAt: 21) equals: 3.
	self assert: (lock getHandle signedShortAt: 23) equals: 2
]
