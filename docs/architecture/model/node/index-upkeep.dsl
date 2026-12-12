// Group 8, Index upkeep: what keeps the indexes healthy in the background: splitting and migrating
// chunks, converging their replicas, filling new indexes, and choosing which indexes to have.

group "8 Index upkeep" {

    chunkSplitMove = component "Chunk split and move" "Splits a hot chunk (a new node joins as a learner, catches up and takes half of the range), and migrates a chunk while new writes wait in its parent's buffer." "Kotlin" "Index upkeep,State machine" {
        properties {
            kind "state-machine"
            tests "IDX-05 IDX-06 IDX-17"
        }
    }

    indexReplication = component "Index replication" "Keeps the replicas of a chunk equal at the eventual level: adds and removes travel as CRDT operations, and anti-entropy finds the ones that were missed." "Kotlin" "Index upkeep,State machine" {
        properties {
            kind "state-machine"
            tests "IDX-07 IDX-08 I6"
        }
    }

    indexBuilder = component "Index builder" "Fills a new index from the tags already stored, as a background job; until it is done, queries scan where needed." "Kotlin" "Index upkeep,Service" {
        properties {
            kind "service"
            tests "IDX-13"
        }
    }

    indexAdvisor = component "Index advisor" "Watches access statistics: creates an index for a tag that queries keep scanning, if there is space, or recommends it to the operator, and drops automatic indexes that are no longer used." "Kotlin" "Index upkeep,Service" {
        properties {
            kind "service"
            tests "IDX-11 IDX-12"
            open "D9"
        }
    }

    indexAdvisor -> indexBuilder "Starts filling new indexes with"
}
