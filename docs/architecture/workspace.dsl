/*
 * GraphFS: the C4 model of the architecture. Read README.md first.
 *
 * Each file holds a small part of the model, so a change to one component needs only the file
 * of its group, the relationships that name it, and README.md.
 */
workspace "GraphFS" "A distributed graph file system: the C4 model of its architecture." {

    !identifiers flat

    model {
        !include model/context.dsl
        !include model/containers.dsl
        !include model/testbench.dsl

        // Relationships between groups, read after every element exists.
        !include model/links/context.dsl
        !include model/links/runtime.dsl
        !include model/links/storage.dsl
        !include model/links/cluster.dsl
        !include model/links/replication.dsl
        !include model/links/placement.dsl
        !include model/links/indexes.dsl
        !include model/links/index-upkeep.dsl
        !include model/links/objects.dsl
        !include model/links/content.dsl
        !include model/links/namespace.dsl
        !include model/links/security.dsl
        !include model/links/query.dsl
        !include model/links/plugins.dsl
        !include model/links/operations.dsl
        !include model/links/api.dsl
        !include model/links/testbench.dsl

        !include model/deployment.dsl
    }

    views {
        !include views/context.dsl
        !include views/containers.dsl
        !include views/components/runtime.dsl
        !include views/components/storage.dsl
        !include views/components/algorithms.dsl
        !include views/components/cluster.dsl
        !include views/components/replication.dsl
        !include views/components/placement.dsl
        !include views/components/indexes.dsl
        !include views/components/index-upkeep.dsl
        !include views/components/objects.dsl
        !include views/components/content.dsl
        !include views/components/namespace.dsl
        !include views/components/security.dsl
        !include views/components/query.dsl
        !include views/components/plugins.dsl
        !include views/components/operations.dsl
        !include views/components/api.dsl
        !include views/components/client.dsl
        !include views/components/simulator.dsl
        !include views/dynamic/create-file.dsl
        !include views/dynamic/concurrent-writes.dsl
        !include views/dynamic/stale-address.dsl
        !include views/dynamic/node-failure.dsl
        !include views/dynamic/query-pipeline.dsl
        !include views/dynamic/adaptive-move.dsl
        !include views/dynamic/tag-change.dsl
        !include views/deployment.dsl
        !include views/styles.dsl
    }
}
