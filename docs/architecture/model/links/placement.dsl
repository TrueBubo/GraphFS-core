// From group 6, Placement.

adaptivePlacer -> topology "Reads loads, failure domains, caps and distances from"
adaptivePlacer -> clusterConfig "Reads slack and whether migrations are on from"
adaptivePlacer -> sketches "Counts pairs in"
accessStats -> sketches "Keeps approximate counts in"
repair -> membership "Learns of dead and returning nodes from"
repair -> raftHost "Reads the replica sets of the groups it leads from"
repair -> clusterConfig "Reads the grace period and repairRate from"
mover -> raftHost "Adds learners and switches group membership through"
mover -> objectStore "Leaves remap entries in"
mover -> twoPhaseCommit "Hands a migrated object over between groups with"
bulkTransfer -> objectStore "Reads and writes content chunks in"
bulkTransfer -> transport "Streams chunks over"
