dynamic node "D5-QueryPipeline" "The SPARQL layer asks for datasets with the keyword 'environment', created from 2022 to 2026, and who they are attributed to (QRY-01, QRY-02)." {
    clientLibrary -> apiServer "Pipeline: start, expand, filter, collect"
    apiServer -> queryCoordinator "Run it for user U"
    queryCoordinator -> queryGuard "Within the limits, and not failing fast?"
    queryCoordinator -> stageRunner "Stage 1, on the owners of the keyword index"
    stageRunner -> indexRouter "dcat:keyword = environment"
    indexRouter -> indexChunk "Look up on the owners only"
    queryCoordinator -> stageRunner "Stage 2, where the datasets are"
    stageRunner -> objectService "Expand along prov:wasAttributedTo"
    stageRunner -> functionRegistry "Filter: created-at from 2022 to 2026"
    stageRunner -> authz "Leave out what U cannot read"
    queryCoordinator -> mergeSpill "Merge the streams sent straight here; sort, distinct"
    queryCoordinator -> accessStats "Record the traversals"
    autoLayout lr
}
