// L2: the containers of GraphFS. The node's components are in node/, one file per group,
// listed from the bottom layer up: a component may use only components of its own group or of
// groups above it in this list (README.md, rule 4).

graphfs = softwareSystem "GraphFS" "A distributed graph file system: files, directories, tags and relationships in one graph, spread over peer nodes." {

    node = container "GraphFS node" "One server's process. Every node runs the same code and there is no master: each object is coordinated by the nodes that hold its replicas. The storage engine is a Rust library inside the process." "Kotlin, JVM; Rust storage engine" {
        !include node/runtime.dsl
        !include node/storage.dsl
        !include node/algorithms.dsl
        !include node/cluster.dsl
        !include node/replication.dsl
        !include node/placement.dsl
        !include node/indexes.dsl
        !include node/index-upkeep.dsl
        !include node/objects.dsl
        !include node/content.dsl
        !include node/namespace.dsl
        !include node/security.dsl
        !include node/query.dsl
        !include node/plugins.dsl
        !include node/operations.dsl
        !include node/api.dsl
    }

    dataDisk = container "Data disk" "A raw block device: two superblocks, the WAL ring buffer, the inode table and remaps, object content, index chunks (docs/disk-layout.typ)." "Raw block device" "Database"

    metadataStore = container "Metadata store" "Files on the node's SSD: tags, relationship ends, hierarchy edges, deferred small writes and local tag indexes (RocksDB), B-tree pages of index chunks (LMDB), vector index graphs (JVector)." "RocksDB, LMDB, JVector files" "Database"

    clientLibrary = container "Client library" "Runs inside client applications and talks to any node." "Kotlin library" {
        !include client.dsl
    }

    adminCli = container "Admin CLI" "Command line for operators." "Kotlin" {
        adminCommands = component "Admin commands" "Commands for operators: cluster settings, health, decommissioning a node, recreating a group that lost its majority, approving recommended indexes." "Kotlin" "Client,Service" {
            properties {
                kind "service"
                tests "MEM-15 LIM-04 CFG-01"
            }
        }
    }
}
