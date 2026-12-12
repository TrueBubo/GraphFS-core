// Group 4, Cluster: which nodes exist, where they stand, who owns which part of the hash ring,
// and the settings they share. Everything here spreads by gossip, not through Raft.

group "4 Cluster" {

    membership = component "Membership" "Joins through seed nodes, spreads heartbeats (generation, version) and node load (free disk, CPU, disk speed) by gossip, and declares a node dead when nothing was heard from it for declareDead, by the local time of receipt. Refuses nodes of another cluster ID. Its timing settings come from Cluster config, wired in by Node assembly." "Kotlin" "Cluster,State machine" {
        properties {
            kind "state-machine"
            tests "MEM-01 MEM-02 MEM-03 MEM-04 MEM-05 MEM-06 MEM-07 MEM-08 MEM-09 MEM-10 MEM-11 MEM-12"
        }
    }

    topology = component "Topology" "The current view of the nodes: failure domain (site, rack), capacity, load, and the measured distance between each pair of nodes." "Kotlin" "Cluster,Service" {
        properties {
            kind "service"
            tests "PLC-07 PLC-08 PLC-09 PLC-13"
            open "D14"
        }
    }

    ringOwnership = component "Ring ownership" "Which node owns which tokens of the hash ring: claims and hand-offs spread by gossip with a ring epoch, and the old owner redirects requests until the change has spread. Variants: gossip claims (reference), Raft epochs." "Kotlin" "Cluster,State machine,Variation point" {
        properties {
            kind "state-machine"
            variants "gossip-claims, raft-epochs"
            tests "MEM-13 MEM-14 IDX-17"
        }
    }

    clusterConfig = component "Cluster config" "Cluster-wide settings: given on any node, versioned, spread by gossip, last writer wins. Components read the settings they use and are told of changes." "Kotlin" "Cluster,State machine" {
        properties {
            kind "state-machine"
            tests "CFG-01 CFG-04 CFG-05 CFG-06"
        }
    }

    topology -> membership "Reads live nodes and their loads from"
    ringOwnership -> membership "Spreads token claims in the gossip of"
    clusterConfig -> membership "Spreads settings in the gossip of"
}
