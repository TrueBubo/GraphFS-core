dynamic node "D2-ConcurrentWrites" "Two clients write the same file, both based on content version 8 (RFT-01): one becomes version 9, the other is rejected as stale and may retry on 9." {
    clientLibrary -> apiServer "A and B: write f81d…, based on version 8"
    apiServer -> contentService "Both writes"
    contentService -> objectService "Commit A and B, each with compare-and-swap on version 8"
    objectService -> consistency "At QUORUM"
    consistency -> raftHost "Propose A and B to the leader of f81d…"
    raftHost -> raftLog "Persist both entries"
    raftHost -> raftCore "Commit A, then B, on a majority. Applying them: A gives version 9; B finds 9, not 8, and is rejected as stale"
    autoLayout lr
}
