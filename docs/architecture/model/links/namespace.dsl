// From group 11, Namespace.

pathResolver -> objectService "Reads hierarchy edges through"
namespaceOps -> objectService "Creates objects and changes edges through"
namespaceOps -> twoPhaseCommit "Changes the edges on both ends atomically with"
namespaceOps -> contentService "Duplicates content for a copy with"
deleteOps -> objectService "Deletes objects through"
