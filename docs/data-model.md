# GraphFS: data model types

Most values in GraphFS are numbers or strings underneath: node IDs, inode numbers, versions,
timestamps, sizes, names. As raw `Int`, `Long` and `String`, the compiler cannot tell a node ID
from a disk ID, or a local inode from a global one. Each such mix-up is a bug that shows only on
another node or after a migration. This document gives each meaning its own Kotlin type, so that
mixing two of them up does not compile.

It is a proposal for the shared model module. The code below compiles as it stands (Kotlin 2.4,
with `java.util.UUID`, `java.math.BigDecimal` and `kotlin.time` imported). Test IDs such as
INO-02 refer to [tests.md](tests.md).

- [What can be mixed up](#what-can-be-mixed-up)
- [Rules](#rules)
- [1. Objects: identity, address, slot](#1-objects-identity-address-slot)
- [2. Cluster and nodes](#2-cluster-and-nodes)
- [3. Versions, Raft and consistency](#3-versions-raft-and-consistency)
- [4. Time](#4-time)
- [5. Sizes, positions and content](#5-sizes-positions-and-content)
- [6. Namespace](#6-namespace)
- [7. Tags and relationships](#7-tags-and-relationships)
- [8. Indexes and the hash ring](#8-indexes-and-the-hash-ring)
- [9. Requests, jobs, security and configuration](#9-requests-jobs-security-and-configuration)
- [What this changes against the consultations](#what-this-changes-against-the-consultations)

## What can be mixed up

| what | underneath | types |
|---|---|---|
| an object's identity, its address in the cluster, its slot on a disk | `UUID`, `"1.3.4:f81d…@1"`, `Long` | `ObjectId`, `GlobalInode`, `LocalInode` |
| nodes, disks, racks, sites | `Int` | `NodeId`, `DiskId`, `RackId`, `SiteId` |
| versions and counters | `Long` | `ContentVersion`, `MetadataVersion`, `EdgesVersion`, `RaftTerm`, `LogIndex`, `Generation`, `HeartbeatVersion`, `RingEpoch`, `ConfigVersion`, `InodeSequence` |
| times | `Long` | `WallTime`, `MonotonicTime`, `TagValue.Timestamp` |
| sizes and positions | `Long` | `ByteSize`, `ContentOffset`, `DiskAddress`, `ChunkIndex` |
| names | `String` | `Name`, `Path`, `TagKey`, `RelationType`, `Iri`, `LanguageTag`, `UserId` |
| identifiers of requests and parts | `UUID` | `ClusterId`, `RaftGroupId`, `RequestId`, `JobId`, `StreamId`, `EventId`, `TagId`, `RelationshipId` |
| positions on the hash ring | `Long` | `KeyHash`, `RingToken` |
| links between objects | | `HierarchyEdge`, `Relationship` |

## Rules

1. **One type per meaning.** Every ID, version, time, size and name is a value class. A value
   class costs nothing at run time where it is a field, a parameter or a return value. It is
   boxed when nullable, inside generic collections (`List<ObjectId>`, map keys) and when used
   through an interface such as `Comparable` or `ClusterWide`. Hot paths (the placer, index
   pages) keep primitive arrays inside, as the placer in `FileBalancing` does, and use the typed
   values at their interfaces.
2. **Identity, address and slot are three things.** Compare objects and key maps by `ObjectId`.
   Send `GlobalInode` between nodes. Only the storage module uses `LocalInode`.
3. **Node-local values never leave their node.** Every value type implements one of two
   interfaces, `NodeLocal` or `ClusterWide`. `Transport.send` takes only a `ClusterWide`, so
   sending a node-local value does not compile. The compiler cannot see inside a message, so
   test ARC-05 checks the rest: every field of a `ClusterWide` class is `ClusterWide` too (or a
   primitive, a `String`, a `UUID`, or a collection of these), and no class implements both
   interfaces. A node-local type that one module owns is also `internal` to that module
   (`LocalInode`, `DiskId`, `DiskAddress`), so no other module can even name it.
4. **A value that exists is valid.** Constructors check their input: a `Name` has no slash, a
   `NodeId` is not negative, `k` is at least 1. Code that receives one does not check again.
5. **Arithmetic only where it means something.** An offset plus a size is an offset, and two
   offsets differ by a size. Two versions cannot be added, and nothing can be added to an ID.

```kotlin
/**
 * A value that means something only on the node that made it: a slot on its disk, a position on
 * its disk, a reading of its clock. It must never reach another node.
 */
interface NodeLocal

/**
 * A value that means the same on every node, so it can be sent to another node. Every class sent
 * between nodes is ClusterWide, and so are the types of its fields (ARC-05).
 */
interface ClusterWide

/** The only way to send something to another node. It takes nothing that is not ClusterWide. */
interface Transport {
    fun send(to: NodeId, message: ClusterWide)
}
```

## 1. Objects: identity, address, slot

An object is anything with its own replicas: a file, a directory, an entity (such as a project
or a person), a chunk of a huge file, or a chunk of an index. Each object has three kinds of
number, and mixing them up is the bug this whole document is about:

- **`ObjectId`** is *which* object it is: a UUID given when the object is created. It never
  changes, also not when the object migrates. Tags, relationships, permissions and the placer refer to objects by it.
- **`GlobalInode`** is *where* the object is now: the nodes holding its replicas, its
  `ObjectId`, and a sequence number that grows with every change of the replicas. This is what
  nodes send each other. It goes stale when the object migrates or is
  repaired, and a stale one is redirected (INO-02).
- **`LocalInode`** is where one node keeps the object's header: a slot of the inode table on its
  disk. It means nothing on any other node.

```kotlin
/**
 * The identity of an object: a random UUID given by the node that creates the object, never
 * changed and never reused. Nodes give out IDs without asking each other (INO-07).
 */
@JvmInline
value class ObjectId(val value: UUID) : ClusterWide {
    companion object {
        fun random() = ObjectId(UUID.randomUUID())
    }
}

/** The nodes holding an object's replicas: sorted, no duplicates, at least one. */
data class ReplicaSet(val nodes: List<NodeId>) : ClusterWide {
    init {
        require(nodes.isNotEmpty()) { "a replica set needs a node" }
        require(nodes.zipWithNext().all { (a, b) -> a.value < b.value }) { "not sorted or repeated: $nodes" }
    }

    operator fun contains(node: NodeId) = node in nodes

    override fun toString() = nodes.joinToString(".") { it.value.toString() }

    companion object {
        /** Any order, repeats allowed. (Kotlin does not allow `vararg` of a value class.) */
        fun of(nodes: Collection<NodeId>) = ReplicaSet(nodes.distinct().sortedBy { it.value })
    }
}

/**
 * Counts the changes of an object's replica set: 1 at creation, and one more with every migration
 * and repair. Of two GlobalInodes of the same object, the one with the higher sequence is newer,
 * so a lookup only follows a remap to a higher sequence and remap chains never form a cycle
 * (INO-03). The inode index and the location caches keep only the highest they have seen.
 */
@JvmInline
value class InodeSequence(val value: Long) : Comparable<InodeSequence>, ClusterWide {
    init {
        require(value >= 1) { "an inode sequence starts at 1, not $value" }
    }

    fun next() = InodeSequence(value + 1)
    override fun compareTo(other: InodeSequence) = value.compareTo(other.value)

    companion object {
        val FIRST = InodeSequence(1)
    }
}

/**
 * Where an object is now. Two GlobalInodes of the same object differ after a migration, so do not use
 * them as map keys or to tell whether two references mean the same object: use [id].
 */
data class GlobalInode(val holders: ReplicaSet, val id: ObjectId, val sequence: InodeSequence) : ClusterWide {
    fun sameObject(other: GlobalInode) = id == other.id

    /** Whether this is a later address of the same object than [other]. */
    fun isNewerThan(other: GlobalInode): Boolean {
        require(sameObject(other)) { "different objects: $id and ${other.id}" }
        return sequence > other.sequence
    }

    override fun toString() = "$holders:$id@${sequence.value}"
}

/**
 * A slot of the inode table on this node's disk, and how many times the slot has been reused. A
 * slot is reused after a delete, and the generation tells the new object from the old one.
 * Internal to the storage module, so no other module, and so no other node, can name it.
 */
@JvmInline
internal value class LocalInode(val packed: Long) : NodeLocal {
    val slot: Int get() = (packed ushr 32).toInt()
    val generation: Int get() = packed.toInt()

    companion object {
        fun of(slot: Int, generation: Int) =
            LocalInode((slot.toLong() shl 32) or (generation.toLong() and 0xFFFF_FFFFL))
    }
}
```

The lookups between them:

```kotlin
/** The storage module's tables. */
internal interface InodeTables {
    /** The header slot of an object this node holds, or null if it holds none. */
    fun slotOf(id: ObjectId): LocalInode?

    /** Where an object that left this node went: the inode remaps of the disk layout (INO-02). */
    fun movedTo(id: ObjectId): GlobalInode?
}

/**
 * Where every object in the cluster is now: a global index keyed by [ObjectId]. An entry is added
 * when the object is created, and the placers update it on every migration and repair. An update
 * with a lower [InodeSequence] than the entry's is ignored. A lookup falls back to it when the
 * trail of remap entries is lost (INO-05).
 */
interface InodeIndex {
    fun current(id: ObjectId): GlobalInode?
}

/** Where a node last heard that objects are. Redirects update it, but never to a lower sequence (INO-03). */
interface LocationCache {
    fun lastKnown(id: ObjectId): GlobalInode?
    fun learn(address: GlobalInode)
}
```

An example of one file's life:

| step | `ObjectId` | `GlobalInode` | `LocalInode` |
|---|---|---|---|
| node 7 creates a file with replicas on nodes 1, 3, 4 | `f81d…` | `1.3.4:f81d…@1` | node 1: slot 40; node 3: slot 5; node 4: slot 91 |
| node 4 dies; repair copies the file to node 6 | `f81d…` | `1.3.6:f81d…@2` | node 6: slot 17; slot 91 on node 4 is invalid when it returns, and freed |
| the placer migrates the replica from node 1 to node 2 | `f81d…` | `2.3.6:f81d…@3` | node 2: slot 8; node 1 remembers `f81d… → 2.3.6:f81d…@3` |

The inode index follows each step: `f81d…` maps to `1.3.4@1`, then `1.3.6@2`, then `2.3.6@3`. Every
tag, relationship and permission that refers to the file holds `f81d…` all along. None of
them is rewritten by the repair or the migration.

## 2. Cluster and nodes

```kotlin
/** One cluster. A node refuses to join a cluster with another ID (MEM-03). */
@JvmInline
value class ClusterId(val value: UUID) : ClusterWide

/** A node (server). */
@JvmInline
value class NodeId(val value: Int) : ClusterWide {
    init {
        require(value >= 0) { "node id out of range: $value" }
    }
}

/** Where a node can be reached. Not its identity: a node keeps its NodeId when its address changes. */
data class NodeAddress(val host: String, val port: Int) : ClusterWide

@JvmInline
value class RackId(val value: Int) : ClusterWide

@JvmInline
value class SiteId(val value: Int) : ClusterWide

/** Where a node stands, for spreading replicas over racks and sites (I3). */
data class FailureDomain(val site: SiteId, val rack: RackId) : ClusterWide

/** Grows each time a node restarts, so heartbeats from before a restart lose. */
@JvmInline
value class Generation(val value: Long) : Comparable<Generation>, ClusterWide {
    override fun compareTo(other: Generation) = value.compareTo(other.value)
}

/** Grows with every heartbeat within one generation. */
@JvmInline
value class HeartbeatVersion(val value: Long) : Comparable<HeartbeatVersion>, ClusterWide {
    override fun compareTo(other: HeartbeatVersion) = value.compareTo(other.value)
}

/** The newest heartbeat of a node that gossip has carried: a later generation always wins. */
data class Heartbeat(val generation: Generation, val version: HeartbeatVersion) : Comparable<Heartbeat>, ClusterWide {
    override fun compareTo(other: Heartbeat) =
        compareValuesBy(this, other, { it.generation }, { it.version })
}
```

## 3. Versions, Raft and consistency

An object has three versions, because its content, metadata and edges change independently and
at different consistency levels (RFT-05). A Raft group belongs to one replica set and serves every
object that set holds, so it has an ID of its own, kept when a dead member is replaced. A migration
of one object moves it to the group of its new replica set.

```kotlin
@JvmInline
value class ContentVersion(val value: Long) : Comparable<ContentVersion>, ClusterWide {
    fun next() = ContentVersion(value + 1)
    override fun compareTo(other: ContentVersion) = value.compareTo(other.value)
}

@JvmInline
value class MetadataVersion(val value: Long) : Comparable<MetadataVersion>, ClusterWide {
    fun next() = MetadataVersion(value + 1)
    override fun compareTo(other: MetadataVersion) = value.compareTo(other.value)
}

@JvmInline
value class EdgesVersion(val value: Long) : Comparable<EdgesVersion>, ClusterWide {
    fun next() = EdgesVersion(value + 1)
    override fun compareTo(other: EdgesVersion) = value.compareTo(other.value)
}

/** What a client saw, and what a compare-and-swap checks against (RFT-01, CON-09). */
data class ObjectVersion(val content: ContentVersion, val metadata: MetadataVersion, val edges: EdgesVersion) : ClusterWide

@JvmInline
value class RaftTerm(val value: Long) : Comparable<RaftTerm>, ClusterWide {
    override fun compareTo(other: RaftTerm) = value.compareTo(other.value)
}

@JvmInline
value class LogIndex(val value: Long) : Comparable<LogIndex>, ClusterWide {
    override fun compareTo(other: LogIndex) = value.compareTo(other.value)
}

/** A Raft group: the nodes of one replica set and every object they hold together. */
@JvmInline
value class RaftGroupId(val value: UUID) : ClusterWide

/** An entry of a Raft log. */
data class LogPosition(val term: RaftTerm, val index: LogIndex) : ClusterWide

/** How many replicas acknowledge a write (CON). A file is ALL or QUORUM; only tags can be EVENTUAL (CON-07). */
enum class ConsistencyLevel : ClusterWide { ALL, QUORUM, EVENTUAL }

/** How many replicas each object keeps. */
@JvmInline
value class ReplicationFactor(val k: Int) : ClusterWide {
    init {
        require(k >= 1) { "k must be at least 1, not $k" }
    }
}
```

## 4. Time

There are three times, and they must not be confused:

- **`WallTime`** comes from the node's NTP-synchronised clock. It is comparable between nodes,
  but only up to the NTP error. It is used for provenance (`created-at`, `updated-at`).
- **`MonotonicTime`** is a reading of this node's monotonic clock. It is used for timeouts,
  leases (measured as durations here, with the drift factor as a margin) and the last heartbeat
  heard from each node (MEM-07). It is node-local.
- **`TagValue.Timestamp`** is a time that belongs to the data, such as when a measurement was
  taken. GraphFS stores it and does not interpret it (LIM-05).

```kotlin
/** Milliseconds since the epoch from the node's NTP-synchronised clock. */
@JvmInline
value class WallTime(val epochMillis: Long) : Comparable<WallTime>, ClusterWide {
    override fun compareTo(other: WallTime) = epochMillis.compareTo(other.epochMillis)
}

/** A reading of this node's monotonic clock. Meaningless on another node or after a restart. */
@JvmInline
value class MonotonicTime(val nanos: Long) : Comparable<MonotonicTime>, NodeLocal {
    operator fun minus(other: MonotonicTime): Duration = (nanos - other.nanos).nanoseconds
    operator fun plus(duration: Duration) = MonotonicTime(nanos + duration.inWholeNanoseconds)
    override fun compareTo(other: MonotonicTime) = nanos.compareTo(other.nanos)

    companion object {
        fun now() = MonotonicTime(System.nanoTime())
    }
}
```

## 5. Sizes, positions and content

```kotlin
@JvmInline
value class ByteSize(val bytes: Long) : Comparable<ByteSize>, ClusterWide {
    init {
        require(bytes >= 0) { "negative size: $bytes" }
    }

    operator fun plus(other: ByteSize) = ByteSize(bytes + other.bytes)
    override fun compareTo(other: ByteSize) = bytes.compareTo(other.bytes)
}

/** A position in an object's content. */
@JvmInline
value class ContentOffset(val bytes: Long) : Comparable<ContentOffset>, ClusterWide {
    init {
        require(bytes >= 0) { "negative offset: $bytes" }
    }

    operator fun plus(size: ByteSize) = ContentOffset(bytes + size.bytes)
    operator fun minus(other: ContentOffset) = ByteSize(bytes - other.bytes)
    override fun compareTo(other: ContentOffset) = bytes.compareTo(other.bytes)
}

data class ByteRange(val start: ContentOffset, val size: ByteSize) : ClusterWide {
    val end: ContentOffset get() = start + size
}

/** Which chunk of a chunked object, counted from 0. */
@JvmInline
value class ChunkIndex(val value: Int) : ClusterWide

data class ChunkRef(val index: ChunkIndex, val range: ByteRange, val chunk: ObjectId) : ClusterWide

/** How an object's content is stored. */
sealed interface ContentLayout : ClusterWide {
    data object Empty : ContentLayout

    /** Stored with the object, on each of its replicas. */
    data class Inline(val size: ByteSize) : ContentLayout

    /** Split into chunks, each an object with replicas of its own, possibly chunked again (STO-12). */
    data class Chunked(val chunks: List<ChunkRef>) : ContentLayout
}

/** One of this node's disks. Internal to the storage module. */
@JvmInline
internal value class DiskId(val value: Int) : NodeLocal

/** A position on one of this node's disks. Internal to the storage module. */
@JvmInline
internal value class DiskAddress(val bytes: Long) : NodeLocal
```

## 6. Namespace

A name belongs to the edge between a directory and its child, not to the child. One file can
then have different names in different directories (NSP-03), and renaming a directory changes one
edge, however many objects are below it (NSP-06). A path is what a client types. It is not an
identity: an object can have many paths, and a rename above changes them.

```kotlin
enum class ObjectKind : ClusterWide { FILE, DIRECTORY, ENTITY, CHUNK, INDEX_CHUNK }

/** One component of a path. */
@JvmInline
value class Name(val value: String) : ClusterWide {
    init {
        require(value.isNotEmpty() && '/' !in value && value != "." && value != "..") { "invalid name: '$value'" }
        require(value.none { it.isISOControl() }) { "control character in name: '$value'" }
    }
}

/** A path from the root. Resolve it to a [GlobalInode] and keep that, not the path. */
data class Path(val names: List<Name>) : ClusterWide {
    override fun toString() = names.joinToString("/", prefix = "/") { it.value }

    companion object {
        fun parse(text: String): Path {
            require(text.startsWith("/")) { "not an absolute path: $text" }
            return Path(text.split('/').filter { it.isNotEmpty() }.map(::Name))
        }
    }
}

/**
 * A directory entry: [child] is called [name] in [parent]. Stored on both ends: the parent
 * lists its children, the child lists its parents.
 */
data class HierarchyEdge(val parent: ObjectId, val name: Name, val child: ObjectId) : ClusterWide
```

## 7. Tags and relationships

Tags hold data. Relationships link objects. A tag value never holds an `ObjectId`, so every link
between objects is a `Relationship`, stored on both ends and followed either way (TAG-02). This
is the split RDF makes between datatype properties and object properties, which keeps the
mapping to DCAT-AP and PROV-O direct (CNF):

- A triple whose object is a literal becomes a tag.
- A triple whose object is a resource outside GraphFS becomes a tag with an `Iri` value.
- A triple whose object is a GraphFS object becomes a `Relationship`.

```kotlin
/** An absolute IRI, such as `http://www.w3.org/ns/dcat#Dataset`. */
@JvmInline
value class Iri(val value: String) : ClusterWide {
    init {
        require(':' in value && value.none { it.isWhitespace() }) { "not an IRI: '$value'" }
    }
}

/** A BCP 47 language tag, such as `cs` or `en-GB`. */
@JvmInline
value class LanguageTag(val value: String) : ClusterWide

/** The name of a tag: a short name (`project`) or an IRI (`http://www.w3.org/ns/dcat#keyword`). */
@JvmInline
value class TagKey(val value: String) : ClusterWide {
    init {
        // Kept exactly as given, never trimmed or normalised (TAG-11).
        require(value.isNotEmpty()) { "a tag key cannot be empty" }
    }
}

/**
 * The identity of one tag on one object. Two equal tags on two objects (two shops at one
 * address, TAG-04) have different IDs, so removing one from an index never removes the other,
 * and index replicas can merge adds and removes as a CRDT (IDX-08).
 */
@JvmInline
value class TagId(val value: UUID) : ClusterWide

data class Tag(val id: TagId, val key: TagKey, val value: TagValue) : ClusterWide

/**
 * The type of a tag value. Each pair of tag key and type has its own index (TAG-07). Values of
 * different types sort in the order of this enum, as MongoDB sorts BSON types, so `> 5` never
 * matches text (TAG-08).
 */
enum class ValueType : ClusterWide { BOOL, NUMBER, TEXT, LANG_TEXT, TIMESTAMP, IRI, TYPED, GEO, VECTOR, DOCUMENT }

sealed class TagValue(val type: ValueType) : ClusterWide {
    data class Bool(val value: Boolean) : TagValue(ValueType.BOOL)
    data class Integer(val value: Long) : TagValue(ValueType.NUMBER)
    data class Decimal(val value: BigDecimal) : TagValue(ValueType.NUMBER)
    data class Text(val value: String) : TagValue(ValueType.TEXT)
    data class LangText(val value: String, val language: LanguageTag) : TagValue(ValueType.LANG_TEXT)

    /** A time that belongs to the data, such as when a measurement was taken. */
    data class Timestamp(val value: java.time.Instant) : TagValue(ValueType.TIMESTAMP)

    /** A link to something outside GraphFS: a web page, a Wikidata item, a vocabulary term. */
    data class IriValue(val value: Iri) : TagValue(ValueType.IRI)

    /** A literal of a datatype GraphFS does not interpret, kept as written (CNF-05). */
    data class Typed(val lexical: String, val datatype: Iri) : TagValue(ValueType.TYPED)

    data class Geo(val latitude: Double, val longitude: Double) : TagValue(ValueType.GEO) {
        init {
            require(latitude in -90.0..90.0 && longitude in -180.0..180.0) { "not a position: $latitude, $longitude" }
        }
    }

    class Vector(val values: FloatArray) : TagValue(ValueType.VECTOR) {
        override fun equals(other: Any?) = other is Vector && values.contentEquals(other.values)
        override fun hashCode() = values.contentHashCode()
    }

    data class Document(val fields: Map<TagKey, TagValue>) : TagValue(ValueType.DOCUMENT)
}

/**
 * The order of range indexes and sorting: by type first, then by value. GEO, VECTOR and DOCUMENT
 * values have their own index kinds (R-tree, vector index) and no order here.
 */
object TagValueOrder : Comparator<TagValue> {
    override fun compare(a: TagValue, b: TagValue): Int {
        if (a.type != b.type) return a.type.compareTo(b.type)
        return when (a) {
            is TagValue.Bool -> a.value.compareTo((b as TagValue.Bool).value)
            is TagValue.Integer, is TagValue.Decimal -> number(a).compareTo(number(b))
            is TagValue.Text -> a.value.compareTo((b as TagValue.Text).value)
            is TagValue.LangText -> compareValuesBy(a, b as TagValue.LangText, { it.value }, { it.language.value })
            is TagValue.Timestamp -> a.value.compareTo((b as TagValue.Timestamp).value)
            is TagValue.IriValue -> a.value.value.compareTo((b as TagValue.IriValue).value.value)
            is TagValue.Typed -> compareValuesBy(a, b as TagValue.Typed, { it.datatype.value }, { it.lexical })
            is TagValue.Geo, is TagValue.Vector, is TagValue.Document -> error("${a.type} values have no order")
        }
    }

    private fun number(v: TagValue): BigDecimal = when (v) {
        is TagValue.Integer -> BigDecimal.valueOf(v.value)
        is TagValue.Decimal -> v.value
        else -> error("not a number: $v")
    }
}

/** The type of a relationship: a short name or an IRI (`prov:wasDerivedFrom`, `dcat:distribution`). */
@JvmInline
value class RelationType(val value: String) : ClusterWide

@JvmInline
value class RelationshipId(val value: UUID) : ClusterWide

/** A directed, typed link between two objects, with tags of its own (TAG-14). */
data class Relationship(
    val id: RelationshipId,
    val type: RelationType,
    val from: ObjectId,
    val to: ObjectId,
    val tags: List<Tag> = emptyList(),
) : ClusterWide
```

## 8. Indexes and the hash ring

A key's hash and a node's token are positions on the same ring. They differ in type so that a
hash is never stored as a token: the owner of a hash is the node with the first token at or
after it.

```kotlin
/** One global index: the values of one tag key, of every type, compared as BSON values (TAG-07, TAG-08). */
@JvmInline
value class IndexId(val key: TagKey) : ClusterWide

enum class Partitioning : ClusterWide { HASH, RANGE, TIME_BUCKETS }

/** Where an index key falls on the hash ring. */
@JvmInline
value class KeyHash(val value: Long) : ClusterWide

/** A position on the ring that a node owns. */
@JvmInline
value class RingToken(val value: Long) : ClusterWide

/** Grows with every change of the ring's ownership (MEM-13, MEM-14). */
@JvmInline
value class RingEpoch(val value: Long) : Comparable<RingEpoch>, ClusterWide {
    override fun compareTo(other: RingEpoch) = value.compareTo(other.value)
}

/** One entry of a global index: [owner] has a tag [tag] with this value. */
data class IndexEntry(val index: IndexId, val value: TagValue, val owner: ObjectId, val tag: TagId) : ClusterWide
```

## 9. Requests, jobs, security and configuration

```kotlin
/** A client's request. A retry carries the same ID and is applied once (RFT-03). */
@JvmInline
value class RequestId(val value: UUID) : ClusterWide

@JvmInline
value class JobId(val value: UUID) : ClusterWide

/** One stream of query results between nodes (QRY-02). */
@JvmInline
value class StreamId(val value: UUID) : ClusterWide

/** An event a plugin sends out; receivers drop duplicates by it (PLG-07). */
@JvmInline
value class EventId(val value: UUID) : ClusterWide

@JvmInline
value class PluginId(val value: String) : ClusterWide

@JvmInline
value class UserId(val value: String) : ClusterWide

@JvmInline
value class GroupId(val value: String) : ClusterWide

sealed interface Principal : ClusterWide {
    data class User(val id: UserId) : Principal
    data class Group(val id: GroupId) : Principal
}

/** Only queries of users with [PLACEMENT] count towards placement (PLC-17). */
enum class Role : ClusterWide { READER, WRITER, INDEX_CREATOR, PLACEMENT, PLUGIN_SUBMITTER }

enum class Operation : ClusterWide { CREATE, READ, UPDATE, DELETE }

enum class GrantTarget : ClusterWide { DIRECTORY, FILE, METADATA }

/**
 * A right of a user or group to do [operation] on [target]s below [root]. The root is an object,
 * not a path, so renaming the directory keeps the right on it.
 */
data class Grant(val holder: Principal, val operation: Operation, val target: GrantTarget, val root: ObjectId) : ClusterWide

/** Grows with every change of the cluster-wide configuration (CFG-04). */
@JvmInline
value class ConfigVersion(val value: Long) : Comparable<ConfigVersion>, ClusterWide {
    override fun compareTo(other: ConfigVersion) = value.compareTo(other.value)
}
```

## What this changes against the consultations

- **The inode suffix becomes a permanent `ObjectId`.** In the consultations, the suffix was
  unique only within its set of nodes and changed with a migration, and tags held local IDs that had
  to be translated on every migration. Here every object gets a UUID when it is created, which
  never changes, so tags, relationships and permissions hold it directly. A migration rewrites nothing
  outside the migrated object (INO-06 has nothing left to translate), and provenance gets a
  permanent identifier (INO-09). `LocalInode` stays only as the slot on the disk.
- **Names live on hierarchy edges.** The last consultation stored the last component of the name
  on the object. On the edge, rename still changes one record, and a file can have a different
  name in each directory, as discussed earlier (the rename is an operation on the edge).
- **`location` is no longer a stored tag.** Paths come from hierarchy edges. A path index can be
  added as a derived index, but it is not the source of truth. That leaves the tag key
  `location` free for users, for example for coordinates, which was the clash in TAG-07.
- **Objects link only through relationships.** Tag values hold data, never `ObjectId`s, so there
  is no second, one-way kind of link to keep consistent.
- **The inode index.** An inode whose remap entry is gone is looked up by its `ObjectId` in the
  inode index (`InodeIndex`), which the placers update on every migration and repair (INO-05).

