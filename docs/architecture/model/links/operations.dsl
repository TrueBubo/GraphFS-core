// From group 15, Operations.

health -> membership "Reads live and dead nodes from"
health -> topology "Checks failure domains in"
health -> raftHost "Reads groups below quorum from"
health -> repair "Reads objects short of replicas from"
adminOps -> mover "Hands off a decommissioned node's replicas with"
adminOps -> raftHost "Recreates a group that lost its majority in"
adminOps -> clusterConfig "Changes cluster settings in"
adminOps -> indexAdvisor "Approves recommended indexes in"
