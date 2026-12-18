Extension { #name : #Mutex }

{ #category : #'*Soil-Core' }
Mutex >> soilIsOwned [
	"whether a process is inside #critical: now, the one asking included. Mutex has no such
	question in Pharo 11 to 14 (Pharo 15 has #owner); owner is its instance variable in all of them"
	^ owner notNil
]
