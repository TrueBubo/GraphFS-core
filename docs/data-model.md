# GraphFS: data model types

Most values in GraphFS are numbers or strings underneath: node IDs, inode numbers, versions,
timestamps, sizes, names. As raw `Int`, `Long` and `String`, the compiler cannot tell a node ID
from a disk ID, or an object's identity from its address. Each such mix-up is a bug that shows only on
another node or after a migration. This document gives each meaning its own Kotlin type, so that
mixing two of them up does not compile.

It is a proposal for the shared model module. The code below compiles as it stands (Kotlin 2.4,
with `java.util.UUID`, `java.math.BigDecimal` and `kotlin.time` imported). Test IDs such as
INO-02 refer to [tests.md](tests.md).

- [What can be mixed up](#what-can-be-mixed-up)
- [Rules](#rules)
- [1. Objects: identity and address](#1-objects-identity-and-address)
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
| an object's identity, its address in the cluster | `UUID`, `"1.3.4:f81d…@1"`, `"1.3.4@1"` | `ObjectId`, `GlobalInode`, `Location` |
| nodes, disks, racks, sites | `Int` | `NodeId`, `DiskId`, `RackId`, `SiteId` |
| versions and counters | `Long` | `ContentVersion`, `TagVersion`, `RelationshipVersion`, `RaftTerm`, `LogIndex`, `Generation`, `HeartbeatVersion`, `RingEpoch`, `ConfigVersion`, `InodeSequence` |
| times | `Long` | `WallTime`, `MonotonicTime`, `Bson.DateTime` |
| sizes and positions | `Long` (a `DiskLocation` is an `Int` and a `Long`) | `ByteSize`, `ContentOffset`, `DiskAddress`, `DiskLocation`, `ChunkIndex` |
| names | `String` | `Name`, `Path`, `TagKey`, `RelationType`, `UserId`, `CollectionName` |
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
2. **Identity and address are two things.** Compare objects and key maps by `ObjectId`.
   Send `GlobalInode` between nodes.
3. **Node-local values never leave their node.** Every value type implements one of two
   interfaces, `NodeLocal` or `ClusterWide`. `Transport.send` takes only a `ClusterWide`, so
   sending a node-local value does not compile. The compiler cannot see inside a message, so
   test ARC-05 checks the rest: every field of a `ClusterWide` class is `ClusterWide` too (or a
   primitive, a `String`, a `UUID`, or a collection of these), and no class implements both
   interfaces. A node-local type that one module owns is also `internal` to that module
   (`DiskId`, `DiskAddress`, `DiskLocation`), so no other module can even name it.
4. **A value that exists is valid.** Constructors check their input: a `Name` has no slash, a
   `NodeId` is not negative, `k` is at least 1. Code that receives one does not check again.
5. **Arithmetic only where it means something.** An offset plus a size is an offset, and two
   offsets differ by a size. Two versions cannot be added, and nothing can be added to an ID.

```kotlin
/**
 * A value that means something only on the node that made it: a position on its disk, a reading
 * of its clock. It must never reach another node.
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

## 1. Objects: identity and address

An object is anything with its own replicas: a file (which can hold content, children, or both),
an entity (such as a project or a person), a chunk of a huge file, or a chunk of an index. Each object has two kinds of
number, and mixing them up is the bug this whole document is about:

- **`ObjectId`** is *which* object it is: a UUID given when the object is created. It never
  changes, also not when the object migrates. Tags, relationships, permissions and the placer refer to objects by it.
- **`GlobalInode`** is *where* the object is now: the nodes holding its replicas, its
  `ObjectId`, and a sequence number that grows with every change of the replicas. This is what
  nodes send each other. It goes stale when the object migrates or is
  repaired, and a stale one is redirected (INO-02).

There is no third, node-local number. A node finds the header of a replica it holds by the
`ObjectId`, in its inode table, which gives the header's `DiskLocation`: which of the node's
disks holds it, and where on that disk. An `ObjectId` is never reused, so a stale reference can
never reach a different object, and the table needs no slot numbers or generations to tell a new
object from a deleted one.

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

    /** The same address without the object's ID, for a table keyed by [ObjectId]. */
    val location get() = Location(holders, sequence)

    override fun toString() = "$holders:$id@${sequence.value}"
}

/**
 * Where an object is, without saying which object: what a table keyed by [ObjectId] stores, since
 * the key already names it. [of] gives back the full address.
 */
data class Location(val holders: ReplicaSet, val sequence: InodeSequence) : ClusterWide {
    fun of(id: ObjectId) = GlobalInode(holders, id, sequence)

    override fun toString() = "$holders@${sequence.value}"
}
```

The lookups between them:

```kotlin
/** The storage module's tables. */
internal interface InodeTables {
    /** Where the header of an object this node holds is on the disk, or null if it holds none. */
    fun headerOf(id: ObjectId): DiskLocation?

    /**
     * Where an object that left this node went: the inode remaps of the disk layout (INO-02). A remap
     * entry is keyed by the object's ID, so it keeps only the [Location].
     */
    fun movedTo(id: ObjectId): Location?
}

/** The name of a collection in a [Storage]: the entries of one index. */
@JvmInline
value class CollectionName(val value: String) : ClusterWide

/**
 * An operation that a [Storage] provides: its name, such as `get` or `set`, and the types of its
 * parameters, so that two operations of the same name are told apart. Node-local, because a class
 * reference means nothing to another process.
 */
data class Signature(val name: String, val parameterTypes: List<kotlin.reflect.KClass<*>>) : NodeLocal {
    companion object {
        fun of(name: String, vararg parameterTypes: kotlin.reflect.KClass<*>) = Signature(name, parameterTypes.toList())
    }
}

/** Where indexes keep their entries: its operations, each under its own [Signature]. */
interface Storage<In, Out> {
    val operations: HashMap<Signature, (In) -> Out>

    /** The operation under [signature]. Throws if this storage has none. */
    operator fun get(signature: Signature): (In) -> Out = operations.getValue(signature)
}

/**
 * A map from keys to values. The inode index, the location caches and the global tag and
 * relationship indexes ([GenericIndex]) are all indexes.
 */
interface Index<KeyType, ValueType, StorageType : Storage<*, *>> {
    /** Where the index keeps its entries. */
    fun storage(): StorageType

    /** The collection in [storage] that holds the entries. */
    fun collectionName(): CollectionName

    /** `index[key]`: the value stored under [key], or null if there is none. */
    operator fun get(key: KeyType): ValueType?

    /** `index[key] = value`: stores [value] under [key], adding the entry or replacing the one there. */
    operator fun set(key: KeyType, value: ValueType)
}

/** An index whose keys are ordered, so that it can return every entry in a range of keys. */
interface RangeQueryable<KeyType : Comparable<KeyType>, ValueType> {
    /** `index[from..to]`: the entries with a key in [range], both ends included, in key order. */
    operator fun get(range: ClosedRange<KeyType>): Sequence<Pair<KeyType, ValueType>>

    /** `index[from..<to]`: the entries with a key in [range], the end excluded, in key order. */
    operator fun get(range: OpenEndRange<KeyType>): Sequence<Pair<KeyType, ValueType>>
}

/**
 * Where every object in the cluster is now. An entry is added when the object is created, and the
 * placers set it on every migration and repair. A set with a lower [InodeSequence] than the
 * entry's is ignored. A lookup falls back to it when the trail of remap entries is lost (INO-05).
 */
interface InodeIndex<StorageType : Storage<*, *>> : Index<ObjectId, GlobalInode, StorageType> {
    override fun collectionName() = CollectionName("_inode")
}

/**
 * Where a node last heard that objects are. Redirects set its entries. A set with a lower
 * [InodeSequence] than the entry's is ignored (INO-03).
 */
interface LocationCache<StorageType : Storage<*, *>> : Index<ObjectId, GlobalInode, StorageType> {
    override fun collectionName() = CollectionName("_location")
}
```

An example of one file's life:

| step | `ObjectId` | `GlobalInode` | inode tables |
|---|---|---|---|
| node 7 creates a file with replicas on nodes 1, 3, 4 | `f81d…` | `1.3.4:f81d…@1` | nodes 1, 3 and 4 each map `f81d…` to the header they wrote |
| node 4 dies; repair copies the file to node 6 | `f81d…` | `1.3.6:f81d…@2` | node 6 maps `f81d…` to its new header; node 4 drops its stale copy when it returns |
| the placer migrates the replica from node 1 to node 2 | `f81d…` | `2.3.6:f81d…@3` | node 2 maps `f81d…` to its new header; node 1 frees its copy and remembers `f81d… → 2.3.6@3` |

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

An object has three versions, because its content, its tags and its relationships change
independently and at different consistency levels (RFT-05). Hierarchy edges are links between
objects too, so they count under the relationship version. A Raft group belongs to one replica set and serves every
object that set holds, so it has an ID of its own, kept when a dead member is replaced. A migration
of one object moves it to the group of its new replica set.

```kotlin
@JvmInline
value class ContentVersion(val value: Long) : Comparable<ContentVersion>, ClusterWide {
    fun next() = ContentVersion(value + 1)
    override fun compareTo(other: ContentVersion) = value.compareTo(other.value)
}

/** Grows with every change of the object's tags. */
@JvmInline
value class TagVersion(val value: Long) : Comparable<TagVersion>, ClusterWide {
    fun next() = TagVersion(value + 1)
    override fun compareTo(other: TagVersion) = value.compareTo(other.value)
}

/** Grows with every change of the object's relationships and hierarchy edges. */
@JvmInline
value class RelationshipVersion(val value: Long) : Comparable<RelationshipVersion>, ClusterWide {
    fun next() = RelationshipVersion(value + 1)
    override fun compareTo(other: RelationshipVersion) = value.compareTo(other.value)
}

/** What a client saw, and what a compare-and-swap checks against (RFT-01, CON-09). */
data class ObjectVersion(val content: ContentVersion, val tags: TagVersion, val relationships: RelationshipVersion) : ClusterWide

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
- **`Bson.DateTime`** in a tag is a time that belongs to the data, such as when a measurement was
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

/** A position on one of this node's disks, without saying which. Internal to the storage module. */
@JvmInline
internal value class DiskAddress(val bytes: Long) : NodeLocal

/** A position on a given disk of this node. Internal to the storage module. */
internal data class DiskLocation(val disk: DiskId, val address: DiskAddress) : NodeLocal
```

## 6. Namespace

A name belongs to the edge between a parent and its child, not to the child. One file can then
have different names under different parents (NSP-03), and renaming a file changes one edge,
however many objects are below it (NSP-06). There is no separate directory kind: any file can
have children, and content as well. "Directory" is only an informal name for a file with
children. A path is what a client types. It is not an identity: an object can have many paths,
and a rename above changes them.

```kotlin
enum class ObjectKind : ClusterWide { FILE, ENTITY, CHUNK, INDEX_CHUNK }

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
 * A parent-child link: [child] is called [name] under [parent]. Stored on both ends: the parent
 * lists its children, the child lists its parents.
 */
data class HierarchyEdge(val parent: ObjectId, val name: Name, val child: ObjectId) : ClusterWide
```

## 7. Tags and relationships

Tags hold data. Relationships link objects. A tag value never holds an `ObjectId`, so every link
between objects is a `Relationship`, stored on both ends and followed either way (TAG-02).

Tags and relationships are not RDF. A tag key and a relation type are names that users choose,
and a tag value is plain BSON. RDF is one format that can be mapped onto them, for DCAT-AP and
PROV-O (CNF). The mapping lives outside these types, in the conformance suite: an IRI is stored as
text, and a language-tagged or typed literal as a document of its parts.

```kotlin
/** The name of a tag, such as `project` or `size`. */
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

data class Tag(val id: TagId, val key: TagKey, val value: Bson) : ClusterWide

/**
 * A BSON value: the value of a tag, and what the global tag and relationship indexes store as keys
 * and values. There is no other kind of tag value. As in MongoDB, a position is a GeoJSON
 * [Document] and an embedding an [Array] of numbers, and the geo and vector indexes read them in
 * that shape. A typed query (TAG-07) asks for one subclass.
 *
 * Values compare as MongoDB compares them: first by type, in the order of [rank], then by value,
 * so `5 < "a"` and a range of numbers never matches text (TAG-08). Numbers of different types
 * compare by value, so `Int32(1)` and `Double(1.0)` compare as equal, although `equals` tells them
 * apart. [MinKey] and [MaxKey] sort before and after everything, to leave one end of a range open.
 */
sealed class Bson : Comparable<Bson>, ClusterWide {
    data object MinKey : Bson()
    data object Null : Bson()
    data class Int32(val value: Int) : Bson()
    data class Int64(val value: Long) : Bson()
    data class Double(val value: kotlin.Double) : Bson()
    data class Decimal128(val value: BigDecimal) : Bson()
    data class Text(val value: String) : Bson()

    /** Fields keep their order, as in BSON. */
    data class Document(val fields: Map<String, Bson>) : Bson()
    data class Array(val items: List<Bson>) : Bson()

    class Binary(val bytes: ByteArray) : Bson() {
        override fun equals(other: Any?) = other is Binary && bytes.contentEquals(other.bytes)
        override fun hashCode() = bytes.contentHashCode()
    }

    data class Bool(val value: Boolean) : Bson()
    data class DateTime(val value: java.time.Instant) : Bson()
    data object MaxKey : Bson()

    /** Where this value's type sorts among BSON types. All numbers share one rank. */
    private val rank: Int
        get() = when (this) {
            MinKey -> 0
            Null -> 1
            is Int32, is Int64, is Double, is Decimal128 -> 2
            is Text -> 3
            is Document -> 4
            is Array -> 5
            is Binary -> 6
            is Bool -> 7
            is DateTime -> 8
            MaxKey -> 9
        }

    override fun compareTo(other: Bson): Int {
        val byType = rank.compareTo(other.rank)
        if (byType != 0) return byType
        return when (this) {
            MinKey, Null, MaxKey -> 0
            is Int32, is Int64, is Double, is Decimal128 -> compareNumbers(this, other)
            is Text -> value.compareTo((other as Text).value)
            is Document -> lexicographic(fields.entries, (other as Document).fields.entries) { a, b ->
                a.key.compareTo(b.key).takeIf { it != 0 } ?: a.value.compareTo(b.value)
            }
            is Array -> lexicographic(items, (other as Array).items) { a, b -> a.compareTo(b) }
            is Binary -> {
                val o = other as Binary
                bytes.size.compareTo(o.bytes.size).takeIf { it != 0 } ?: java.util.Arrays.compareUnsigned(bytes, o.bytes)
            }
            is Bool -> value.compareTo((other as Bool).value)
            is DateTime -> value.compareTo((other as DateTime).value)
        }
    }

    private companion object {
        /** NaN sorts before every other number, as in MongoDB, and the infinities at the ends. */
        fun numberRank(v: Bson) = when {
            v is Double && v.value.isNaN() -> 0
            v is Double && v.value == kotlin.Double.NEGATIVE_INFINITY -> 1
            v is Double && v.value == kotlin.Double.POSITIVE_INFINITY -> 3
            else -> 2
        }

        fun decimal(v: Bson): BigDecimal = when (v) {
            is Int32 -> BigDecimal(v.value)
            is Int64 -> BigDecimal.valueOf(v.value)
            is Double -> BigDecimal(v.value)
            is Decimal128 -> v.value
            else -> error("not a number: $v")
        }

        fun compareNumbers(a: Bson, b: Bson): Int {
            val byRank = numberRank(a).compareTo(numberRank(b))
            return if (byRank != 0 || numberRank(a) != 2) byRank else decimal(a).compareTo(decimal(b))
        }

        fun <T> lexicographic(a: Collection<T>, b: Collection<T>, compare: (T, T) -> Int): Int {
            for ((x, y) in a.zip(b)) compare(x, y).let { if (it != 0) return it }
            return a.size.compareTo(b.size)
        }
    }
}

/** Kotlin values as BSON, so that a range reads `"a".bson..2.bson`. */
val Int.bson: Bson get() = Bson.Int32(this)
val Long.bson: Bson get() = Bson.Int64(this)
val Double.bson: Bson get() = Bson.Double(this)
val BigDecimal.bson: Bson get() = Bson.Decimal128(this)
val String.bson: Bson get() = Bson.Text(this)
val Boolean.bson: Bson get() = Bson.Bool(this)
val java.time.Instant.bson: Bson get() = Bson.DateTime(this)

/** The type of a relationship, such as `derivedFrom` or `memberOf`. */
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
data class IndexEntry(val index: IndexId, val value: Bson, val owner: ObjectId, val tag: TagId) : ClusterWide

/**
 * A global tag or relationship index, keyed and valued by BSON (TAG-07). Its keys are ordered as
 * BSON values, so it answers range queries such as `size >= 5`: `index[5.bson..Bson.MaxKey]` (TAG-08).
 */
interface GenericIndex<StorageType : Storage<*, *>> : Index<Bson, Bson, StorageType>, RangeQueryable<Bson, Bson>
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

/** What a grant covers on a file: its content, its children, or its tags and relationships. */
enum class GrantTarget : ClusterWide { CONTENT, CHILDREN, METADATA }

/**
 * A right of a user or group to do [operation] on [target]s below [root]. The root is an object,
 * not a path, so renaming the root keeps the right on it.
 */
data class Grant(val holder: Principal, val operation: Operation, val target: GrantTarget, val root: ObjectId) : ClusterWide

/** Grows with every change of the cluster-wide configuration (CFG-04). */
@JvmInline
value class ConfigVersion(val value: Long) : Comparable<ConfigVersion>, ClusterWide {
    override fun compareTo(other: ConfigVersion) = value.compareTo(other.value)
}
```
