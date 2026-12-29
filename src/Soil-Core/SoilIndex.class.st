"
This is the abstract superclass for Soil Indexes. For now, we have two implementations: SoilBTree and SoilSkipList

Indexes 
	- are stored on disk in Pages (see SoilIndexPage) with a size of 4KB.
	- Implement a dictionary style API key-value
	
But note: the key is an integer created by calling #asIndexKeyOfSize:, the value is a ByteArray.

Access and Iteration over the index is implemented by the SoilIndexIterator (the index fowards every access there).

Indexes can be used stand alone or with a transaction of a database. This is the case when the index is used for a SoilIndexedDictionary
"
Class {
	#name : #SoilIndex,
	#superclass : #Object,
	#instVars : [
		'id',
		'store',
		'dirtyPages',
		'segment'
	],
	#category : #'Soil-Core-Index-Common'
}

{ #category : #adding }
SoilIndex >> addDirtyPage: aPage [
	"the last page wins: in one commit a free page can change and then be replaced by the
	page that uses it again. They have the same offset, but only the new one is to be written.
	Under the lock of the pages, because a transaction that reads a page can add it, too"
	self store critical: [ dirtyPages at: aPage offset put: aPage ]
]

{ #category : #adding }
SoilIndex >> addToFreePages: aPage [  
	| currentFreePage newFreePage |
	newFreePage := aPage asSoilFreePage.
	store pageAt: aPage offset put: newFreePage.
	currentFreePage := self firstFreePage
		ifNil: [ 
			"if there is no first free page yet make aPage the
			first free page"
			self headerPage firstFreePageIndex: newFreePage offset.
			self addDirtyPage: self headerPage.
			^ newFreePage ].
	"if there is a first free page start scanning from here for a
	free page that has room to store another free page"
	[ currentFreePage hasRoom ] whileFalse: [ 
		"if there is no room for the page to store and the current
		free page does not have a next pointer we make aPage the 
		next"
		currentFreePage next == 0 
			ifTrue: [
				currentFreePage next: newFreePage offset.
				self addDirtyPage: currentFreePage.
				^ newFreePage  ]
			ifFalse: [ currentFreePage := store pageAt: currentFreePage next ]].
	currentFreePage addPage: newFreePage.
	self addDirtyPage: currentFreePage.
	^ newFreePage 
]

{ #category : #'instance creation' }
SoilIndex >> allocatePage [
	| page |
	page := self newPage 
		version: self version;
		offset: (self nextFreePageIndex
			ifNil: [ self nextPageOffset ]).
	self store pageAt: page offset put: page.
	self addDirtyPage: page.
	^ page
]

{ #category : #accessing }
SoilIndex >> allowDuplicateKeys [
	self headerPage uniqueKeys: false 
]

{ #category : #private }
SoilIndex >> at: key [ 
	^ self 
		at: key 
		ifAbsent: [ KeyNotFound signalFor: key in: self ]
]

{ #category : #accessing }
SoilIndex >> at: aKeyObject add: anObject [

	self newIterator at: aKeyObject add: anObject
]

{ #category : #accessing }
SoilIndex >> at: anObject ifAbsent: aBlock [
	^ self find: anObject ifAbsent: aBlock
]

{ #category : #accessing }
SoilIndex >> at: aKeyObject put: anObject [
	<ignoreForCoverage>
	self
		deprecated: 'Please use #at:add:'
		transformWith: '`@receiver at: `@arg1 put: `@arg2' -> '`@receiver at: `@arg1 add: `@arg2'.
	self at: aKeyObject add: anObject 
]

{ #category : #accessing }
SoilIndex >> atIndex: anInteger [
	^ self newIterator atIndex: anInteger 
]

{ #category : #accessing }
SoilIndex >> basicAt: key add: anObject [
	^ self newIterator 
		basicAt: key 
		add: anObject 
]

{ #category : #accessing }
SoilIndex >> basicAt: key put: anObject [
	<ignoreForCoverage>
	self
		deprecated: 'Please use #basicAt:add:'
		transformWith: '`@receiver basicAt: `@arg1 put: `@arg2' -> '`@receiver basicAt: `@arg1 add: `@arg2'.
	^ self basicAt: key add: anObject 
]

{ #category : #removing }
SoilIndex >> basicRemoveKey: key [
	"Warning: Low level remove. If the page is empty after, the index will not work anymore, as we need minimal one key for search to work.
	Caller has to remove the empty page!"
	^ self
		basicRemoveKey: key 
		ifAbsent: [ KeyNotFound signalFor: key in: self ]
]

{ #category : #removing }
SoilIndex >> basicRemoveKey: key ifAbsent: aBlock [ 
	"Warning: Low level remove. If the page is empty after, the index will not work anymore, as we need minimal one key for search to work.
	Caller has to remove the empty page!"
	^ self subclassResponsibility
]

{ #category : #removing }
SoilIndex >> basicRemoveKey: key value: aValue [
		"Warning: Low level remove. If the page is empty after, the index will not work anymore, as we need minimal one key for search to work. Caller has to remove the empty page!"
	^ self basicRemoveKey: key value: aValue ifAbsent: nil
]

{ #category : #removing }
SoilIndex >> basicRemoveKey: key value: aValue ifAbsent: aBlock [ 
	^ self subclassResponsibility
]

{ #category : #removing }
SoilIndex >> cleanPage: page [
	page canBeRemoved ifFalse: [ ^self ].

	"swap the removed page with its free page counterpart in the dirty list of the index"
	self 
		removeDirtyPage: page;
		addDirtyPage: (self recyclePage: page)
]

{ #category : #removing }
SoilIndex >> cleanRemoved: aPage [
	aPage cleanRemovedIn: self
]

{ #category : #cleaning }
SoilIndex >> cleanUpToVersion: aNumberOrNil [ 
		SoilIndexCleaner new 
			index: self;
			readVersion: aNumberOrNil;
			clean.
]

{ #category : #'open/close' }
SoilIndex >> close [
	self store close.
	store := nil
]

{ #category : #private }
SoilIndex >> compact [ 
	"Rewrite index file without removed items"
	self rewriteUsing: [ :item | item ]
]

{ #category : #utilities }
SoilIndex >> decreaseSize [
	self headerPage decreaseSize.
	self addDirtyPage: self headerPage.
]

{ #category : #accessing }
SoilIndex >> dirtyPages [
	^ dirtyPages
]

{ #category : #enumerating }
SoilIndex >> do: aBlock [
	self newIterator do: aBlock
]

{ #category : #private }
SoilIndex >> find: key [ 
	^ self newIterator 
		find: key
]

{ #category : #private }
SoilIndex >> find: key ifAbsent: aBlock [
	^ self newIterator 
		find: key
		ifAbsent: aBlock
]

{ #category : #accessing }
SoilIndex >> first [
	^ self newIterator first
]

{ #category : #accessing }
SoilIndex >> first: anInteger [
	^ self newIterator first: anInteger
]

{ #category : #accessing }
SoilIndex >> firstFreePage [
	| index | 
	index := self headerPage firstFreePageIndex.
	^ index == 0 
		ifTrue: [ nil ]
		ifFalse: [ store pageAt: index ]
]

{ #category : #accessing }
SoilIndex >> firstPage [
	^ self headerPage
]

{ #category : #accessing }
SoilIndex >> flushCachedPages [
	store flushCachedPages
]

{ #category : #testing }
SoilIndex >> hasDirtyPages [
	^ dirtyPages isNotEmpty 
]

{ #category : #testing }
SoilIndex >> hasHeaderPage [
	^ self subclassResponsibility
]

{ #category : #accessing }
SoilIndex >> hasUniqueKeys [
	^ self headerPage uniqueKeys
]

{ #category : #accessing }
SoilIndex >> headerPage [
	^ self store headerPage
]

{ #category : #accessing }
SoilIndex >> id [

	^ id
]

{ #category : #accessing }
SoilIndex >> id: anObject [

	id := anObject
]

{ #category : #utilities }
SoilIndex >> increaseSize [
	self headerPage increaseSize.
	self addDirtyPage: self headerPage. 
]

{ #category : #accessing }
SoilIndex >> indexKey: aString [
	^ aString asIndexKeyOfSize: self keySize
]

{ #category : #initialization }
SoilIndex >> initialize [ 
	super initialize.
	dirtyPages := OrderedDictionary new
]

{ #category : #testing }
SoilIndex >> isBTree [
	^ self subclassResponsibility
]

{ #category : #testing }
SoilIndex >> isEmpty [
	^ self store headerPage isEmpty
]

{ #category : #testing }
SoilIndex >> isOpen [
	^ store isNotNil and: [ store isOpen ]
]

{ #category : #testing }
SoilIndex >> isPresentOnDisk [
	^ self subclassResponsibility
]

{ #category : #accessing }
SoilIndex >> keySize [
	^ self headerPage keySize
]

{ #category : #accessing }
SoilIndex >> keySize: anInteger [
	anInteger == 0 ifTrue: [ Error signal: 'keySize cannot be zero yet' ].
	self headerPage keySize: anInteger
]

{ #category : #accessing }
SoilIndex >> last [
	^ self newIterator last
]

{ #category : #accessing }
SoilIndex >> lastPage [
	^ self newIterator lastPage
]

{ #category : #public }
SoilIndex >> markAllDirty [ 
	store pages do: [ :page | self addDirtyPage: page ]
]

{ #category : #accessing }
SoilIndex >> maxLevel [
	"ignored, this allows to switch SkiList and BTree easily"
]

{ #category : #accessing }
SoilIndex >> maxLevel: anIntegeer [
	"ignored, this allows to switch SkiList and BTree easily"
]

{ #category : #'instance creation' }
SoilIndex >> newFileStore [
	^ SoilPagedFileIndexStore new
		index: self
]

{ #category : #utilities }
SoilIndex >> newIndexEntry [
	^ self newIndexEntryClass new
		maxLevel: self maxLevel;
		keySize: self keySize;
		valueSize: self valueSize;
		uniqueKeys: self uniqueKeys;
		yourself 

]

{ #category : #utilities }
SoilIndex >> newIndexEntryClass [
	self subclassResponsibility
]

{ #category : #'instance creation' }
SoilIndex >> newIterator [
	^ self subclassResponsibility
]

{ #category : #'instance creation' }
SoilIndex >> newPage [
	^ self subclassResponsibility
]

{ #category : #reindexing }
SoilIndex >> newPluggableRewriter [
	^ SoilPluggableIndexRewriter new 
		index: self
]

{ #category : #private }
SoilIndex >> nextFreePageIndex [ 
	| firstFreePage freePageIndex |
	firstFreePage := self firstFreePage ifNil: [ 
		^ nil ].
	^ firstFreePage hasFreePages 
		ifTrue: [ 
			freePageIndex := firstFreePage removeFirstIndex.
			self removePageWithIndexIfPresent: freePageIndex.
			self addDirtyPage: firstFreePage.
			freePageIndex  ] 
		ifFalse: [ 
			"if firstFreePage has a next pointer we set that as 
			new first free page. Next will return 0 if there is no
			next page"
			freePageIndex := firstFreePage next.
			self headerPage firstFreePageIndex: firstFreePage next.
			self removePageWithIndexIfPresent: firstFreePage offset.

			self addDirtyPage: self headerPage.
			firstFreePage offset ]
]

{ #category : #initialization }
SoilIndex >> nextPageOffset [
	| offset |
	offset := store nextPageOffset.
	self addDirtyPage: store headerPage.
	^ offset 
]

{ #category : #accessing }
SoilIndex >> pageAt: anInteger [ 
	^ self store pageAt: anInteger 
]

{ #category : #'instance creation' }
SoilIndex >> pageClass [
	^ self subclassResponsibility
]

{ #category : #accessing }
SoilIndex >> pageSize [
	^ 4 * 1024
]

{ #category : #accessing }
SoilIndex >> pages [
	^ self store pages
]

{ #category : #accessing }
SoilIndex >> persistentIndex [
	^ self 
]

{ #category : #'instance creation' }
SoilIndex >> readPageClassFrom: aStream [
	^ SoilIndexPage readPageClassFrom: aStream
]

{ #category : #'instance creation' }
SoilIndex >> readPageFrom: aStream [
	| page |
	page := (self readPageClassFrom: aStream) basicNew.
	"the header page reads its version from disk. So all pages 
	except the header page needs this to be set and they are 
	coming after the header page so version is already there"
	page isHeaderPage ifFalse: [
		page version: self version ].
	page 
		
		pageSize: self pageSize;
		initializeInIndex: self. 
	^ page readFrom: aStream 
]

{ #category : #accessing }
SoilIndex >> recomputeSize [
	"Count what the pages actually hold and make that this index's size. The counter is
	kept incrementally by #increaseSize and #decreaseSize, so it can drift away from the
	entries that are really there. Answers the new size.

	Slow: it walks the whole index. Meant for repairing a database, not for the hot path -
	#size answers the stored counter and stays cheap.

	The size is set on a copy of the header page that replaces it, as transactions can
	still use the page. No commit may run at the same time, see #critical: of Soil"
	| counted copyOnWrite |
	counted := self newIterator sizeViaIteration.
	copyOnWrite := self asCopyOnWrite.
	copyOnWrite headerPage size: counted.
	copyOnWrite addDirtyPage: copyOnWrite headerPage.
	copyOnWrite publishPages.
	^ counted
]

{ #category : #removing }
SoilIndex >> recyclePage: aPage [
	"the header stays untouched even it it gets empty"
	aPage isHeaderPage ifTrue: [ ^ aPage ].
	"remove page from chain of item pages"
	self removePage: aPage. 
	"add page to free list chain"
	^ self addToFreePages: aPage
]

{ #category : #removing }
SoilIndex >> removeDirtyPage: aPage [ 
	self store critical: [ dirtyPages removeKey: aPage offset ]
]

{ #category : #removing }
SoilIndex >> removeKey: key [

	"Pages can not be empty, we have to check for empty page up after every remove. This is very slow!
	NOTE: this is just used for tests, the Soil DB implements remove on the level of the Iterator which tags  entries as removed and cleans up empty pages on commit"
	^ self
		removeKey: key 
		ifAbsent: [ KeyNotFound signalFor: key in: self ]
]

{ #category : #removing }
SoilIndex >> removeKey: key ifAbsent: aBlock [

	"Pages can not be empty, we have to check for empty page up after every remove. This is very slow!
	NOTE: this is just used for tests, the Soil DB implements remove on the level of the Iterator which tags entries as removed and cleans up empty pages on commit"
	| return |
	return := self basicRemoveKey: key ifAbsent: aBlock.
	
	self dirtyPages copy do: [ :page |
		"we can remove all empty pages"
		(page isFreePage not and: [page isEmpty]) ifTrue: [  
				self cleanPage: page ] ].
	^return
]

{ #category : #removing }
SoilIndex >> removeKey: key value: aValue [

	"Pages can not be empty, we have to check for empty page up after every remove. This is very slow!
	NOTE: this is just used for tests, the Soil DB implements remove on the level of the Iterator which tags entries as removed and cleans up empty pages on commit"
	^ self
		removeKey: key 
		value: aValue
		ifAbsent: [ KeyNotFound signalFor: key in: self ]
]

{ #category : #removing }
SoilIndex >> removeKey: key value: value ifAbsent: aBlock [
	
	"Pages can not be empty, we have to check for empty page up after every remove. This is very slow!
	NOTE: this is just used for tests, the Soil DB implements remove on the level of the Iterator which tags entries as removed and cleans up empty pages on commit"
	| return |
	return := self basicRemoveKey: key value: value ifAbsent: aBlock.
	
	self dirtyPages copy do: [ :page |
		"we can remove all empty pages"
		(page isFreePage not and: [page isEmpty]) ifTrue: [  
				self cleanPage: page ] ].
	^return
]

{ #category : #removing }
SoilIndex >> removeKeyAll: key ifAbsent: aBlock [
	"we remove all the entries for key"
	| all |
	all := self at: key ifAbsent: [^ aBlock value].
	all do: [ :each | self basicRemoveKey: key value: each ifAbsent: aBlock ].
	^all
]

{ #category : #removing }
SoilIndex >> removePage: aPage [ 
	^ self subclassResponsibility
]

{ #category : #removing }
SoilIndex >> removePageWithIndexIfPresent: anInteger [ 
	(store includesPageAt: anInteger) ifTrue: [ 
		store removePageAt: anInteger ]
]

{ #category : #public }
SoilIndex >> reopen [
	self 
		close;
		open
]

{ #category : #enumerating }
SoilIndex >> reverseDo: aBlock [
	self newIterator reverseDo: aBlock
]

{ #category : #initialization }
SoilIndex >> rewriteUsing: aBlock [
	"write new index file and add all items. Use aBlock to 
	enable converting items"
	self newPluggableRewriter
		indexBlock: [ :idx | idx  ];
		itemBlock: aBlock;
		cleanRemoved;
		run
]

{ #category : #accessing }
SoilIndex >> segment [
	"the segment this index file belongs to, nil for an index used stand alone"
	^ segment
]

{ #category : #accessing }
SoilIndex >> segment: aSoilObjectSegment [
	segment := aSoilObjectSegment
]

{ #category : #accessing }
SoilIndex >> size [
	^ self headerPage size
]

{ #category : #accessing }
SoilIndex >> store [
	^ store ifNil: [ 
		store := self newFileStore ]
]

{ #category : #accessing }
SoilIndex >> store: anObject [
	anObject index: self.
	store := anObject
]

{ #category : #converting }
SoilIndex >> thePersistentInstance [
	^ self subclassResponsibility
]

{ #category : #accessing }
SoilIndex >> uniqueKeys [
	^ self headerPage uniqueKeys
]

{ #category : #accessing }
SoilIndex >> uniqueKeys: aBoolean [ 
	self headerPage uniqueKeys: aBoolean 
]

{ #category : #accessing }
SoilIndex >> valueSize [
	^ self headerPage valueSize
]

{ #category : #accessing }
SoilIndex >> valueSize: anInteger [
	self headerPage valueSize: anInteger
]

{ #category : #enumerating }
SoilIndex >> values [ 
	^ self newIterator values
]

{ #category : #accessing }
SoilIndex >> version [
	^ self headerPage version
]

{ #category : #writing }
SoilIndex >> writeContentsToDisk [
	self store writeContentsToDisk 
]
