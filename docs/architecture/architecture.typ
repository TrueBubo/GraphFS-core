// Every view of the C4 model, one per page, after a map of the node's components. Built by
// render.sh from diagrams/: workspace.json for the map, the PlantUML renders for the views.

#set page(width: auto, height: auto, margin: 1cm)
#set text(font: "New Computer Modern", size: 10pt)

#let ws = json("diagrams/workspace.json")
#let node = ws.model.softwareSystems.find(s => s.name == "GraphFS").containers.find(c => c.name == "GraphFS node")

#let kinds = (
  ("pure", rgb("#c7e9c0"), [pure: no I/O, no time]),
  ("state-machine", rgb("#ffe08a"), [state machine: input and time in, effects out]),
  ("service", rgb("#85bbf0"), [service]),
  ("port", rgb("#dadaeb"), [port: an interface the rest depends on]),
  ("adapter", rgb("#fdd0a2"), [adapter: wraps one library]),
  ("root", rgb("#fcbba1"), [root: builds the node]),
)
#let colour(kind) = kinds.find(k => k.at(0) == kind).at(1)
#let variation = 1.6pt + rgb("#e6550d")
#let rust = (paint: black, thickness: 1pt, dash: "dashed")

#let chip(c) = box(
  fill: colour(c.properties.kind),
  stroke: if c.tags.contains("Variation point") { variation } else if c.technology == "Rust" { rust } else { 0.4pt + luma(140) },
  inset: (x: 5pt, y: 4pt),
  radius: 2pt,
  c.name,
)

#let number(group) = int(group.split(" ").at(0))
#let groups = node.components.map(c => c.group).dedup().sorted(key: number)

#box(width: 34cm)[
  #text(size: 20pt, weight: "bold")[GraphFS: the components of a node]
  #v(2pt)
  The C4 model in `docs/architecture` (read `README.md` first). Groups are layers: a component
  uses only components of its own group or of the groups below it. Each component is a future
  module, small enough to be built from its brief (`python3 c4.py brief <component>`).
  #v(8pt)
  #grid(
    columns: (4.6cm, 1fr),
    column-gutter: 4pt,
    row-gutter: 4pt,
    ..groups.rev().map(g => (
      box(fill: luma(235), inset: 6pt, width: 100%, strong(g)),
      box(inset: (y: 2pt), node.components.filter(c => c.group == g).map(chip).join(h(4pt))),
    )).flatten()
  )
  #v(8pt)
  #kinds.map(k => box(baseline: 20%, rect(width: 10pt, height: 10pt, fill: k.at(1), stroke: 0.4pt + luma(140))) + h(3pt) + k.at(2)).join(h(12pt))
  #h(12pt)
  #box(baseline: 20%, rect(width: 10pt, height: 10pt, stroke: variation)) #h(3pt) variation point: several implementations behind one interface
  #h(12pt)
  #box(baseline: 20%, rect(width: 10pt, height: 10pt, stroke: rust)) #h(3pt) Rust: the storage engine, called through FFM (D16); the rest is Kotlin
]

#let keys = (
  "systemContextViews", "containerViews", "componentViews", "dynamicViews", "deploymentViews",
).map(kind => ws.views.at(kind, default: ()).map(v => v.key)).flatten()

#for key in keys {
  pagebreak()
  image("diagrams/structurizr-" + key + ".svg")
}
