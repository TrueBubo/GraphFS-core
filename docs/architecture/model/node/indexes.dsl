// Group 7, Indexes: global indexes over tag values, one per tag key. The hash ring
// holds pointers to index chunks; the data is only in leaf chunks, which are objects with
// replicas of their own.

group "7 Indexes" {

    indexCatalog = component "Index catalog" "Which global indexes exist, one per tag key (values of every type, compared as BSON values), with their kind (B-tree, or an index kind behind the index SPI: vector, R-tree, or one a plugin adds), partitioning and level; kept as replicated cluster state." "Kotlin" "Indexes,Service" {
        properties {
            kind "service"
            tests "IDX-11 IDX-12 TAG-07 SEC-07"
        }
    }

    partitioning = component "Partitioning" "Maps an index key to a partition: by hash, by range, or by time bucket plus a hash prefix, so that ordered writes spread over many nodes. The time buckets come from the time-bucket store, read by the index router. Variants: hash, range, time buckets." "Kotlin" "Indexes,Pure,Variation point" {
        properties {
            kind "pure"
            variants "hash, range, time-buckets"
            tests "IDX-02 IDX-03 IDX-04"
        }
    }

    indexRouter = component "Index router" "The global index API: lookup, range, insert, delete. Finds the chunks of an index through its partitioning and the pointers on the hash ring, and sends each request only to their owners. Feeds committed tag changes into the indexes, and new objects and replica set changes into the inode index (ObjectId to GlobalInode)." "Kotlin" "Indexes,Service" {
        properties {
            kind "service"
            tests "IDX-01 IDX-02 IDX-03 IDX-04 IDX-17 I6"
        }
    }

    indexChunk = component "Index chunk" "One replicated leaf chunk of a global index, of any kind: entries keyed by (value, ObjectId, TagId) in value-type order, a Bloom filter and statistics. Unique values are claimed through the chunk's Raft group." "Kotlin" "Indexes,Service" {
        properties {
            kind "service"
            tests "IDX-16 TAG-04 TAG-05 TAG-06 TAG-08"
        }
    }

    btreeStore = component "B-tree store" "Ordered pages on the SSD for the entries of B-tree chunks." "Kotlin" "Indexes,Adapter" {
        properties {
            kind "adapter"
            library "LMDB"
            tests "IDX-02 STO-17"
        }
    }

    indexSpi = component "Index SPI" "The contract of an index kind: insert, delete and look up the entries of one chunk, plus the queries of that kind (nearest neighbours, rectangles, ...). Built-in kinds: vector and geo. Plugins add more through the plugin SPI." "Kotlin" "Indexes,Port,Variation point" {
        properties {
            kind "port"
            variants "vector, geo, plugin"
            tests "IDX-15"
        }
    }

    vectorIndex = component "Vector index" "Approximate nearest neighbours over vector tags, with a lighter, lower-recall index on nodes with little memory." "Kotlin" "Indexes,Adapter" {
        properties {
            kind "adapter"
            library "JVector"
            tests "QRY-10"
        }
    }

    geoIndex = component "Geo index" "An R-tree over geographic tag values for rectangle queries, also across the antimeridian." "Kotlin" "Indexes,Service" {
        properties {
            kind "service"
            tests "IDX-15"
        }
    }

    localTagIndex = component "Local tag index" "A hash index per held object from tag key to the tag's place in the list store, so one tag of an object is found in constant time; a Bloom filter answers misses." "Kotlin" "Indexes,Service" {
        properties {
            kind "service"
            tests "TAG-15"
        }
    }

    indexRouter -> indexCatalog "Reads index definitions from"
    indexRouter -> partitioning "Maps keys to partitions with"
    indexRouter -> indexChunk "Sends lookups and changes to"
    indexChunk -> btreeStore "Keeps B-tree entries in"
    indexChunk -> indexSpi "Keeps the entries of other index kinds through"
    vectorIndex -> indexSpi "Implements"
    geoIndex -> indexSpi "Implements"
}
