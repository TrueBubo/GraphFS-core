dynamic node "D3-StaleAddress" "A client still has 1.3.4:7#12, but the replica on node 1 moved to node 2 (INO-02, INO-03). The reply carries 2.3.6:7#12, which the client caches." {
    clientLibrary -> apiServer "Read 7#12 on node 1"
    apiServer -> contentService "Read the content of 7#12"
    contentService -> objectService "Newest committed version"
    objectService -> locator "Where is 7#12 now?"
    locator -> objectStore "Remap entry on node 1: 7#12 is at 2.3.6"
    locator -> indexRouter "Only if the chain is broken: the object location index"
    objectService -> consistency "Read from the leader among 2, 3, 6"
    consistency -> raftHost "Leader read"
    autoLayout lr
}
