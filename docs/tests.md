# GraphFS: tests and edge cases

This is the test plan for the GraphFS core. It lists what we test, at which level, and the edge
cases each part of the architecture has to survive. It follows the design worked out in the
consultations so far, and is meant to be read before implementation starts: a test that is hard to
state here is a part of the design that is not decided yet. Each test ID can later become an
acceptance criterion of a task in the implementation roadmap.

Performance and load tests are left out on purpose. They are designed later, once the functional
behaviour is fixed.

- [How to read this](#how-to-read-this)
- [Test levels](#test-levels)
- [Global invariants](#global-invariants)
- Areas:
  [1 Membership](#1-membership-and-failure-detection-mem) ·
  [2 Placement](#2-placement-and-replication-plc) ·
  [3 Inodes](#3-inodes-and-remapping-ino) ·
  [4 Write path](#4-write-path-raft-group-per-replica-set-rft) ·
  [5 Consistency](#5-consistency-levels-con) ·
  [6 Storage](#6-storage-engine-on-one-disk-sto) ·
  [7 Tags](#7-data-model-tags-and-relationships-tag) ·
  [8 Namespace](#8-namespace-and-file-operations-nsp) ·
  [9 Indexes](#9-indexes-idx) ·
  [10 Queries](#10-query-endpoints-qry) ·
  [11 Plugins](#11-plugins-and-jobs-plg) ·
  [12 Security](#12-security-and-permissions-sec) ·
  [13 Configuration](#13-configuration-cfg) ·
  [14 Clusters](#14-several-clusters-mcl) ·
  [15 Standards](#15-standards-conformance-cnf) ·
  [16 Architecture](#16-architecture-rules-arc) ·
  [17 Thrashing](#17-thrashing-thr) ·
  [18 Limitations](#18-known-limitations-lim)
- [Use cases and the tests that cover them](#use-cases-and-the-tests-that-cover-them)
- [Open decisions](#open-decisions)

## How to read this

- Every test has an ID `AREA-nn`. IDs are stable: a new test takes the next free number, and a
  removed test keeps its number unused, so references from tasks and commits stay valid.
- **Scenario** is the setup and the action; **Expected** is what must hold afterwards. Anything
  else is a failure.
- **Level** is where the test runs (see below). Several levels mean the test runs at each.
- **(D*n*)** marks an expected result that depends on an [open decision](#open-decisions). The
  test is written once the decision is made.

## Test levels

| level | what runs | how faults are made |
|---|---|---|
| **U** unit | one class or function | inputs |
| **C** component | one module alone (storage engine, an index, the placer) behind its interface, the rest mocked | injected errors: crash points, torn writes, a full disk |
| **S** simulated cluster | many nodes in one JVM; messages go through a simulated network driven by a seeded scheduler, so every run can be replayed | dropped, delayed, duplicated and reordered messages, partitions, clock skew, a crash or restart of any node at any step |
| **M** multi-node cluster | real processes, on one machine or several, started by a script | `kill -9`, `iptables` and `tc` for partitions and latency, small loop-device disks that fill up |
| **T** thrashing | long S or M runs with random faults while the [global invariants](#global-invariants) are checked all the time | random combinations of the above |
| **F** conformance | checks against DCAT-AP 3 and PROV-O | |
| **A** architecture | dependency rules on the compiled modules (ArchUnit) | |

S is the main level for anything distributed. A failing seed is saved, and replaying it gives the
same run, so a bug found once can be debugged and turned into a regression test. M checks that
the real network, disks and processes behave as the simulation assumes, and can record traffic
(Wireshark) when they do not.

**Scale.** Functional tests use small disks (512 MB), small chunks and small index pages, so that
full disks, chunking, index splits and redistribution all happen with little data and in seconds.
Data for the larger runs: the Wikipedia clickstream and link graph, the Linux kernel history, the
SNAP Higgs Twitter interactions (all three already used by `FileBalancing`), a slice of Wikidata
and a mirror of about 10 GB of git repositories.

## Global invariants

Every S, M and T test checks these after every step, or once the cluster is quiet where the
invariant says so.

| ID | invariant |
|---|---|
| **I1** durability | A write acknowledged to the client is never lost while one of the replicas that acknowledged it survives. |
| **I2** replication | Once the cluster has been quiet longer than the grace period plus the repair time, every file has exactly `k` live replicas on distinct live nodes (fewer only if fewer than `k` nodes are up). |
| **I3** failure domains | A file's replicas span at least two racks, and no rack or site holds a majority of them, whenever the topology has enough racks and sites for that. |
| **I4** linear history | The versions of a file (content, metadata, edges) form one sequence. A replica may lag behind it but never holds a version that is not in it. |
| **I5** reachability | An operation that does not delete a file leaves it reachable by at least one path, and every path the namespace returns resolves. |
| **I6** index agreement | Once the cluster is quiet, a global index returns exactly the files whose tags match: nothing missing, nothing extra. |
| **I7** capacity | No node holds more than its capacity, and no node more than `(1 + slack)` times its share of the replicas unless the overflow is counted. |

## 1. Membership and failure detection (MEM)

Nodes join through seed nodes and spread heartbeats by gossip. A node is declared dead when
nothing has been heard from it for `declareDead`. Every node uses its own local time of receipt,
so the clocks of the nodes do not have to agree.

| ID | Scenario | Expected | Level |
|---|---|---|---|
| MEM-01 | A new node starts with the seed list. | Within a few gossip rounds every node knows it, and it knows every node. | S, M |
| MEM-02 | A new node starts while every seed node is down. | It does not join a partial cluster; it retries and reports why it cannot join. | S |
| MEM-03 | The seed list points to a node of another cluster. | The join is refused by cluster ID; the two clusters stay separate. | S |
| MEM-04 | A node stops sending heartbeats. | Every live node marks it dead after `declareDead`, not before; repair then follows the grace period (PLC-03, PLC-04). | S, M |
| MEM-05 | A node is silent for less than `declareDead` (a GC pause, a 5 s network blip). | It is not declared dead and no repair copy is made. | S |
| MEM-06 | A flapping node: down and up every few seconds for an hour. | No repair storm: the number of copies stays bounded, and its files are repaired only if it stays down past the grace period. | S, T |
| MEM-07 | A node's local time changes: a daylight-saving switch, a new time zone. | Nothing changes: every time GraphFS stores or sends is in UTC, and failure detection is unaffected. | U, S |
| MEM-08 | A partition splits five nodes into three and two. | Each side declares the other dead only after the timeout; the minority side cannot commit strong writes (RFT-04); after healing, membership converges. | S, M |
| MEM-09 | An asymmetric link: A hears B, B does not hear A. | B is not declared dead while other nodes relay its heartbeat to A. | S |
| MEM-10 | 1,000 simulated nodes, gossip fanout 2, one node dies. | Every node learns of it within O(log n) rounds. | S |
| MEM-11 | A node comes back after it was declared dead and its files were repaired elsewhere. | It asks the other holders for the newest versions and serves nothing until it is in sync; its replicas of files repaired elsewhere stay invalid (PLC-15). | S, M |
| MEM-12 | A node comes back within the grace period; a file it holds was updated meanwhile. | It fetches the newer version before serving that file; reads in the meantime go to other replicas. | S |
| MEM-13 | A node joins and takes tokens on the hash ring. | The old owner redirects requests for the moved range until the change has spread; no request is lost or answered from stale ownership. | S |
| MEM-14 | Two nodes claim the same token range at the same time. | Exactly one owns it (by Raft epoch or a deterministic tie-break); the other backs off. | S |
| MEM-15 | A node is decommissioned, compared with a node that crashes. | Decommissioning hands its data off first and triggers no repair; a crash goes through repair. | M |

## 2. Placement and replication (PLC)

The placer (`FileBalancing`) decides where the replicas of each file live. A dead node's files
get new replicas only after the grace period. PLC-03, -04, -13 and -19 already hold in the placer's own simulation (correctness checks, demos and
fuzz tests in `FileBalancing/README.md`). Here they run again with the real storage and network
underneath.

| ID | Scenario | Expected | Level |
|---|---|---|---|
| PLC-01 | Create a file with `k = 3`. | Three replicas on distinct nodes, on the least loaded nodes allowed by I3. | S |
| PLC-02 | `k` is larger than the number of live nodes. | The file gets one replica per live node and is queued for repair; I2 holds once enough nodes are up. | S |
| PLC-03 | A node goes down; the grace period is not over. | No repair copy is made. | S |
| PLC-04 | A node stays down past the grace period. | Its files are re-replicated, those with the fewest live replicas first, at most `repairRate` copies at a time. | S, M |
| PLC-06 | Every replica of a file is on dead nodes. | Reads fail at once with "unavailable" (they do not hang); the file is available again when one of the nodes returns. | S |
| PLC-07 | A whole rack fails. | Every file still has a live replica in another rack. | S, M |
| PLC-08 | A whole site fails, with off-site replication configured. | Every file still has a live replica at another site. | S |
| PLC-09 | All nodes are in one rack. | The cluster works, and its health shows a warning that I3 cannot hold. | S |
| PLC-10 | Two files on different nodes are traversed together many times; another pair only once. | The first pair ends up sharing a node once the remote cost passes the copy cost (rent-or-buy); the one-off traversal migrates nothing. | S |
| PLC-11 | A hot pair includes a file of several GB. | It migrates only when the remote cost exceeds the cost of copying its size. | S |
| PLC-12 | A workload whose cheapest placement puts every file on one node. | No node exceeds `(1 + slack)` times its share. | S |
| PLC-13 | Nodes of 500 GB and of 10 TB. | Shares are proportional to capacity, and the small nodes never go over capacity. | S |
| PLC-14 | A node is full, and a hot file should migrate there. | The migration is skipped. | S |
| PLC-15 | A node returns after the grace period, when its files were repaired elsewhere. | It treats each replica it holds as invalid until that file's leader pings it. Replicas whose leader never pings it are never served, and their space is freed. | S |
| PLC-16 | A visiting user runs the same query a million times in one week, then leaves. | Placement adapts and then decays back; no lasting stream of migrations after the user leaves. | S |
| PLC-17 | A user without the placement role runs queries on purpose to pull a dataset onto their nodes. | Their queries are not counted, so they cause no migration; the same queries from a user with the role are counted. | S |
| PLC-19 | Demand placement: requests carry the requester's distance row. | A replica migrates to the node best for all its requesters, not to the latest requester. | S |
| PLC-20 | A node restarts and rebuilds its placer state. | It never puts two replicas of one file on one node, and never forgets a replica it holds. | C, S |
| PLC-21 | Migrations are turned off in the cluster config, and files are traversed together many times. | New files and repairs still get replicas, but nothing migrates. | S |

## 3. Inodes and remapping (INO)

Every object gets an immutable UUID, its object ID, when it is created. A global inode is the
replica set of a file, its object ID and a sequence number. A migration changes the global inode
and increases its sequence number; the old node keeps a remap entry and redirects whoever still
asks it. A lookup only follows a remap to a higher sequence number, so remap chains never form a
cycle. The inode index maps
every object ID to the current global inode: an entry is added when the object is created, and the
placers update it on every migration and repair.

| ID | Scenario | Expected | Level |
|---|---|---|---|
| INO-01 | Look up a file by inode. | Only the nodes named in the inode are contacted. | U, S |
| INO-02 | A file migrated; a client asks the old node. | The old node redirects; the client updates its table and goes straight to the new nodes next time. | S |
| INO-03 | A file migrated three times; a client still has the first inode. | The lookup follows the chain once, and the nodes on the way remember the newest replica set, so the next lookup takes one hop. | S |
| INO-04 | A node in the middle of a remap chain is dead. | The lookup still finds the file, through the other holders of that inode. | S |
| INO-05 | A remap entry unused for longer than the retention time (a month). | It is removed; a lookup with that inode afterwards finds the file through the inode index. | C, S |
| INO-06 | A migrated file's tags hold local IDs of related files. | The IDs are translated to the new inodes during the migration or lazily on first use; no relationship ever points to a different file. | S |
| INO-07 | Two files created at the same moment on the same set of nodes. | They get different object IDs, and so different inodes. | U |
| INO-09 | A file is migrated, renamed and migrated again. | Provenance and relationships that refer to it by its stable ID still find it. | S |

## 4. Write path: Raft group per replica set (RFT)

Writes to a file go through the Raft group of its replica nodes. All objects with the same
replica set share one group, and a migration moves an object to the group of its new set. Content, metadata and edges
carry separate versions: metadata and edges are committed atomically, while large content is
written copy-on-write and published by switching the version.

| ID | Scenario | Expected | Level |
|---|---|---|---|
| RFT-01 | Two clients write the same file, both based on version 8. | One write becomes version 9; the other is rejected as stale and can be retried on 9. Never both applied, never one lost without an error. | S |
| RFT-02 | The leader crashes after appending an entry but before committing it. | The new leader either commits or drops it, and the client gets success only if it was committed. | S |
| RFT-03 | The leader crashes after committing, before replying. | The client retries with the same request ID and the write is applied once. | S |
| RFT-04 | The old leader ends up in a minority partition. | It cannot commit; its clients get an error or a redirect; after healing it catches up and I4 holds. | S, M |
| RFT-05 | Metadata is updated while a large content upload is in progress. | The metadata commit does not wait for the upload; readers see old content with new metadata, each at a valid version. | S |
| RFT-06 | A content upload of several GB stops halfway (client or node crash). | The old content stays complete and readable; the partial blocks are reclaimed. | C, M |
| RFT-07 | A client reads while new content is being uploaded. | It gets the previous complete version, or waits if it asked for the newest; the metadata says that a newer version is on its way. | S |
| RFT-08 | One operation touches several files (renaming a subtree into another directory, linking two files). | Two-phase commit across their groups (one entry if they share a group): all or nothing, also when the coordinator crashes in between. | S |
| RFT-09 | A dead member of a group is replaced. | The membership change goes through Raft, with no moment when two majorities exist. | S |
| RFT-10 | A lease holder's clock runs fast or slow, within the allowed drift factor. | There are never two holders of one lease. | S |
| RFT-11 | A node's clock drifts beyond the allowed factor. | The node notices (NTP check) and stops taking leases. | S |
| RFT-12 | Thousands of tiny writes per second to one file. | Rejected or batched with a clear error, as documented in LIM-02; the group stays responsive. | S |
| RFT-13 | Concurrent writes to unrelated files. | No cluster-wide lock. Files on different replica sets share no group; writes to files on the same replica set are batched in their one group. | S |
| RFT-14 | A read-only workload on `eventual` tags. | No Raft round trips for reads. | S |
| RFT-15 | A file is migrated to another replica set while clients write to it. | It moves to the group of the new set; every acknowledged write is in it, none is applied twice. | S |

## 5. Consistency levels (CON)

Each file and tag has a level: `all` (every replica acknowledges), `quorum` (a majority does) or
`eventual` (applied locally and spread by gossip; indexes merge as CRDTs). A file is `all` or
`quorum`; only tags can be `eventual`.

| ID | Scenario | Expected | Level |
|---|---|---|---|
| CON-01 | A strong read while followers lag. | Reading from the current leader returns the newest committed version. | S |
| CON-02 | A client's cached leader is no longer the leader. | The request is redirected to the current leader in at most one extra hop. | S |
| CON-03 | A write at level `all` with one replica down. | It waits until the replica is back or replaced, up to a timeout set in the cluster config, then fails; it is never acknowledged by fewer replicas. | S |
| CON-04 | A write at level `quorum` with one of three replicas down. | It succeeds; the missing replica catches up later. | S |
| CON-05 | An `eventual` tag updated on two replicas at once. | All replicas converge to the same value by a deterministic merge. | S |
| CON-06 | A traversal reads a file with an `eventual` tag. | It may see an older value of that tag, and the response says which level each part was read at. | S |
| CON-07 | A client sets the level of a file to `eventual`. | Rejected: a file is `all` or `quorum`. | U, S |
| CON-08 | A client locks only the `status` tag of a file. | Others can change other tags of the file meanwhile; nobody else can change `status`. | S |
| CON-09 | Compare-and-swap on a version under heavy contention. | Succeeds only if the version matches, and the retry loop ends. | U, S |
| CON-10 | The level of a file is changed while writes go on. | New writes use the new level. | S |

## 6. Storage engine on one disk (STO)

Each disk holds two superblocks, a write-ahead log in a ring buffer, the inode remaps, file
headers made of pointers, and index chunks (`docs/disk-layout.typ`). Tags, relationship ends and
hierarchy edges are kept in a key-value store (RocksDB), one entry each. Small writes go to RocksDB and are applied in batches; large writes are
copy-on-write with an atomic pointer switch.

| ID | Scenario | Expected | Level |
|---|---|---|---|
| STO-01 | Crash while superblock A is being written. | The disk mounts from B, the newest valid copy by checksum and version. | C |
| STO-02 | Both superblocks are corrupt. | Mounting fails with a clear error; nothing is overwritten. | C |
| STO-03 | Crash after a WAL append, before the entry is applied. | The entry is replayed on startup and the write is visible. | C |
| STO-04 | Crash in the middle of a WAL append (a torn write). | The torn entry fails its checksum and is dropped; it was never acknowledged. | C |
| STO-05 | The WAL ring buffer is full. | Writers wait until applied entries free space; no entry is overwritten before it is applied. | C |
| STO-06 | The WAL wraps around many times, then the node crashes. | Replay starts at the right entry. | C |
| STO-07 | An update below the small-write threshold. | It goes to RocksDB and marks the block dirty; reads see the new bytes before the batch is applied. | C |
| STO-08 | An update above the threshold; crash before the pointer switch. | The old content is intact and the new blocks are reclaimed. | C |
| STO-09 | Append to a file. | Only the new blocks are written. | C |
| STO-10 | A write in the middle of a file grows a block that has no room after it. | The block is moved and the extent list updated; reads return the right bytes. | C |
| STO-11 | The disk fills up during a write. | The rest of the file goes to chunks on other nodes, as in STO-12, and the write succeeds. Only when no node has room does the write fail cleanly: the file is unchanged and its partial blocks are freed. | C, S, M |
| STO-12 | A 5 TB file on nodes with 1 TB disks. | It is stored as pointers to chunks on several nodes, nested if needed; reads and writes of any range work. | S, M |
| STO-13 | Every replica of one chunk of a huge file is lost. | Other ranges stay readable; the lost range fails with a clear error. | S |
| STO-14 | A file's tags grow to several MB, then one tag changes. | Only that tag's entry in the key-value store is rewritten. | C |
| STO-15 | A user reserves 300 GB in advance. | Later writes by anyone else cannot take that space, and the user can always fill it. | C |
| STO-16 | Lazy allocation up to a cap, and the disk can no longer grow the allocation. | The error comes when the space is requested, never after it was promised. | C |
| STO-17 | The same workload on an HDD and on an NVMe disk. | Identical results; only timing differs. | C |
| STO-18 | A long steady workload. | Old remap entries, Raft logs and applied RocksDB entries are compacted, and disk use stays bounded. | C |

## 7. Data model: tags and relationships (TAG)

All metadata except names are tags: type, size, provenance and anything a user adds. Names live
on hierarchy edges. A tag's value is a scalar, a document, or an IRI, and never points to another
object: links between objects are relationships. An entity (such as a project or a person) is an
object of its own, so relationships can point to it. Every tag belongs to one object and is keyed
by its own UUID.

| ID | Scenario | Expected | Level |
|---|---|---|---|
| TAG-01 | Add a tag to a file and read it back. | The same value with the same type. | U |
| TAG-02 | An entity (a project) related to many files. | Navigable both ways: from a file to the project, and from the project to all its files. | S |
| TAG-03 | Delete a standalone tag that files still refer to. | (D3); a reference never ends up pointing to a different tag. | S |
| TAG-04 | Two shops in one shopping center have the same `location` value; one is removed. | They are two tags with different UUIDs, and the other stays in the index. | S |
| TAG-05 | A unique tag (such as `doi`) is set to a value already in use. | Rejected: the value is claimed through the Raft group of the index chunk that holds it, so a unique index is strongly consistent while other indexes stay eventual. | S |
| TAG-06 | Two clients set the same unique value at the same time. | Exactly one succeeds. | S |
| TAG-07 | A user tag `location` is text on one file and coordinates on another. | Both are kept in the same index and compared as BSON values (TAG-08); a query without a type returns both, a typed query only one kind. | S |
| TAG-08 | A tag with numeric values gets a string value. | Values are ordered by type first, then by value (like MongoDB's comparison order); `> 5` does not return strings; nothing is reindexed. | C |
| TAG-09 | A subtree enforces a schema, and a write breaks it. | The write is rejected with an error that names the schema rule. | C |
| TAG-10 | Two tags named `apple`: one with the URI of the fruit, one with the URI of the company. | They are distinct entities, and semantic search tells them apart. | S |
| TAG-11 | Two tag names that differ only by a trailing space. | They are two different tags: names are kept exactly as given, never normalised. | U |
| TAG-12 | A file with no path (an object, as in S3). | Allowed; it can be reached by inode and by its tags. | S |
| TAG-13 | A file is created and changed. | `created-at`, `updated-at`,`created-by`, `updated-by` are set by the system, and a writer cannot set them to anything else. | S |
| TAG-14 | A relationship that has properties of its own. | It is stored with its ends (from and to) and can be read from either end. | S |
| TAG-15 | 10,000 tags on one file; one tag on 10 million files. | Both work; a tag lookup on a file stays constant time through the file's local index. | C |

## 8. Namespace and file operations (NSP)

A path is a sequence of names from the root. A name belongs to the hierarchy edge between a
directory and its child, not to the child, so a file can be reachable by several paths, with a
different name in each directory, and renaming a directory changes one record. A rename changes a
hierarchy edge: a new name, a new parent directory, or both. Data that must never mix lives in
separate clusters (MCL), not in one graph.

| ID | Scenario | Expected | Level |
|---|---|---|---|
| NSP-01 | Create `/home/a/thesis.pdf`. | The parent edges exist, and listing `/home/a` shows the file. | S |
| NSP-02 | Create a file whose parent directory does not exist. | (D5) | S |
| NSP-03 | Link one file under two directories. | Both paths resolve to the same inode, and the file lists both parents. | S |
| NSP-04 | List all paths of a file that has many of them. | The listing ends, and each path appears once. | S |
| NSP-05 | Link a directory into its own subtree. | Rejected: the directory graph has no cycles. | S |
| NSP-06 | Rename a directory with millions of descendants. | One record changes, in constant time, and every descendant resolves under the new name. | S |
| NSP-07 | A path is resolved while one of its directories is being renamed. | It resolves fully under the old name or fully under the new one, never a mix of both. | S |
| NSP-08 | Rename to a name that already exists in the directory. | Rejected; nothing is overwritten silently. | S |
| NSP-12 | Delete a file from one directory while other paths to it exist. | Only that edge is removed, and the file is still reachable by the other paths. | S |
| NSP-13 | Delete the last path to a file. | The file is kept, reachable by its tags and its inode (as TAG-12). | S |
| NSP-14 | Delete a directory that has children. | Rejected; a directory can be deleted only when it is empty. | S |
| NSP-15 | Ask to delete a subtree recursively. | Rejected: there is no recursive delete; the client deletes the children first (NSP-14). | S |
| NSP-16 | Directory A is renamed into B while B is renamed into A. | Exactly one succeeds. | S |

## 9. Indexes (IDX)

Global indexes answer "all files whose tag X is v" and range queries over tag values. The
consistent hash ring holds pointers to index chunks, data lives in leaf chunks, and the replicas
of an index converge as CRDTs.

| ID | Scenario | Expected | Level |
|---|---|---|---|
| IDX-01 | Exact lookup of a hashed key. | One node is contacted. | S |
| IDX-02 | A range query on a range-partitioned index. | Only the nodes that own parts of the range are contacted. | S |
| IDX-03 | A range query on a hash-partitioned index. | Every node is asked, and the merged result is correct. | S |
| IDX-04 | Timestamps written in increasing order at a high rate. | Writes spread over many nodes (bucket and hash prefix), not all on the last one; a time-range query contacts only the buckets in the range. | S |
| IDX-05 | A leaf chunk becomes hot. | It splits: a new node joins as a Raft learner, catches up and takes over half of the range; no write is lost during the split. | S |
| IDX-06 | A hot index chunk splits off part of its range to a new node while it is written almost as fast as it can be copied. | The split finishes: copying to the new node stays faster than the chunk accepts new writes, and new writes are throttled whenever it would not. | S |
| IDX-07 | An index replica dies before passing on its latest additions. | The other replicas find out what they missed by gossip and timestamps, and nothing is lost. | S |
| IDX-08 | The same tag is added on one replica and removed on another at the same time. | The replicas converge to the right state; UUIDs keep adds and removes unambiguous. | S |
| IDX-09 | Two replicas of an index chunk reconcile. | They exchange only the CRDT entries the other has not acknowledged, and converge. | U, S |
| IDX-11 | Queries keep scanning every node for a tag that has no index. | A base B-tree index is created automatically, if there is space. | S |
| IDX-12 | An automatically created index is no longer used. | It is dropped after a while, and queries stay correct. | S |
| IDX-13 | An index is created for a tag that is already on many files. | It is filled in the background, and queries during that time are still correct (they scan where needed). | S |
| IDX-15 | A geospatial query with a rectangle across the antimeridian. | The correct files are returned. | C |
| IDX-16 | Index statistics: size, distinct values, value ranges. | Within a stated margin of the real numbers, and kept up to date by writes. | C |
| IDX-17 | The hash ring changes. | Only the pointers on the ring change; no index chunk migrates. | S |

## 10. Query endpoints (QRY)

The SPARQL layer, built in a separate project, runs on top of these endpoints: a starting set,
expansion along edges, filters, and terminal operations (sort, distinct, collect), streamed
between nodes and to the client. Results larger than memory are buffered on disk.

| ID | Scenario | Expected | Level |
|---|---|---|---|
| QRY-01 | A pipeline: start, expand, filter, collect. | The same result as a single-node reference implementation on the same data. | S |
| QRY-02 | Results are streamed to the requesting node. | Data goes straight to the requester, not through intermediate nodes. | S |
| QRY-03 | Two large pipelines are merged. | Past the memory limit, the merge spills to disk, and the result is complete. | C |
| QRY-04 | A node dies during a query. | Idempotent stages are retried on another replica, otherwise the query fails with a clear error; no result is returned twice. | S |
| QRY-05 | A query times out while a hundred identical queries wait. | One retry runs; the others fail at once with the same error instead of piling up (fail fast). | S |
| QRY-06 | A result larger than the soft limit. | It is cut off and marked as incomplete; configuration cannot raise the soft limit above the hard limit. | S |
| QRY-08 | A traversal to a file that is reachable. | The file is always found, even when the planner picks a slow route. | S |
| QRY-09 | A query reads a strong file while it is being written. | It sees the file either before or after the write. | S |
| QRY-10 | A query calls a plugin function (vector k nearest neighbours), or a function that does not exist. | The plugin runs the function; an unknown function gives a clear error. | S |
| QRY-11 | Any query. | It is recorded in the access statistics used for indexing and placement. | S |
| QRY-12 | A result larger than the node's memory. | It is buffered on disk, and the client gets all of it. | C, S |
| QRY-13 | A client reads a large result. | It is streamed: the first rows arrive before the query finishes, and no node holds the whole result in memory. | S |

## 11. Plugins and jobs (PLG)

Users submit plugins: handlers, value types, index kinds and query functions. GraphFS has no
built-in handlers. A user registers each handler with a trigger: a condition on an object's tags
(including keys inside document values) and relationships, and a mode (every change, first only,
periodic). Handlers run as jobs on a node that holds a replica of the object they work on.

| ID | Scenario | Expected | Level |
|---|---|---|---|
| PLG-01 | A handler whose trigger is in "every change" mode. | It runs once per committed change, in commit order. | S |
| PLG-02 | A handler whose trigger is in "first only" mode. | It runs once, when the file first appears. | S |
| PLG-03 | A handler whose trigger is in "periodic" mode, on a file that changes a million times a second. | It runs once per period, not once per change. | S |
| PLG-04 | The node running a job dies halfway through. | The job is retried on another replica, and the result is as if it had run once. | S |
| PLG-06 | A plugin throws, or hangs. | The file system is unaffected; the job is marked failed after a timeout, and other jobs go on. | C |
| PLG-07 | A plugin streams events to an outside system. | Every event is delivered at least once, and duplicates can be recognised by event ID. | S |
| PLG-08 | A user-submitted handler reads JSON, CSV or JSON-LD files and writes tags. | It runs on the node that holds the file, without sending the file over the network. | C |
| PLG-09 | A scan of dependency files finds a vulnerable library version. | The owners of the affected projects are notified once each. | S |

## 12. Security and permissions (SEC)

The nodes and their operators are trusted; there are no Byzantine faults. Security is about end
users. The roles are reader, writer, index creator, placement (only queries of users with this role count towards placement) and plugin submitter (the highest, since plugins run arbitrary code). Rights are
create, read, update and delete given separately for files and metadata and are inherited from parents.

| ID | Scenario | Expected | Level |
|---|---|---|---|
| SEC-01 | A reader tries to write. | Rejected. | S |
| SEC-02 | A writer with rights on `/home/a` writes into `/home/b`. | Rejected in `/home/b`, allowed in `/home/a`. | S |
| SEC-03 | A user may create files but not delete them. | Delete is rejected. | S |
| SEC-04 | A user may change a file's content but not its metadata. | Metadata changes are rejected. | S |
| SEC-05 | A right is revoked while the user is working. | Nothing is allowed after the revocation is committed, and it reaches every node within a stated time. | S |
| SEC-06 | Rights given through a group (as in Unix). | They work exactly like rights given directly. | S |
| SEC-07 | A user without the index-creator role creates an index. | Rejected. | S |
| SEC-08 | A user registers a plugin with and without the plugin-submitter role. | Registering works only with the role; once registered, the plugin's handlers run automatically on matching changes, whoever makes them. | S |
| SEC-09 | Every endpoint of the API. | None returns secrets: keys, tokens, environment or configuration secrets. | S, A |
| SEC-10 | A query matches files the user cannot read. | They are not in the results, nor in counts or other aggregates. | S |

## 13. Configuration (CFG)

Some settings belong to one node (a YAML file); others belong to the whole cluster and are given
on any node and spread to all.

| ID | Scenario | Expected | Level |
|---|---|---|---|
| CFG-01 | A cluster setting is changed on one node. | Every node eventually gets it; per-node settings stay local. | S |
| CFG-02 | A soft limit is set above its hard limit. | Rejected. | U |
| CFG-03 | An invalid value: `k = 0`, a negative slack, a heartbeat interval longer than `declareDead`. | The node refuses to start, and says which value is wrong. | U |
| CFG-04 | Two cluster settings are changed on two nodes at once. | All nodes end up with the same, last value. | S |
| CFG-05 | `k` is raised for existing files. | Repair adds the missing replicas gradually, and I2 holds for the new `k`. | S |
| CFG-06 | The heartbeat interval and `declareDead` are changed in a running cluster. | No node is declared dead because of the change. | S |

## 14. Several clusters (MCL)

Instead of namespaces inside one cluster, GraphFS starts separate clusters. A new cluster is
cheap (two superblocks and an empty file), and several clusters can share disks, each allocating
space lazily up to its cap.

| ID | Scenario | Expected | Level |
|---|---|---|---|
| MCL-01 | Start a second cluster on the same machines. | It starts in seconds and uses almost no disk. | M |
| MCL-02 | Two clusters share one disk. | Neither can read the other's files, and their membership is separate. | M |
| MCL-03 | A cluster reaches its cap. | Allocation fails; the data already stored is safe. | C |
| MCL-04 | The caps of the clusters on one disk add up to more than the disk. | Allowed. When the disk has no free space left, allocation fails for every cluster, even below its cap, and the data already stored is safe. | C |
| MCL-05 | Reserved space of several clusters on one disk. | Never more is reserved than the disk has. | C |

## 15. Standards conformance (CNF)

The data model has to express everything that DCAT-AP 3 and PROV-O can, through standalone tags
with URIs and relationships between them. These tests are a checklist of both vocabularies plus
round trips.

| ID | Scenario | Expected | Level |
|---|---|---|---|
| CNF-01 | Every DCAT-AP 3 class (Catalog, Dataset, Distribution, Data Service, Agent, and the supporting classes). | Each can be expressed; the checklist records how. | F |
| CNF-02 | Every DCAT-AP 3 property, with its range and cardinality. | Each can be expressed, and the mandatory ones can be enforced (TAG-09). | F |
| CNF-03 | The PROV-O starting-point terms (Entity, Activity, Agent, `wasGeneratedBy`, `used`, `wasDerivedFrom`, `wasAttributedTo`, `wasAssociatedWith`, `actedOnBehalfOf`, `startedAtTime`, `endedAtTime`). | Each can be expressed. | F |
| CNF-04 | Import a DCAT-AP catalogue in RDF, then export it. | The exported graph is isomorphic to the imported one. | F |
| CNF-05 | Blank nodes, language-tagged literals and typed literals. | They survive the round trip unchanged. | F |
| CNF-06 | One resource described by several entities. | It is stored once, and a change to it is seen from all of them. | F |
| CNF-07 | A provenance chain: an ETL script generated a dataset at the request of a person acting for a manager. | Querying from the dataset to the manager follows the chain correctly. | F |

## 16. Architecture rules (ARC)

| ID | Scenario | Expected | Level |
|---|---|---|---|
| ARC-01 | The modules that use RocksDB, LMDB, JVector and the Raft library. | Each library is used in exactly one module, so upgrading or replacing it touches one module. | A |
| ARC-02 | Dependencies between modules. | No cycles, and the core modules do not depend on the network module. | A |
| ARC-03 | Every part that has alternatives (placement, index partitioning, consistency level, time synchronisation). | It sits behind an interface, and its reference implementation can be tested alone. | A |
| ARC-04 | The public API module. | It depends on no implementation module. | A |
| ARC-05 | Every class that implements `ClusterWide` (everything sent between nodes), and the types of its fields. | Every field is `ClusterWide`, a primitive, a `String`, a `UUID` or a collection of these; none is `NodeLocal`; no class implements both ([data model](data-model.md#rules)). | A |

## 17. Thrashing (THR)

Long runs with a mixed workload (creates, renames, links, deletes, tag changes, queries) and
random faults. They check the [global invariants](#global-invariants) after every step, and save
the seed of every run so that a failure can be replayed.

| ID | Scenario | Expected | Level |
|---|---|---|---|
| THR-01 | Random node kills and restarts, never more than a minority of any group at once. | I1 to I7 hold throughout; I2 and I6 once the run is quiet. | S, T |
| THR-02 | Random partitions and healing, with message loss and reordering. | I1, I4 and I5 hold throughout; the rest once healed and quiet. | S, T |
| THR-03 | THR-01 and THR-02 with clock drift within the allowed factor and disks filling up. | The same, plus no lease held twice (RFT-10). | S, T |
| THR-04 | A 24-hour run on the multi-node cluster. | The same, and memory and disk use stay bounded. | M, T |

## 18. Known limitations (LIM)

What GraphFS deliberately does not do. Each test checks that GraphFS refuses or degrades in the
documented way, rather than failing silently.

| ID | Scenario | Expected | Level |
|---|---|---|---|
| LIM-01 | Millions of sensors writing at nanosecond resolution in real time. | Not supported: the client must batch writes into chunks; the documented throughput limit holds. | S |
| LIM-02 | Thousands of tiny writes per second to one file. | Rejected or batched, with an error that says why. | S |
| LIM-03 | A node lies about holding a file. | Out of scope (no Byzantine faults), and documented as such. | |
| LIM-04 | A majority of a file's replicas is lost for good. | The file is read-only or unavailable until an administrator recreates its group with a provided tool. | S |
| LIM-05 | The time at which a measurement was taken. | The application's responsibility: GraphFS stores it as a tag and does not synchronise it. | |
| LIM-06 | The cluster as a whole falls below quorum. | Health shows a degraded state; strong writes are refused; reads are allowed with a warning. | S |
| LIM-07 | A handler or job that is not idempotent. | The plugin author's responsibility: handlers and jobs run at least once and may be retried on another replica; GraphFS does not check idempotency, and documents this. | |

## Use cases and the tests that cover them

| use case | tests |
|---|---|
| Data catalogue: DCAT-AP metadata, provenance, a dataset reachable from several projects | TAG-02, NSP-03, NSP-12, CNF-01 to CNF-07, IDX-11 |
| Social networks: entities from entity linking, links between posts, semantic search | TAG-02, TAG-10, QRY-10, PLG-07 |
| High-rate sensor time series | IDX-04, RFT-12, LIM-01, LIM-02, CON-04 |
| Huge files, transferred in large chunks | STO-12, STO-13, RFT-06, PLC-11 |
| Traversal-driven placement (Wikipedia, Linux history, Twitter) | PLC-10 to PLC-19, THR-01 |
| Vulnerable dependencies in many projects | PLG-08, PLG-09 |
| Labs whose data must never mix | MCL-02, SEC-02 |

## Open decisions

| # | question | tests waiting for it |
|---|---|---|
| D3 | Deleting a standalone tag that is still referenced: refuse, delete and drop the references, or keep it until the last reference goes? | TAG-03 |
| D5 | Creating a file under a missing directory: refuse, or create the directories (`mkdir -p`)? | NSP-02 |
