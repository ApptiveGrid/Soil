"
I am signalled by SoilTransaction>>#markDirty: when changes are tracked manually (SoilManualTrackingStrategy) and the transaction does not know the object as a root. Just roots have a record of their own that can be written. Mark the root of the cluster the object is part of, or make the object a root with #makeRoot:.
"
Class {
	#name : #SoilNotAClusterRoot,
	#superclass : #SoilError,
	#category : #'Soil-Core-Error'
}
