// From group 7, Indexes.

indexCatalog -> clusterConfig "Spreads index definitions with"
localTagIndex -> kvStore "Keeps its hash tables in"
localTagIndex -> sketches "Answers misses with a Bloom filter of"
localTagIndex -> changeFeed "Follows tag changes of held objects in"
indexRouter -> ringOwnership "Finds the owners of chunk pointers with"
indexRouter -> changeFeed "Takes committed tag changes, new objects and replica set changes from"
indexRouter -> timeBucketStore "Reads and records the time buckets of time-series indexes in"
indexChunk -> raftHost "Runs as a payload of its replica set's group in, and claims unique values through"
indexChunk -> sketches "Keeps a Bloom filter and statistics in"
btreeStore -> metadataStore "Keeps its pages in"
vectorIndex -> metadataStore "Keeps its graphs in"
geoIndex -> kvStore "Keeps R-tree pages in"
