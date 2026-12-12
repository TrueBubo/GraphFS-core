// Group 3, Algorithms: pure functions and data structures shared by the groups above. No I/O,
// no time, no messages: each can be built and tested from its description alone.

group "3 Algorithms" {

    hashRing = component "Hash ring" "Consistent hashing: maps a key's hash to the owners of the first tokens at or after it, skipping nodes so that the owners span racks and sites. Which node owns which token comes from Ring ownership." "Kotlin" "Algorithms,Pure" {
        properties {
            kind "pure"
            tests "IDX-01 IDX-17 MEM-13"
        }
    }

    crdt = component "CRDTs" "Observed-remove sets keyed by UUID (tags, index entries) and last-writer-wins registers, with a deterministic merge." "Kotlin" "Algorithms,Pure" {
        properties {
            kind "pure"
            tests "CON-05 IDX-08 CFG-04"
        }
    }

    sketches = component "Sketches" "Independent probabilistic structures, one file each: Bloom filter, invertible Bloom lookup table, count-min sketch, distinct-count estimator." "Kotlin" "Algorithms,Pure" {
        properties {
            kind "pure"
            tests "IDX-09 IDX-10 IDX-16 PLC-18"
        }
    }
}
