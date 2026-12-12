# GraphFS: the architecture as a C4 model

This directory holds the architecture of GraphFS as a [C4](https://c4model.com) model in
[Structurizr DSL](https://docs.structurizr.com/dsl). It follows the consultations, the test plan
([`tests.md`](../tests.md)) and the data model ([`data-model.md`](../data-model.md)). The code
level (C4 level 4) is left out: each component is a future module, and its contract is in words.

"Component" here is the C4 level. Everywhere else (issues, `AGENTS.md`, the roadmap) a component
is called a **module**, so that the word does not clash with the domain language in
[`GLOSSARY.md`](../../GLOSSARY.md).

The components are small on purpose. A component is described in at most a few sentences and
uses at most five others, so that one person or one agent can build it from a one-page brief
without reading the rest of the model.

**[architecture.pdf](architecture.pdf)**: a map of the node's components on page 1, then every
view, one per page.

- [Working on one component](#working-on-one-component)
- [Files](#files)
- [What the model contains](#what-the-model-contains)
- [Rules](#rules)
- [Groups](#groups)
- [Decisions from the consultations](#decisions-from-the-consultations)
- [Changes against tests.md and data-model.md](#changes-against-testsmd-and-data-modelmd)
- [Open decisions](#open-decisions)
- [Rendering](#rendering)

## Working on one component

1. Read the [rules](#rules).
2. Run `python3 c4.py brief <component>`, for example `python3 c4.py brief raftHost`. It prints
   the component's description, kind and language, every component it uses with that component's
   description, every component that uses it, its rows of `tests.md`, and its open decisions.
3. That is the whole context. Other groups, the full `tests.md` and the transcripts of the
   consultations are not needed.

To change the model, edit the file of the component's group and run `./render.sh`. It validates
the model, checks the rules and rebuilds the PDF.

## Files

| file | what it holds |
|---|---|
| `workspace.dsl` | the entry point: includes every other file |
| `model/context.dsl` | people and external systems (L1) |
| `model/containers.dsl` | the containers of GraphFS (L2) |
| `model/node/<group>.dsl` | the components of one group of the node, and the relationships within the group |
| `model/links/<group>.dsl` | the relationships from one group to lower groups and to other containers |
| `model/client.dsl` | the components of the client library |
| `model/testbench.dsl` | the test bench: the simulator and the other test containers |
| `model/deployment.dsl` | production, simulation and test cluster |
| `views/` | one file per view; `views/styles.dsl` colours components by kind |
| `c4.py` | `check`: the rules below; `brief`: the context of one component |
| `render.sh` | validate, check, export and render into `architecture.pdf` |
| `architecture.typ` | the PDF: the map of components, then the views |
| `diagrams/workspace.json` | the exported model, read by `c4.py` and `architecture.typ` |

Identifiers are flat and unique (`raftHost`, `objectStore`), so `grep -rn raftHost model` finds
every line that mentions a component.

## What the model contains

| level | views | what they show |
|---|---|---|
| L1 context | `Context` | GraphFS, the data user, the operator, the plugin author, the SPARQL layer and the other systems around it |
| L2 containers | `Containers`, `TestBench` | the node process, its data disk and metadata store, the client library, the admin CLI; the test bench |
| L3 components | `C3-01` to `C3-16`, `C3-Client`, `C3-Simulator` | one view per group of the node: the group and everything it uses |
| dynamic | `D1` to `D7` | creating a file, two concurrent writes, a stale address, a node failure, a query pipeline, an adaptive migration, a tag change reaching a plugin |
| deployment | `Deploy-Production`, `Deploy-Simulation`, `Deploy-TestCluster` | racks and sites; many nodes in one JVM (levels S and T); real processes on small disks (level M) |

The node has 79 components in 16 groups. The client library has 2, the admin CLI 1 and the
simulator 5. The node is Kotlin on the JVM, except the nine components of the storage engine
below `objectStore`, which are a Rust library in the same process (D16, rule 8). Rust components
have a dashed border in the views and on the map.

## Rules

1. **One responsibility.** A component's description says what it does, what it offers and what
   it needs, in at most a few sentences. Its contract is that description plus the labels of
   its relationships.
2. **At most five dependencies** on other components of the node. Exceptions: `apiServer`, which
   routes every request, and `nodeAssembly`, which builds the node. More than five means the
   component should be split.
3. **At most one external library per component**, and each library in one component only
   (ARC-01). Such a component is an adapter behind a port.
4. **Dependencies go down.** A component uses only components of its own group or of a lower
   group, and there are no cycles (ARC-02). A lower component reaches a higher one only through
   a port or a feed it defines itself: `raftCore` defines the StateMachine port that
   `objectStateMachine` implements, and indexes and plugins follow `changeFeed`.
5. **Each component has a kind**, which says how it is built and tested:

   | kind | meaning |
   |---|---|
   | `pure` | no I/O, no time, no messages; tested with inputs alone |
   | `state-machine` | sans-I/O: takes a message, a timer or a request with the current time, and returns effects (send, set a timer, persist, reply). This is what makes the simulated cluster deterministic and replayable (level S). |
   | `service` | combines other components on one node |
   | `port` | an interface others depend on, with a reference implementation |
   | `adapter` | wraps one external library |
   | `root` | builds the node (`nodeAssembly`) |

6. **Ambient components are not drawn.** Every state machine runs on `runtime` and exchanges
   messages through `wire`, and any component may publish metrics to `telemetry`. Each protocol
   component owns its message types and registers them with `wire`.
7. **Alternatives sit behind a port** (ARC-03) and carry the tag `Variation point` and a
   `variants` property, such as `placementPolicy` (simple, adaptive) or `partitioning` (hash,
   range, time buckets). The first variant listed is the reference implementation.
8. **Rust only in the storage engine** (D16). The components of group 2 below `objectStore` are
   a Rust library that the node calls through FFM; the rest of the node is Kotlin.
   - Kotlin enters the engine only through `objectStore` (its `disk` variant) and `kvStore`, and
     the engine never calls back into Kotlin.
   - Calls are coarse: one per batch of changes or per range read, never one per block.
   - A call never blocks the carrier thread of a virtual thread: the engine takes requests and
     completes them from its own threads.
   - Content stays in native buffers, from the engine to the network, and is not copied into
     the Java heap.

   [`kotlin-vs-rust.md`](../kotlin-vs-rust.md#recommendation) says why.

`python3 c4.py check` checks rules 1 to 4, 7 and 8, and that every test of `tests.md` at a
functional level is covered by some component or test container.

## Groups

From the bottom layer up:

| # | group | what it is |
|---|---|---|
| 1 | Runtime | the seam between the logic and the world: clocks, timers, messages, transport, time sync, metrics |
| 2 | Storage | one node's disk: superblocks, WAL, allocator, inode table, content, lists, RocksDB, deferred writes, and `objectStore` over them; all but `objectStore` are the Rust storage engine (D16) |
| 3 | Algorithms | hash ring, CRDTs, sketches (Bloom, IBLT, count-min) |
| 4 | Cluster | membership by gossip, topology, ring ownership, cluster config |
| 5 | Replication | one Raft group per object, consistency levels, two-phase commit, anti-entropy, change feed, jobs |
| 6 | Placement | placement policy (simple and the adaptive placer of `FileBalancing`), access statistics, repair, migrations |
| 7 | Indexes | global indexes over tag values: catalog, router, partitioning, leaf chunks, B-tree, the index SPI with vector and geo indexes, local tag index |
| 8 | Index upkeep | chunk split and move, index replication, index builder, index advisor |
| 9 | Objects | IDs, the replicated state of one object, the object service, the locator |
| 10 | Content and metadata | content, chunking of huge files, tags, schema, relationships |
| 11 | Namespace | paths, link, rename, copy, delete |
| 12 | Security | authentication, authorization, grants, secrets |
| 13 | Query | the pipeline contract for the SPARQL layer, its coordinator and stages, merge and spill, limits, functions |
| 14 | Plugins | the plugin SPI and the plugin host; no built-in handlers |
| 15 | Operations | node config, health, admin operations |
| 16 | API | the API server and the node's assembly |

## Decisions from the consultations

The structure of the model rests on these decisions. The line numbers point into the
transcripts of the consultations.

- **No master.** Every node runs the same process. An object is coordinated by the nodes that
  hold its replicas, in a Raft group of its own; Ceph-like monitors were rejected (869–933).
- **Every variant behind an interface**, one implemented first and the others kept in reserve
  (4114–4126, 4483–4486). Each library in one module, checked by architecture tests (4913–4948).
- **Peers by gossip**, failure detection by local time of receipt, no TrueTime and no hybrid
  logical clocks; time synchronisation behind an interface (2336–2371, 4442–4486).
- **A grace period before repair**, and repair throttled (938–944, 5312–5318).
- **Storage on a raw block device**: two superblocks, a WAL ring buffer, inode remaps;
  copy-on-write for large writes and RocksDB for small deferred writes, as in Ceph BlueStore
  (1959–2105, 3874–3923).
- **Global indexes on a consistent hash ring that holds pointers to chunks**; data only in leaf
  chunks; hot chunks split through a Raft learner; replicas converge as CRDTs (1004–1044,
  2138–2147, 4039–4054, 5006–5007).
- **Several consistency levels** per object and tag; strong reads from the Raft leader
  (3825–3849, 4815–4840, 5012–5027).
- **Adaptive, distributed placement** with rent-or-buy, as simulated in `FileBalancing`
  (1310–1401, 1644–1646, 2252–2276).
- **Plugins** for handlers, types, index kinds and functions, submitted by users; jobs run at
  least once (2882–3043, 5043–5053). Since then: no built-in handlers, each handler is registered
  with a trigger, and idempotency is the plugin author's job (LIM-07).
- **Separate clusters instead of namespaces**, with lazy allocation up to a cap and optional
  preallocation (5209–5272).
- **The SPARQL layer is a separate project**; GraphFS offers pipeline endpoints (3028–3042,
  5058–5061).
- **Build in parts, then join them around one use case end to end** (4972–4991).
- **Kotlin first**, compiled with C2 from the start; Rust was weighed for tail latency and set
  aside for the start (4745–4770). D16 proposes Rust for the storage engine alone.

## Changes against tests.md and data-model.md

- **Node-local storage types.** `data-model.md` (rule 3) makes `LocalInode`, `DiskId` and
  `DiskAddress` `internal` to "the storage module". With the storage engine in Rust (D16) they
  are Rust types that never reach Kotlin: the API of `objectStore` speaks ObjectIds, versions,
  byte ranges and batches, and a remap entry gives a `GlobalInode`. If D16 is decided for Kotlin
  instead, storage is ten Kotlin modules and `internal` does not reach across them. The types
  then live in a storage-only API module, stay marked `@NodeLocal`, and the architecture tests
  check that no group other than Storage uses them.
- **The storage tests run in Rust.** The level C tests of the engine (STO, MCL-03 to MCL-05) run
  as `cargo test` (`engineTests`). Level S wraps the `memory` variant of `objectStore`
  (`simStorage`), so it never runs the real engine: the engine's crash recovery is tested at
  levels C and M only.
- **WAL and RocksDB together.** `tests.md` (section 6) has both, and so does the model: `wal`
  logs batches of changes, while `deferredWrites` stages small content writes in `kvStore`.
- **"The Raft library"** in ARC-01 depends on D12 below.

## Open decisions

D1 to D10 are in [`tests.md`](../tests.md#open-decisions). D11 to D15 come from the transcripts,
D16 from [comparing Kotlin and Rust](../kotlin-vs-rust.md). Each is named in the `open` property
of the components it affects.

| # | question | components | transcript |
|---|---|---|---|
| D11 | One Raft group per object, or one per set of replica nodes (fewer groups, but a migration then changes groups)? | `raftHost` | 925–933, 2087–2089 |
| D12 | Our own sans-I/O Raft (deterministic in the simulator, sleeping groups, shared heartbeats), or a library such as MicroRaft behind a port? | `raftCore` | 3924–3930 |
| D13 | Metadata on the same nodes as the content, or on other nodes? | `placementPolicy`, `chunking` | 1116–1137, 4397–4415 |
| D14 | A layer of virtual nodes between the placer and the physical nodes? | `topology`, `placementPolicy` | 1986–2039 |
| D15 | Where the time-bucket metadata of time series lives: in a GraphFS index, or in an external key-value store? | `partitioning` | 4350–4354, 5301–5309 |
| D16 | The storage engine (group 2 below `objectStore`) in Rust, as the model now has it, or in Kotlin? Rust pays off only if someone on the team writes it comfortably ([`kotlin-vs-rust.md`](../kotlin-vs-rust.md#recommendation)). | the nine engine components, `objectStore`, `simStorage`, `engineTests` | 4745–4770 |

## Rendering

`./render.sh` needs Docker (images `structurizr/structurizr` and `plantuml/plantuml`), Python 3
and Typst. It writes `diagrams/workspace.json`, one PlantUML file and one SVG per view, and
`architecture.pdf`.

To browse and lay out the views interactively:

```sh
docker run -it --rm -p 8080:8080 -v "$PWD":/usr/local/structurizr structurizr/structurizr local
```

and open <http://localhost:8080>.
