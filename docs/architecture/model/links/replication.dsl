// From group 5, Replication.

raftCore -> timeSync "Holds leases only while time is trusted by"
raftLog -> objectStore "Keeps logs and snapshots in"
consistency -> crdt "Merges eventual updates with"
consistency -> objectStore "Applies eventual updates locally in"
antiEntropy -> sketches "Reconciles sets with"
antiEntropy -> objectStore "Compares and scrubs replicas in"
changeFeed -> objectStore "Keeps subscriber cursors in"
