// Group 5, Replication: how the replicas of one object agree. All objects with the same replica
// set share one Raft group made of those nodes; the rest of the cluster is not involved.

group "5 Replication" {

    raftCore = component "Raft core" "One Raft group: elections, log replication, learners, joint-consensus membership changes, and a leader lease bounded by the clock drift factor, done by a Raft library behind this port. The library takes its clock, timers, transport and randomness from the node, so that the simulator can replay its runs. Defines the StateMachine port that a group's payload implements." "Kotlin" "Replication,State machine" {
        properties {
            kind "state-machine"
            tests "RFT-02 RFT-03 RFT-04 RFT-09 RFT-10 CON-01"
        }
    }

    raftLog = component "Raft log" "The durable term, vote, log entries and snapshots of every group on this node, compacted after each snapshot." "Kotlin" "Replication,Service" {
        properties {
            kind "service"
            tests "RFT-02 STO-18"
        }
    }

    raftHost = component "Raft host" "Runs this node's Raft groups, one per replica set and keyed by a RaftGroupId; a group serves every object its nodes hold. Creates a group for a new replica set, drops one with no objects left, merges two that end up with the same nodes, puts idle groups to sleep, sends one heartbeat per pair of nodes for all their groups, batches proposals, and drops retried requests by RequestId." "Kotlin" "Replication,State machine" {
        properties {
            kind "state-machine"
            tests "RFT-03 RFT-12 RFT-13 RFT-15 LIM-01 LIM-02 LIM-04"
        }
    }

    consistency = component "Consistency" "Carries a write or read at the level of its object or tag: ALL and QUORUM through the Raft group of the object's replica set, EVENTUAL applied locally and sent to the other replicas, merged as CRDTs. Caches each group's leader and follows redirects to it. Variants: one policy per level." "Kotlin" "Replication,Service,Variation point" {
        properties {
            kind "service"
            variants "all, quorum, eventual"
            tests "CON-01 CON-02 CON-03 CON-04 CON-05 CON-06 CON-07 CON-10 RFT-14"
        }
    }

    twoPhaseCommit = component "Two-phase commit" "Makes one operation on several objects atomic (renaming a subtree into another directory, linking two files): the participants' prepare records and the coordinator's decision are committed in their groups, so the next leader finishes the work of a crashed coordinator. Objects that share a group commit in one entry instead." "Kotlin" "Replication,State machine" {
        properties {
            kind "state-machine"
            tests "RFT-08 NSP-07 NSP-16"
        }
    }

    antiEntropy = component "Anti-entropy" "Finds and repairs differences between replicas that the normal path missed: each replica resends the CRDT entries the others have not acknowledged, and a periodic scrub of checksums." "Kotlin" "Replication,State machine" {
        properties {
            kind "state-machine"
            tests "IDX-07 IDX-09"
        }
    }

    changeFeed = component "Change feed" "Every committed change of the objects this node holds, in commit order and with an EventId, read by subscribers from a durable cursor." "Kotlin" "Replication,Service" {
        properties {
            kind "service"
            tests "PLG-01 PLG-07"
        }
    }

    jobRunner = component "Job runner" "Runs a job on the leader of the group of the object it works on, commits its checkpoints in that group, and resumes it on the next leader. A job runs at least once; making it idempotent is its author's job (LIM-07)." "Kotlin" "Replication,Service" {
        properties {
            kind "service"
            tests "PLG-04"
        }
    }

    raftHost -> raftCore "Runs one instance per group of"
    raftHost -> raftLog "Persists every group in"
    consistency -> raftHost "Proposes writes and leader reads to"
    twoPhaseCommit -> raftHost "Commits prepare and decision records through"
    changeFeed -> raftHost "Reads the applied entries of"
    jobRunner -> raftHost "Finds leaders and commits checkpoints through"
}
