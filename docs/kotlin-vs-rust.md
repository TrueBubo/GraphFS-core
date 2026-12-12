# Kotlin or Rust for GraphFS

The consultations settled on starting in Kotlin, compiled with the C2 compiler from the start,
and porting later if it turns out to be needed. This document compares the two languages part by
part for GraphFS. It shows which parts favour which language, and which measurements should
make us revisit the choice.

Claims marked **(checked)** were verified by compiling code: a Rust sketch of the
[data model](data-model.md) (rustc 1.98) and Kotlin 2.4.20. Numbers come from the measurements
in [`FileBalancing/README.md`](../FileBalancing/README.md).

- [At a glance](#at-a-glance)
- [Where Kotlin is ahead](#where-kotlin-is-ahead)
- [Where Rust is ahead](#where-rust-is-ahead)
- [What does not depend on the language](#what-does-not-depend-on-the-language)
- [Recommendation](#recommendation)

## At a glance

| part of GraphFS | Kotlin (JVM) | Rust | favours |
|---|---|---|---|
| Placement (`FileBalancing`) | exists, tested, measured on three datasets | to be ported, and its results reproduced | Kotlin |
| Data model types | value classes, boxed in collections; "exactly one interface" checked by reflection | newtypes free everywhere; scope checks at compile time | Rust |
| Storage engine on a block device | O_DIRECT, off-heap memory through FFM; io_uring through libraries, not in the JDK | full control of layout, alignment and I/O; io_uring runtimes | Rust |
| RocksDB, LMDB | RocksJava (JNI), lmdbjava | `rocksdb` crate, `heed` | even |
| Vector index | JVector, used by Cassandra | other libraries; JVector is Java only | Kotlin |
| Raft | Apache Ratis, SOFAJRaft | openraft, raft-rs | even |
| Networking and concurrency | virtual threads and coroutines; data races possible | async Rust is harder to write; data races do not compile | Kotlin to write, Rust to trust |
| Tail latency, failure detection | GC pauses (sub-millisecond with ZGC), JIT warm-up | no GC | Rust |
| Memory per node | object headers, boxing, GC headroom | compact | Rust |
| Plugins | jars loaded at run time, same types | no stable ABI: C ABI or WASM | Kotlin |
| Sandboxed scripts | WASM (Chicory); the SecurityManager is gone | WASM (wasmtime) | even |
| Deterministic simulation (level S) | our own scheduler | madsim, turmoil | Rust |
| Architecture tests (level A) | ArchUnit; Gradle refuses module cycles | crate graph cannot have cycles; visibility rules; no ArchUnit | Kotlin, slightly |
| Conformance tests (level F) | Apache Jena, as the SPARQL layer uses | Oxigraph | Kotlin |
| Many nodes on one test machine | JVM start-up and warm-up | small binary, starts at once | Rust |
| Profiling and debugging | JFR, async-profiler, heap dumps | perf, flame graphs, tokio-console | even |
| Writing and changing code | faster | slower: ownership, lifetimes, async | Kotlin |

## Where Kotlin is ahead

1. **The placer exists.** `FileBalancing` holds the placers, their fuzz tests and invariant
   checks, simulations on Wikipedia, Linux and Twitter, and the charts. In Kotlin they move into
   GraphFS as they are. In Rust they are a port, and the results in its README have to be
   reproduced before the port can be trusted.
2. **Libraries GraphFS plans to use.** JVector, the planned vector index, is Java only.
   Apache Jena gives the RDF parsing and graph isomorphism for the CNF round trips, and is what
   the students building the SPARQL layer use. ArchUnit runs the level A tests. Rust has
   counterparts for Raft, RocksDB, LMDB and RDF, but not for JVector.
3. **Plugins.** A plugin is a jar loaded at run time, written in Kotlin or Java and using the
   same types as the core. Rust has no stable ABI, so a plugin either goes through a C ABI, where
   the types are lost at the boundary, or is compiled to WASM.
4. **Concurrency that is easy to write.** With virtual threads (JDK 21) or coroutines, gossip,
   Raft and query streams are written as plain sequential code. Async Rust (tokio) is the hardest
   part of the language: lifetimes across `.await`, `Send` bounds on futures, cancellation.
5. **Pace while the design changes.** Ten decisions are still open (D1 to D10 in
   [tests.md](tests.md#open-decisions)). A change in Kotlin stays local. In Rust it often ripples
   through ownership and lifetimes.
6. **Compile-time checks are closer than they look (checked).** `kotlinx.serialization`
   rejects, at compile time, a `@Serializable` message that has a field of a type without a
   serializer: `Serializer was not found for type 'LocalInode'`. If node-local types are not
   `@Serializable`, most of ARC-05 becomes a compile error in Kotlin too. ArchUnit then only has
   to forbid `@Contextual` on them, which is the way around the check.
7. **Familiarity.** The supervisors' examples in the consultations came from the JVM (Spring
   modules, the C2 compiler), so Kotlin code is easier for them to review.

## Where Rust is ahead

1. **No garbage collector.** In `FileBalancing` the slowest calls (10 to 80 ms, a few in millions
   of traversals) came from hash-table growth, a rebuild of a heap data structure, and garbage
   collection. Rust removes only the last of these, but in GraphFS it is the dangerous one: a
   pause longer than `declareDead` makes a live node look dead (MEM-05), and every pause adds to
   query tail latency. Generational ZGC keeps pauses under a millisecond, at the cost of CPU and
   spare heap.
2. **Memory.** Rust has no object headers and no boxing: a `Vec<ObjectId>` takes exactly as
   much memory as a `Vec<u64>` (checked). Kotlin value classes are boxed in collections and as
   nullable values. That is why `FileBalancing` needed its own `EdgeMap`, an open-addressing map
   from `Int`, which took the Wikipedia replay from 14.0 to 8.4 µs per traversal. In
   `PairMemoryCheck` the heap was 5 to 53 % above the estimated data, partly from file lists the
   estimate leaves out. With G1, large arrays wasted heap regions, so at that size the count-min
   sketch saved nothing. Memory per node is a stated requirement (a minimum of RAM per node).
3. **The storage engine.** Superblocks, the WAL ring buffer, block allocation, copy-on-write and
   direct I/O on block devices are byte-level work: aligned buffers, fixed layouts
   (`#[repr(C)]`), mmap, io_uring (tokio-uring, glommio, monoio). The JVM can do it too:
   - O_DIRECT through `ExtendedOpenOption.DIRECT`;
   - off-heap memory through FFM (final since JDK 22);
   - io_uring through libraries. JUring and jasyncfio cover files (JUring through FFM), and
     Netty's io_uring transport covers sockets. The JDK itself has io_uring only as a prototype
     in Project Loom.

   It takes more ceremony, there is no help from the compiler on layouts, and the io_uring
   libraries are younger and less used than Rust's runtimes.
4. **Stronger types (checked).**
   - A type chooses its scope through an associated type, so implementing a second scope is a
     compile error (E0119). Kotlin needs reflection to check the same thing.
   - A message struct with a `LocalInode` field does not compile.
   - Private fields mean a validating constructor cannot be bypassed.
   - `Send` and `Sync` rule out data races in the storage engine and the Raft code.
5. **Deterministic simulation.** Level S in [tests.md](tests.md#test-levels) runs every node in
   one process, with a seeded scheduler, so that every run can be replayed. Rust has libraries
   for this: madsim and turmoil. On the JVM it would be our own scheduler, and nothing could
   touch real threads, clocks or sockets outside it.
6. **Start-up and footprint.** A Rust node is a small binary that starts at once. Many nodes fit
   on one test machine (level M), and a new cluster starts in seconds (MCL-01). A JVM node needs
   warm-up before C2 has compiled the hot code. GraalVM native image removes the start-up time
   but also the JIT.

## What does not depend on the language

- **Other students' layers.** The SPARQL layer, the MCP tools and the other students' work reach
  the core through endpoints over the network, so they do not care what it is written in.
- **Black-box tests.** Thrashing (THR) and Jepsen-style tests treat the cluster as a black box.
  The whole test plan is language-neutral, so the same tests check a port.
- **The data model.** It ports almost mechanically, because objects refer to each other by ID,
  not by pointers. That is also what Rust's borrow checker needs.
- **RocksDB and LMDB.** They are C and C++ libraries either way.

## Recommendation

Kotlin for the node, with one exception decided now: **the storage engine in Rust**. This departs
from the consultations, which started everything in Kotlin, so it is open decision D16 in the
[architecture](architecture/README.md#open-decisions). The [C4 model](architecture/README.md)
already has it this way (rule 8 there).

### Component by component

The components are those of the [C4 model](architecture/README.md#groups), from the bottom
group up.

| group | components | language | why |
|---|---|---|---|
| 2 Storage | `blockDevice` | **Rust** | Raw devices, O_DIRECT, aligned buffers and io_uring: the byte-level I/O where Rust gains most. The JDK has no io_uring, and FFM gives no help with layouts. |
| 2 Storage | `superblock`, `wal`, `allocator`, `inodeTable`, `contentStore`, `listStore`, `deferredWrites` | **Rust** | Fixed on-disk layouts, checksums and crash-safe ordering of writes. They are the only users of `LocalInode`, `DiskId` and `DiskAddress`, which then never reach Kotlin. They are tested alone at level C, with `cargo test` on a test disk that crashes and tears writes. |
| 2 Storage | `kvStore` | **Rust** | RocksDB is C++ either way. `deferredWrites` stages its writes there, and a library belongs to one component (ARC-01), so it sits in the engine. `localTagIndex` and `geoIndex` reach it across the boundary. |
| 2 Storage | `objectStore` | Kotlin | The port the upper groups use. Its `memory` variant serves early work and the simulator; its `disk` variant is a thin FFM binding to the engine. |
| 1 Runtime | `runtime`, `transport`, `wire`, `timeSync`, `telemetry` | Kotlin | The seam the simulator replaces, so it must be in the simulator's language. `kotlinx.serialization` in `wire` rejects node-local fields at compile time (ARC-05); Netty and the Prometheus client are Java libraries. |
| 3 Algorithms | `hashRing`, `crdt`, `sketches` | Kotlin | Pure functions called on hot paths by Kotlin components. A call into Rust for each ring lookup or sketch update would cost more than it saves; primitive arrays keep them allocation-free, as in `DemandPlacer`. |
| 4 Cluster | `membership`, `topology`, `ringOwnership`, `clusterConfig` | Kotlin | State machines run by the simulator at level S. `membership` too, despite MEM-05: a Rust heartbeat thread keeps running while the JVM is paused for GC, so it would hide the pause from the cluster instead of removing it. ZGC is the fix. |
| 5 Replication | `raftCore`, `raftLog`, `raftHost`, `consistency`, `twoPhaseCommit`, `antiEntropy`, `changeFeed`, `jobRunner` | Kotlin | The protocols that level S exists to test: seeded, replayable runs need them in the simulator's language. If D12 picks a Raft library, Apache Ratis and SOFAJRaft are on the JVM. |
| 6 Placement | `adaptivePlacer` | Kotlin | It is `FileBalancing`: already Kotlin, tested and measured on three datasets. A port would first have to reproduce those results. |
| 6 Placement | `placementPolicy`, `simplePlacer`, `accessStats`, `repair`, `mover` | Kotlin | The port and the state machines around the placer, run at level S. |
| 6 Placement | `bulkTransfer` | Kotlin | A state machine (resuming, checksums) tested at level S. The bytes it moves stay in native buffers between the engine and Netty, so Rust would add nothing to the data path. |
| 7 Indexes | `indexCatalog`, `partitioning`, `indexRouter`, `indexChunk`, `geoIndex`, `localTagIndex` | Kotlin | Read by the Kotlin query code on every request; a call into Rust per lookup would cost more than it saves. `geoIndex` and `localTagIndex` keep their tables in `kvStore` across the boundary, in batched calls. |
| 7 Indexes | `btreeStore` | Kotlin | LMDB is C either way, and lmdbjava reads its memory-mapped pages without copying. |
| 7 Indexes | `vectorIndex` | Kotlin | JVector, the planned vector index, is Java only. |
| 8 Index upkeep | `chunkSplitMove`, `indexReplication`, `indexBuilder`, `indexAdvisor` | Kotlin | Splits through Raft learners and CRDT merges are distributed protocols, tested at level S. |
| 9 Objects | `idAllocator`, `objectStateMachine`, `objectService`, `locator` | Kotlin | The replicated state of an object implements the StateMachine port of `raftCore` and runs at level S. Most open decisions (D1 to D10) change this code, and in Kotlin such a change stays local. |
| 10 Content and metadata | `contentService`, `chunking`, `tagService`, `schemaValidator`, `relationshipService` | Kotlin | Domain logic with no byte-level work, shaped by open decisions (D3, D4, D13); content passes through as native buffers. |
| 11 Namespace | `pathResolver`, `namespaceOps`, `deleteJob` | Kotlin | Domain logic with no byte-level work, shaped by open decisions (D5 to D8). |
| 12 Security | `authn`, `authz`, `grantStore`, `secrets` | Kotlin | No performance pressure; grants are replicated state, tested at level S. |
| 13 Query | `queryEndpoints`, `queryCoordinator`, `stageRunner`, `mergeSpill`, `queryGuard`, `functionRegistry` | Kotlin | Serves the SPARQL layer, which is built on the JVM (Apache Jena). Stages stream results as plain sequential code on virtual threads, and functions come from plugins. `mergeSpill` spills through `objectStore` in large runs. |
| 14 Plugins | `pluginSpi`, `pluginHost`, `builtinParsers`, `jsonLdParser` | Kotlin | A plugin is a jar that uses the core's own types. Rust has no stable ABI, so plugins would need a C ABI, where the types are lost, or WASM. Jackson and Titanium are Java libraries. |
| 15 Operations | `nodeConfig`, `health`, `adminOps` | Kotlin | Configuration and administration, with no performance pressure. |
| 16 API | `apiServer`, `nodeAssembly` | Kotlin | The HTTP edge (Ktor) and the wiring: `nodeAssembly` binds every port to its production or simulated implementation, and loads the engine library. |
| client library | `clientApi`, `clientSession` | Kotlin | Runs inside JVM applications such as the SPARQL layer; other languages use the node's endpoints. |
| admin CLI | `adminCommands` | Kotlin | Shares `clientApi` with the client library; no performance pressure. |
| simulator | `simScheduler`, `simNetwork`, `simStorage`, `simClock`, `faultPlan` | Kotlin | Must be in the language of the code it drives: one seeded scheduler over every node in one JVM. `simStorage` wraps the `memory` variant, so the Rust engine is never simulated. |

Of the test containers, `engineTests` is Rust (`cargo test` of the engine alone) and
`clusterScripts` is shell; the rest are Kotlin, because they use the simulator, ArchUnit or
Apache Jena.

### Why the storage engine is in Rust

The engine is a Rust library inside the node's process, called through FFM.

- **Rust gains most here** ([above](#where-rust-is-ahead), point 3): raw devices, O_DIRECT,
  aligned buffers, fixed on-disk layouts, io_uring.
- **The boundary exists already.** `objectStore` is a port with two variants, `memory` and
  `disk`, and the engine is the `disk` variant. Its API speaks object IDs, versions, byte ranges
  and batches, so `LocalInode`, `DiskId` and `DiskAddress` stay inside Rust. Rule 3 of the
  [data model](data-model.md) then holds by construction.
- **Its tests need no simulator.** Every STO test except STO-12 and STO-13 (huge files across
  nodes), and MCL-03 to MCL-05, is at level C: one module alone, with crash points and torn
  writes. They run as `cargo test` on a test disk written in Rust. Level S uses the `memory`
  variant, so the simulator stays all Kotlin and deterministic, and level M runs the real
  engine.
- **Less for the GC.** Content and the engine's caches live outside the Java heap, and they are
  most of what would fill it.
- **Now, not after measurements.** The measurement that would justify a port (I/O overhead)
  needs a finished Kotlin engine, so porting later means writing the hardest byte-level code
  twice. The engine does not hold anyone up: everything above it works against the `memory`
  variant in the meantime.

### What it costs, and what keeps the cost down

- **The boundary is two components, not one.** Kotlin enters the engine through `objectStore`
  and through `kvStore`, because `localTagIndex` and `geoIndex` keep their tables in RocksDB.
  The engine never calls back into Kotlin.
- **Coarse calls.** One call per batch of changes (one Raft apply) or per range read, never one
  per block.
- **No blocking calls into Rust.** A call that waits for the disk pins the carrier thread of a
  virtual thread. The engine takes requests and completes them from its own threads.
- **No copies into the heap.** `bulkTransfer` moves its 16 MB chunks in native buffers that
  Netty sends directly.
- **Level S never runs the real engine.** A crash in the simulator keeps the acknowledged
  batches of the `memory` variant. The engine's own recovery is tested at levels C and M only.
- **Two toolchains.** Cargo next to Gradle, and a C ABI that neither compiler checks. The
  architecture tests check the Rust crates through `cargo metadata` instead of ArchUnit.
- **People.** It pays off only if someone on the team writes Rust comfortably. If nobody does,
  decide D16 for Kotlin: the engine stays behind the same port, and a later port stays possible.

### Keeping a fuller port possible


- **Language-neutral wire format.** Define messages between nodes in a schema such as Protocol
  Buffers, so that a Rust node can join a Kotlin cluster and modules can be ported one at a time.
- **Allocation-free hot paths from the start.** Use primitive arrays, as `DemandPlacer` does,
  and record GC pauses in every S and M run.
- **Revisit the choice** when a measurement shows one of these:
  - a GC pause makes a live node look dead, or GC dominates p99 latency;
  - memory per node goes over the stated minimum;
  - if D16 was decided for Kotlin: the storage engine is held back by I/O overhead that neither
    FFM nor an io_uring library removes, such as copies between heap and native memory, or file
    I/O that blocks the carrier threads of virtual threads.
