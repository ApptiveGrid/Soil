Class {
	#name : #SoilIndexCleaner,
	#superclass : #Object,
	#instVars : [
		'index',
		'readVersion'
	],
	#category : #'Soil-Core-Model'
}

{ #category : #testing }
SoilIndexCleaner >> canDiscardOldState: aPage [ 
	"if no transaction is in parallel or has a read version old enough
	we can discard removed items from a page"
	^ readVersion isNil or: [ readVersion >= aPage lastTransaction ]
]

{ #category : #cleaning }
SoilIndexCleaner >> clean [ 
	"clean all pages first because the cleaning could produce new pages
	that need to be written"
	self 
		cleanPages;
		writePages
]

{ #category : #cleaning }
SoilIndexCleaner >> cleanPage: page in: copyOnWrite [
	
	page canBeRemoved 
		ifTrue: [ 
			"the free page has the offset of the removed page, so it takes 
			its place in the dirty list"
			copyOnWrite addDirtyPage: (copyOnWrite recyclePage: page) ]
		ifFalse: [ 
			"just clean the page"
			copyOnWrite 
				cleanRemoved: page;
				addDirtyPage: page ]
]

{ #category : #cleaning }
SoilIndexCleaner >> cleanPages [
	"clean copies of the pages and replace the pages of the index with them, as a commit
	does. Transactions can still use the pages of the index. The copies keep the last
	transaction, as cleaning changes nothing a transaction can see"
	| pages copyOnWrite |
	pages := self dirtyPages.
	(pages anySatisfy: [ :page | self needsCleaning: page ]) ifFalse: [ ^ self ].
	copyOnWrite := index asCopyOnWrite.
	pages do: [ :each | | page |
		page := copyOnWrite pageAt: each offset.
		(self needsCleaning: page) ifTrue: [ 
			self cleanPage: page in: copyOnWrite ] ].
	copyOnWrite publishPages
]

{ #category : #accessing }
SoilIndexCleaner >> dirtyPages [
	^ index store critical: [ index dirtyPages values ]
]

{ #category : #accessing }
SoilIndexCleaner >> index: aSoilSkipList [ 
	index := aSoilSkipList
]

{ #category : #testing }
SoilIndexCleaner >> needsCleaning: aPage [
	"if no transaction needs old state and the page needs cleaning"
	^ aPage needsCleanup and: [ self canDiscardOldState: aPage ]
]

{ #category : #accessing }
SoilIndexCleaner >> readVersion: anUndefinedObject [ 
	readVersion := anUndefinedObject
]

{ #category : #writing }
SoilIndexCleaner >> writePages [
	self dirtyPages do: [ :page | 
		page needsWrite ifTrue: [ 
			index store writePage: page ].
		"pages at this point could still need cleanup"
		page isDirty ifFalse: [ 
			index removeDirtyPage: page ] ]
]
