dynamic node "D4-NodeFailure" "Node 4 dies and stays down past the grace period; 7#12 gets a new replica on node 6 (PLC-04, I2)." {
    repair -> membership "Node 4 declared dead: nothing heard for declareDead"
    repair -> clusterConfig "Grace period, minReplicas, repairRate"
    repair -> raftHost "Groups led here that include node 4"
    repair -> placementPolicy "A target for 7#12: not 1 or 3, on another rack"
    repair -> mover "Copy 7#12 to node 6"
    mover -> raftHost "Add node 6 as a learner"
    mover -> bulkTransfer "Copy the content of 7#12"
    bulkTransfer -> objectStore "Read it in 16 MB chunks"
    bulkTransfer -> transport "Stream the chunks to node 6"
    mover -> raftHost "Replace 4 by 6 by joint consensus"
    health -> repair "Objects short of replicas: none left"
    autoLayout lr
}
