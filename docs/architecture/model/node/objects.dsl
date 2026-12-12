// Group 9, Objects: anything with replicas of its own (a file, a directory, an entity, a chunk),
// its replicated state, and where it is now. See docs/data-model.md for ObjectId and GlobalInode.

group "9 Objects" {

    idAllocator = component "ID allocator" "Gives out ObjectIds: this node's NodeId and the next value of a counter kept in the superblock, reserved in blocks so that a crash never repeats one." "Kotlin" "Objects,Service" {
        properties {
            kind "service"
            tests "INO-07"
        }
    }

    objectStateMachine = component "Object state machine" "The replicated state of one object and the pure function that applies a command to it: the content, metadata and edges versions with compare-and-swap, tags, relationship ends, hierarchy edges, field locks, and the system tags it sets itself." "Kotlin" "Objects,Pure" {
        properties {
            kind "pure"
            tests "RFT-01 CON-08 CON-09 TAG-01 TAG-13 TAG-14 I4"
        }
    }

    objectService = component "Object service" "Creates, reads and deletes objects: picks replicas through the placement policy, starts the object's group, and sends commands to it at the object's consistency level." "Kotlin" "Objects,Service" {
        properties {
            kind "service"
            tests "PLC-01 PLC-06 TAG-12 CON-06 CON-07 CON-10"
        }
    }

    locator = component "Locator" "Finds where an object is now: the last known GlobalInode, redirects from the nodes it left (shortening chains and detecting cycles), and the object location index when the trail is lost." "Kotlin" "Objects,Service" {
        properties {
            kind "service"
            tests "INO-01 INO-02 INO-03 INO-04 INO-05 INO-08 CON-02"
            open "D1"
        }
    }

    objectService -> idAllocator "Gets new ObjectIds from"
    objectService -> locator "Finds the current holders of an object with"
}
