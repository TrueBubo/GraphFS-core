// Group 15, Operations: what the operator configures, sees and does.

group "15 Operations" {

    nodeConfig = component "Node config" "Reads the node's YAML file and checks every value and its limits (a soft limit is never above its hard limit). A node with a wrong value refuses to start and names it." "Kotlin" "Operations,Adapter" {
        properties {
            kind "adapter"
            library "kaml (proposal)"
            tests "CFG-02 CFG-03"
        }
    }

    health = component "Health" "The state of the cluster as the operator sees it: a warning when the topology cannot spread replicas (one rack), degraded when below quorum, and the objects short of replicas." "Kotlin" "Operations,Service" {
        properties {
            kind "service"
            tests "PLC-09 LIM-06 MEM-02"
        }
    }

    adminOps = component "Admin operations" "The operator's actions: decommission a node (hand off its data first, no repair), recreate a group that lost its majority, change cluster settings, approve recommended indexes." "Kotlin" "Operations,Service" {
        properties {
            kind "service"
            tests "MEM-15 LIM-04 CFG-01"
        }
    }

    adminOps -> health "Shows the cluster's state from"
}
