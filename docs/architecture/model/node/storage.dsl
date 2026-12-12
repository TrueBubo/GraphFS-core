// Group 2, Storage: one node's disk. Node-local: nothing here is sent to another node, and only
// this group sees LocalInode, DiskId and DiskAddress. Upper groups use `objectStore`.
// Everything below `objectStore` is the storage engine, a Rust library inside the node's process,
// called through FFM (D16, README.md rule 8).

group "2 Storage" {

    blockDevice = component "Block device" "Reads, writes and flushes bytes at disk addresses, with direct I/O and io_uring where the platform has them. Variants: a preallocated file opened with O_DIRECT, for local and agent runs; and a raw block device, for production and CI (a loop device). The engine's tests implement the same port with a disk that crashes, tears writes and fills up." "Rust" "Storage,Port,Rust,Variation point" {
        properties {
            kind "port"
            variants "file, raw"
            tests "STO-11 STO-17"
            open "D16"
        }
    }

    superblock = component "Superblocks" "Two alternating copies of the disk's root record: cluster ID, node ID, the ObjectId counter, and where the WAL, the inode table and the free-space map are. Mounts from the newest copy with a valid checksum." "Rust" "Storage,Service,Rust" {
        properties {
            kind "service"
            tests "STO-01 STO-02 MCL-01 MCL-02"
            open "D16"
        }
    }

    wal = component "Write-ahead log" "A ring buffer of checksummed entries. A change is acknowledged once its entry is durable; entries are replayed on mount and trimmed once applied, and writers wait while the ring is full." "Rust" "Storage,Service,Rust" {
        properties {
            kind "service"
            tests "STO-03 STO-04 STO-05 STO-06"
            open "D16"
        }
    }

    allocator = component "Allocator" "Free space as extents: allocate, free, reserve space for a user in advance, and grow a cluster's share of the disk lazily up to its cap, or preallocate it whole. Fails when space is requested, never after it was promised." "Rust" "Storage,Service,Rust" {
        properties {
            kind "service"
            tests "STO-11 STO-15 STO-16 MCL-03 MCL-04 MCL-05"
            open "D10 D16"
        }
    }

    inodeTable = component "Inode table" "The slots holding the headers of the objects this node holds (LocalInode: slot and generation), and the remap entries of objects that left, removed after the retention time." "Rust" "Storage,Service,Rust" {
        properties {
            kind "service"
            tests "INO-02 INO-05 STO-18"
            open "D16"
        }
    }

    contentStore = component "Content store" "An object's bytes as a doubly linked list of extents: an append writes only new blocks, an insert in the middle relinks extents, and a large overwrite is written copy-on-write and published by one pointer switch." "Rust" "Storage,Service,Rust" {
        properties {
            kind "service"
            tests "STO-08 STO-09 STO-10 STO-11 RFT-06"
            open "D16"
        }
    }

    listStore = component "List store" "Unrolled linked lists of MB-sized chunks holding an object's tags, relationship ends and hierarchy edges, so that one change rewrites only the chunk that holds it." "Rust" "Storage,Service,Rust" {
        properties {
            kind "service"
            tests "STO-14 TAG-15"
            open "D16"
        }
    }

    kvStore = component "KV store" "An ordered key-value store with atomic batches and prefix scans, kept on the node's SSD. Besides `objectStore`, the only entry into the Rust engine: `localTagIndex` and `geoIndex` keep their tables here." "Rust" "Storage,Adapter,Rust" {
        properties {
            kind "adapter"
            library "RocksDB (rocksdb crate)"
            tests "STO-07"
            open "D16"
        }
    }

    deferredWrites = component "Deferred writes" "Writes below the small-write threshold: staged in the KV store and marked dirty, served to readers before they are applied, then applied to the content in sorted batches and deleted." "Rust" "Storage,Service,Rust" {
        properties {
            kind "service"
            tests "STO-07 STO-18"
            open "D16"
        }
    }

    objectStore = component "Object store" "The node's storage as the upper groups see it: create, read and delete an object's header, content ranges and lists, apply a batch of changes atomically, list the objects held, recover after a crash. Variants: in memory (for early work and the simulator), and on disk, which binds to the Rust storage engine through FFM. Its API speaks ObjectIds, versions, byte ranges and batches, so LocalInode, DiskId and DiskAddress never reach Kotlin." "Kotlin" "Storage,Port,Variation point" {
        properties {
            kind "port"
            variants "memory, disk (the Rust engine, through FFM)"
            tests "STO-03 STO-08 STO-11 STO-17 MCL-02"
            open "D16"
        }
    }

    objectStore -> wal "Logs each batch of changes in"
    objectStore -> inodeTable "Finds, allocates and frees object headers in"
    objectStore -> contentStore "Reads and writes large content through"
    objectStore -> listStore "Reads and writes tags, relationship ends and edges through"
    objectStore -> deferredWrites "Sends small writes to, and reads not yet applied bytes from"
    deferredWrites -> kvStore "Stages writes in"
    deferredWrites -> contentStore "Applies sorted batches to"
    contentStore -> allocator "Allocates and frees extents with"
    contentStore -> blockDevice "Reads and writes blocks on"
    listStore -> allocator "Allocates list chunks with"
    listStore -> blockDevice "Reads and writes list chunks on"
    inodeTable -> superblock "Finds the inode table through"
    inodeTable -> blockDevice "Reads and writes header slots on"
    wal -> superblock "Finds the ring through"
    wal -> blockDevice "Appends and reads entries on"
    allocator -> superblock "Finds the free-space map through"
    allocator -> blockDevice "Persists the free-space map on"
    superblock -> blockDevice "Reads and writes both copies on"
}
