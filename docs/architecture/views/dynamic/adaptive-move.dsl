dynamic node "D6-AdaptiveMove" "Two files on different nodes keep being traversed together, so one replica migrates next to the other once the remote cost has paid for the copy (PLC-10, rent-or-buy)." {
    queryCoordinator -> accessStats "Traversal f81d… to 9e4a… was remote"
    adaptivePlacer -> accessStats "Decayed weight of the pair"
    adaptivePlacer -> sketches "Count-min estimate of the pair"
    adaptivePlacer -> topology "Loads, caps and distances"
    adaptivePlacer -> mover "The debt of f81d… covers alpha times the copy distance: move its replica from node 1 to node 2"
    mover -> bulkTransfer "Copy the content to node 2"
    mover -> raftHost "The group of 2.3.6, started if there is none"
    mover -> twoPhaseCommit "Hand f81d… over from the group of 1.3.6 to the group of 2.3.6"
    mover -> objectStore "Node 1 remembers that f81d… is at 2.3.6"
    indexRouter -> changeFeed "Replica set of f81d… is now 2.3.6"
    indexRouter -> indexChunk "The inode index: f81d… is at 2.3.6"
    autoLayout lr
}
