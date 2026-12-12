// From group 6, Placement.

simplePlacer -> topology "Reads loads and failure domains from"
adaptivePlacer -> topology "Reads loads, caps and distances from"
adaptivePlacer -> sketches "Counts pairs in"
accessStats -> sketches "Keeps approximate counts in"
repair -> membership "Learns of dead and returning nodes from"
repair -> raftHost "Reads the replica sets of the groups it leads from"
repair -> clusterConfig "Reads the grace period, minReplicas and repairRate from"
mover -> raftHost "Adds learners and switches group membership through"
mover -> objectStore "Leaves remap entries in"
bulkTransfer -> objectStore "Reads and writes content chunks in"
bulkTransfer -> transport "Streams chunks over"
