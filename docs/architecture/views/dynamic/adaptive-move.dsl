dynamic node "D6-AdaptiveMove" "Two files on different nodes keep being traversed together, so one replica migrates next to the other once the remote cost has paid for the copy (PLC-10, rent-or-buy)." {
    queryCoordinator -> accessStats "Traversal 7#12 to 9#3 was remote"
    adaptivePlacer -> accessStats "Decayed weight of the pair"
    adaptivePlacer -> sketches "Count-min estimate of the pair"
    adaptivePlacer -> topology "Loads, caps and distances"
    adaptivePlacer -> mover "The debt of 7#12 covers alpha times the copy distance: move its replica from node 1 to node 2"
    mover -> raftHost "Add node 2 as a learner"
    mover -> bulkTransfer "Copy the content"
    mover -> raftHost "Replace 1 by 2"
    mover -> objectStore "Node 1 remembers that 7#12 is at 2.3.6"
    autoLayout lr
}
