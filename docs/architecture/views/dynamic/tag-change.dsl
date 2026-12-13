dynamic node "D7-TagChange" "A tag changes; the local and global indexes follow, and a plugin handler streams the change out (PLG-01, PLG-07, I6)." {
    clientLibrary -> apiServer "Set status = published on f81d…"
    apiServer -> tagService "Set the tag"
    tagService -> objectService "Commit at the tag's level"
    objectService -> consistency "At QUORUM"
    consistency -> raftHost "Commit on 2 of 3"
    changeFeed -> raftHost "Applied entry, as event e1"
    localTagIndex -> changeFeed "e1: update the tag's slot on each replica"
    indexRouter -> changeFeed "e1: status changed on f81d…"
    indexRouter -> indexChunk "Remove the old entry, add the new one, as CRDT operations"
    indexReplication -> indexChunk "Merge with the chunk's other replicas"
    pluginHost -> changeFeed "e1 for a handler in every-change mode"
    pluginHost -> eventConsumers "Send e1, at least once"
    autoLayout lr
}
