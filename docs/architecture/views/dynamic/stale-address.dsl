dynamic node "D3-StaleAddress" "A client still has 1.3.4:f81d…, but the replica on node 1 migrated to node 2 (INO-02, INO-03). The reply carries 2.3.6:f81d…, which the client caches." {
    clientLibrary -> apiServer "Read f81d… on node 1"
    apiServer -> contentService "Read the content of f81d…"
    contentService -> objectService "Newest committed version"
    objectService -> locator "Where is f81d… now?"
    locator -> objectStore "Remap entry on node 1: f81d… is at 2.3.6"
    locator -> indexRouter "Only if the chain is broken: the inode index"
    objectService -> consistency "Read from the leader among 2, 3, 6"
    consistency -> raftHost "Leader read"
    autoLayout lr
}
