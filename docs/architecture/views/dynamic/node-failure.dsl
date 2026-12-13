dynamic node "D4-NodeFailure" "Node 4 dies and stays down past the grace period; the group of 1.3.4, with f81d… in it, gets node 6 instead (PLC-04, I2)." {
    repair -> membership "Node 4 declared dead: nothing heard for declareDead"
    repair -> clusterConfig "Grace period, repairRate"
    repair -> raftHost "Groups led here that include node 4"
    repair -> adaptivePlacer "A target for the group of 1.3.4: not 1 or 3, on another rack"
    repair -> mover "Copy the group's objects to node 6"
    mover -> raftHost "Add node 6 as a learner"
    mover -> bulkTransfer "Copy the content of its objects, f81d… among them"
    bulkTransfer -> objectStore "Read it in 16 MB chunks"
    bulkTransfer -> transport "Stream the chunks to node 6"
    mover -> raftHost "Replace 4 by 6 by joint consensus, for all the group's objects at once"
    indexRouter -> changeFeed "Replica set of f81d… is now 1.3.6"
    indexRouter -> indexChunk "The inode index: f81d… is at 1.3.6"
    health -> repair "Objects short of replicas: none left"
    autoLayout lr
}
