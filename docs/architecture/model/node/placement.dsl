// Group 6, Placement: where replicas live, and copying them there. The adaptive placer is the
// algorithm of FileBalancing (FileBalancing/README.md), run by each node on its own objects.

group "6 Placement" {

    placementPolicy = component "Placement policy" "Decides where replicas go: k targets for a new object, spread over racks and sites and near a given object if asked, and migrations that lower the traversal cost while every node stays within (1 + slack) of its share. Variants: simple, adaptive." "Kotlin" "Placement,Port,Variation point" {
        properties {
            kind "port"
            variants "simple, adaptive"
            tests "PLC-01 PLC-02 PLC-07 PLC-08 PLC-12 PLC-13"
            open "D13 D14"
        }
    }

    simplePlacer = component "Simple placer" "Puts each new replica on the less loaded of two random nodes, keeping failure domains apart, and never migrates anything. The reference variant." "Kotlin" "Placement,Pure" {
        properties {
            kind "pure"
            tests "PLC-01 PLC-02 PLC-09 PLC-13"
        }
    }

    adaptivePlacer = component "Adaptive placer" "The distributed placer of FileBalancing: decayed pair weights in a count-min sketch, rent-or-buy debts, the distance rows of requesters, and relocate and swap migrations within each node's cap. Pulls the pair weights of an object's other replicas before it decides." "Kotlin" "Placement,State machine" {
        properties {
            kind "state-machine"
            tests "PLC-10 PLC-11 PLC-12 PLC-14 PLC-16 PLC-17 PLC-18 PLC-19 PLC-20"
        }
    }

    accessStats = component "Access statistics" "Records traversals between objects and queries per index and tag key, with decay, for the placer, the index advisor and monitoring." "Kotlin" "Placement,Service" {
        properties {
            kind "service"
            tests "QRY-11 IDX-11 PLC-16"
        }
    }

    repair = component "Repair" "Watches the replicas of the objects whose groups this node leads: a holder dead past the grace period, or fewer than minReplicas at once, gets a replacement, fewest live replicas first and at most repairRate copies at a time. Trims surplus replicas lazily." "Kotlin" "Placement,State machine" {
        properties {
            kind "state-machine"
            tests "PLC-03 PLC-04 PLC-05 PLC-06 PLC-15 MEM-06 MEM-11 MEM-12 CFG-05"
        }
    }

    bulkTransfer = component "Bulk transfer" "Copies an object's content to another node in large checksummed chunks (16 MB), resumable after a crash on either side. Chunks travel in native buffers from the storage engine to the network and are never copied into the Java heap." "Kotlin" "Placement,State machine" {
        properties {
            kind "state-machine"
            tests "STO-12 RFT-06 PLC-11"
        }
    }

    mover = component "Mover" "Adds or migrates a replica: adds the target to the object's group as a learner, copies the content, switches the group's membership, and leaves a remap entry on the node it left." "Kotlin" "Placement,State machine" {
        properties {
            kind "state-machine"
            tests "INO-02 PLC-10 PLC-15 RFT-09 MEM-15"
        }
    }

    simplePlacer -> placementPolicy "Implements"
    adaptivePlacer -> placementPolicy "Implements"
    adaptivePlacer -> accessStats "Reads traversal pairs from"
    adaptivePlacer -> mover "Asks for migrations worth their copy cost from"
    repair -> placementPolicy "Asks for a replacement target from"
    repair -> mover "Starts repair copies and trims through"
    mover -> bulkTransfer "Copies content with"
}
