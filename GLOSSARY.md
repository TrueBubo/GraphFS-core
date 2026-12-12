# GraphFS

GraphFS is a distributed file system in which files and directories form a graph rather than a
tree, and carry provenance and semantic metadata that can be queried without reading content.

## Cluster

**Cluster**:
A set of **Nodes** that together hold one graph of **Objects**. Data never crosses between two
clusters, so data that must never mix lives in separate clusters, even on shared machines.
_Avoid_: namespace, pool, component, tenant

**Node**:
One GraphFS server process, a member of a **Cluster**.
_Avoid_: server, machine, OSD; and "node" for a graph vertex, a directory or an index page

**Failure domain**:
A group of **Nodes** that can fail together, such as a rack or a site.

## Objects

**Object**:
Anything in the graph with its own **Replicas**: a **File**, a **Directory**, an **Entity**, a
**Chunk** or an **Index chunk**.
_Avoid_: node, vertex, inode, record

**File**:
An **Object** that holds content.

**Directory**:
An **Object** whose children are reached through **Hierarchy edges**. A directory has no content.
_Avoid_: folder, node

**Entity**:
An **Object** that stands for a thing outside the file system, such as a project or a person, so
that **Relationships** can point to it.
_Avoid_: standalone tag, independent tag

**Chunk**:
A piece of a huge **File**, stored as an **Object** of its own.

**Index chunk**:
A piece of a global index, stored as an **Object** of its own.
_Avoid_: index node, B-tree node

**Object ID**:
The identity of an **Object**: given once, never changed, never reused.
_Avoid_: inode number

**Global inode**:
Where an **Object** is now: its **Replica set** and its **Object ID**. It goes stale when the
object's replicas change.

**Local inode**:
Where one **Node** keeps an **Object** on its own disk. It means nothing on any other node.

**Replica**:
One copy of an **Object** on one **Node**.

**Replica set**:
The **Nodes** that hold the **Replicas** of one **Object**.

**Migration**:
A change of an **Object**'s **Replica set**. Its **Hierarchy edges**, **Tags** and
**Relationships** stay as they are.
_Avoid_: move, relocation

## Namespace

**Hierarchy edge**:
A link from a **Directory** to a child **Object**, carrying the child's **Name** in that directory.
An object can have hierarchy edges from many directories.

**Name**:
One component of a **Path**. It belongs to a **Hierarchy edge**, not to the **Object**, so one
**File** can have a different name in each **Directory**.
_Avoid_: filename

**Path**:
A sequence of **Names** from the root that leads to an **Object**. An object can have many paths,
and a path is never its identity.
_Avoid_: location

**Rename**:
A change of a **Hierarchy edge**: a new **Name**, a new parent **Directory**, or both. The
**Object** itself, its **Replicas** and its **Provenance layer** stay as they are.
_Avoid_: move, mv

## Metadata

**Tag**:
A key and a typed value attached to one **Object**. The value may be a document with keys of its
own. A tag holds data and never points to another object.
_Avoid_: property, attribute, label

**Relationship**:
A typed, directed link between two **Objects**, followed from either end.
_Avoid_: edge (alone), link, reference

**Structural layer**:
The part of the graph made of **Hierarchy edges**: what an ordinary file system shows.

**Provenance layer**:
The **Tags** and **Relationships** that record who or what created an **Object**, when, and from
what.
_Avoid_: lineage layer

**Semantic layer**:
The **Tags** and **Relationships** that each use case defines for itself, with no fixed schema.

## Plugins

**Plugin**:
A bundle of code that a user submits to a **Cluster**.
_Avoid_: extension, script

**Handler**:
Code in a **Plugin** that runs when an **Object** matching its **Trigger** changes. A handler that
reads content and writes **Tags** is still a handler.
_Avoid_: hook, listener, on-change handler, parser

**Trigger**:
What a user registers for a **Handler**: a condition on an **Object**'s **Tags** (including keys
inside document values) and **Relationships**, and a mode: on every change, on first appearance
only, or periodically.
_Avoid_: subscription, rule
