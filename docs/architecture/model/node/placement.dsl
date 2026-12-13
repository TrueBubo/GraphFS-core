// Group 6, Placement: where replicas live, and copying them there. The adaptive placer is the
// algorithm of FileBalancing (FileBalancing/README.md), run by each node on its own objects. It
// is the only placer: the baseline that never migrates is the same placer with migrations off.

group "6 Placement" {

    adaptivePlacer = component "Adaptive placer" "Decides where replicas go, on physical nodes, with the distributed placer of FileBalancing. A new object or a repair gets k targets, each the less loaded of two random nodes, spread over racks and sites, near a given object if asked, with the object's metadata on the same nodes as its content. Then it migrates replicas by decayed pair weights in a count-min sketch, rent-or-buy debts and the distance rows of requesters, pulling the pair weights of an object's other replicas first and keeping every node within (1 + slack) of its share. Migrations can be turned off in the cluster config, for the baseline and for tests of other groups." "Kotlin" "Placement,State machine" {
        properties {
            kind "state-machine"
            tests "PLC-01 PLC-02 PLC-07 PLC-08 PLC-09 PLC-10 PLC-11 PLC-12 PLC-13 PLC-14 PLC-16 PLC-17 PLC-19 PLC-20 PLC-21"
        }
    }

    accessStats = component "Access statistics" "Records traversals between objects and queries per index and tag key, with decay, for the placer, the index advisor and monitoring. Only queries of users with the placement role count towards placement." "Kotlin" "Placement,Service" {
        properties {
            kind "service"
            tests "QRY-11 IDX-11 PLC-16 PLC-17"
        }
    }

    repair = component "Repair" "Watches the replicas of the objects whose groups this node leads: a holder dead past the grace period gets a replacement, fewest live replicas first and at most repairRate copies at a time. A node that returns treats each replica it holds as invalid until that object's leader pings it, and frees the replicas no leader claims." "Kotlin" "Placement,State machine" {
        properties {
            kind "state-machine"
            tests "PLC-03 PLC-04 PLC-06 PLC-15 MEM-06 MEM-11 MEM-12 CFG-05"
        }
    }

    bulkTransfer = component "Bulk transfer" "Copies an object's content to another node in large checksummed chunks (16 MB), resumable after a crash on either side. Chunks travel in native buffers from the storage engine to the network and are never copied into the Java heap." "Kotlin" "Placement,State machine" {
        properties {
            kind "state-machine"
            tests "STO-12 RFT-06 PLC-11"
        }
    }

    mover = component "Mover" "Adds or migrates replicas. Repair replaces a dead member of a whole group: adds the target as a learner, copies the content of the group's objects, and switches the group's membership. A migration of one object copies its content to its new nodes and hands it over from the old group to the group of its new replica set by two-phase commit. Leaves a remap entry on each node an object left; the inode index follows through the change feed." "Kotlin" "Placement,State machine" {
        properties {
            kind "state-machine"
            tests "INO-02 PLC-10 PLC-15 RFT-09 RFT-15 MEM-15"
        }
    }

    adaptivePlacer -> accessStats "Reads traversal pairs from"
    adaptivePlacer -> mover "Asks for migrations worth their copy cost from"
    repair -> adaptivePlacer "Asks for a replacement target from"
    repair -> mover "Starts repair copies through"
    mover -> bulkTransfer "Copies content with"
}
