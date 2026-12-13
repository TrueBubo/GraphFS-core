// From group 10, Content and metadata.

contentService -> objectService "Commits content versions through"
chunking -> objectService "Creates chunk objects through"
tagService -> objectService "Commits tag changes through"
relationshipService -> objectService "Creates entities and reads both ends through"
contentService -> objectStore "Writes upload sessions to"
contentService -> bulkTransfer "Sends uploaded content to the other replicas with"
tagService -> indexRouter "Claims unique values in"
tagService -> localTagIndex "Finds one tag of an object with"
relationshipService -> twoPhaseCommit "Writes both ends atomically with"
