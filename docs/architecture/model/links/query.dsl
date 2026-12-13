// From group 13, Query.

queryCoordinator -> accessStats "Records traversals and queries in"
stageRunner -> indexRouter "Starts from index lookups in"
stageRunner -> objectService "Expands along the edges of objects through"
stageRunner -> pathResolver "Starts from paths with"
stageRunner -> authz "Leaves out unreadable objects with"
functionRegistry -> indexRouter "Answers comparisons and nearest-neighbour calls with"
mergeSpill -> objectStore "Spills sorted runs to"
queryGuard -> clusterConfig "Reads limits and timeouts from"
