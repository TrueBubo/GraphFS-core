#!/usr/bin/env python3
"""Checks the C4 model against the rules of README.md, and prints the brief of one component.

    python3 c4.py check              rules 1 to 8 and test coverage; exit status 1 on a violation
    python3 c4.py brief <component>  everything needed to work on one component, and nothing else

Both read diagrams/workspace.json, which render.sh exports from workspace.dsl.
"""
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
WORKSPACE = HERE / "diagrams" / "workspace.json"
TESTS = HERE.parent / "tests.md"

KINDS = {"pure", "state-machine", "port", "adapter", "service", "root"}
MAX_DEPENDENCIES = 5
FAN_OUT_EXEMPT = {"apiServer", "nodeAssembly"}  # they route or wire everything (rule 2)
OPEN_DECISIONS = {f"D{i}" for i in range(1, 17)}
# Rule 8: Kotlin enters the Rust storage engine only through these two components (D16).
RUST_ENTRIES = {"objectStore", "kvStore"}


def load():
    workspace = json.loads(WORKSPACE.read_text())
    elements = {}
    containers = {}
    for system in workspace["model"]["softwareSystems"]:
        elements[system["id"]] = system
        for container in system.get("containers", []):
            elements[container["id"]] = container
            for component in container.get("components", []):
                component["container"] = container["name"]
                containers.setdefault(container["name"], []).append(component)
                elements[component["id"]] = component
    for person in workspace["model"].get("people", []):
        elements[person["id"]] = person
    return elements, containers


def ident(element):
    return element.get("properties", {}).get("structurizr.dsl.identifier", element["name"])


def group_number(element):
    match = re.match(r"(\d+) ", element.get("group", ""))
    return int(match.group(1)) if match else None


def is_rust(element):
    return element.get("technology") == "Rust"


def components(elements):
    return [e for e in elements.values() if "container" in e]


def edges(elements):
    """(source, destination, description) for every relationship between components."""
    for source in components(elements):
        for rel in source.get("relationships", []):
            destination = elements.get(rel["destinationId"])
            if destination is not None and "container" in destination:
                yield source, destination, rel.get("description", "")


def test_rows():
    """Test ID -> (row, level) from tests.md."""
    rows = {}
    for line in TESTS.read_text().splitlines():
        match = re.match(r"\| ([A-Z]{3}-\d\d) \|", line)
        if match:
            cells = [c.strip() for c in line.strip("|").split("|")]
            rows[match.group(1)] = (line, cells[-1])
    return rows


def expand(ids):
    """'MEM-01 MEM-02' -> {'MEM-01', 'MEM-02'}; ignores 'none: ...'."""
    return set(re.findall(r"\b(?:[A-Z]{3}-\d\d|I[1-7])\b", ids))


def check():
    elements, _ = load()
    problems = []
    rows = test_rows()
    covered = set()
    libraries = {}

    for c in components(elements):
        name, props = ident(c), c.get("properties", {})
        if not c.get("description"):
            problems.append(f"{name}: no description")
        elif len(re.findall(r"[.!?](?:\s|$)", c["description"])) > 4:
            problems.append(f"{name}: description longer than a few sentences (rule 1)")
        if props.get("kind") not in KINDS:
            problems.append(f"{name}: kind is {props.get('kind')!r}, not one of {sorted(KINDS)}")
        if "tests" not in props:
            problems.append(f"{name}: no tests")
        for test in expand(props.get("tests", "")):
            if not test.startswith("I") and test not in rows:
                problems.append(f"{name}: test {test} is not in tests.md")
            covered.add(test)
        if "library" in props:
            if "," in props["library"]:
                problems.append(f"{name}: more than one library (rule 3)")
            libraries.setdefault(re.sub(r" \(.*\)", "", props["library"]), []).append(name)
        if "Variation point" in c.get("tags", "") and "variants" not in props:
            problems.append(f"{name}: a variation point without variants (rule 7)")
        for decision in props.get("open", "").split():
            if decision not in OPEN_DECISIONS:
                problems.append(f"{name}: unknown open decision {decision}")

    # Test bench containers cover the levels that no node component runs (T, A, F).
    for element in elements.values():
        if "container" not in element:
            covered |= expand(element.get("properties", {}).get("tests", ""))

    for library, users in libraries.items():
        if len(users) > 1:
            problems.append(f"library {library} is used by {users} (rule 3, ARC-01)")

    out = {}
    graph = {}
    for source, destination, _ in edges(elements):
        graph.setdefault(source["id"], set()).add(destination["id"])
        if is_rust(source) and not is_rust(destination):
            problems.append(f"{ident(source)} -> {ident(destination)}: Rust calls back into Kotlin (rule 8)")
        if not is_rust(source) and is_rust(destination) \
                and not RUST_ENTRIES & {ident(source), ident(destination)}:
            problems.append(f"{ident(source)} -> {ident(destination)}: enters the Rust engine "
                            f"outside {sorted(RUST_ENTRIES)} (rule 8)")
        if source["container"] == destination["container"]:
            out.setdefault(ident(source), set()).add(ident(destination))
            s, d = group_number(source), group_number(destination)
            if s is not None and d is not None and d > s:
                problems.append(f"{ident(source)} (group {s}) -> {ident(destination)} (group {d}): upward (rule 4)")
    for name, targets in out.items():
        if len(targets) > MAX_DEPENDENCIES and name not in FAN_OUT_EXEMPT:
            problems.append(f"{name}: {len(targets)} dependencies, more than {MAX_DEPENDENCIES} (rule 2)")

    # Cycles: depth-first search with colours.
    colour = {}

    def visit(node, path):
        colour[node] = "grey"
        for nxt in graph.get(node, ()):
            if colour.get(nxt) == "grey":
                cycle = path[path.index(nxt):] + [nxt] if nxt in path else [node, nxt]
                problems.append("cycle: " + " -> ".join(ident(elements[i]) for i in cycle) + " (rule 4)")
            elif nxt not in colour:
                visit(nxt, path + [nxt])
        colour[node] = "black"

    for node in list(graph):
        if node not in colour:
            visit(node, [node])

    for test, (_, level) in sorted(rows.items()):
        functional = {l.strip() for l in level.split(",") if l.strip()} - {"F", "A"}
        if functional and test not in covered:
            problems.append(f"test {test} (level {level}) is not covered by any component")

    count = len(components(elements))
    print(f"{count} components, {sum(1 for _ in edges(elements))} relationships between them, "
          f"{len(covered & set(rows))} of {len(rows)} tests covered")
    for problem in problems:
        print("  " + problem)
    return 1 if problems else 0


def brief(name):
    elements, _ = load()
    by_ident = {ident(c): c for c in components(elements)}
    if name not in by_ident:
        print(f"no component {name!r}; components: {', '.join(sorted(by_ident))}")
        return 1
    c = by_ident[name]
    props = c.get("properties", {})
    print(f"# {c['name']} ({name})\n")
    print(f"{c['container']}, group {c.get('group', '-')}, {c.get('technology', '-')}, kind {props.get('kind')}"
          + (f", library {props['library']}" if "library" in props else "")
          + (f", variants: {props['variants']}" if "variants" in props else ""))
    print(f"\n{c['description']}\n")

    print("## Uses\n")
    for source, destination, description in edges(elements):
        if source is c:
            boundary = (f" *({destination.get('technology')}: across the FFM boundary, README.md rule 8)*"
                        if is_rust(source) != is_rust(destination) else "")
            print(f"- {description} **{ident(destination)}**{boundary}: {destination['description']}")
    for rel in c.get("relationships", []):
        destination = elements.get(rel["destinationId"])
        if destination is not None and "container" not in destination:
            print(f"- {rel.get('description', '')} **{destination['name']}** ({destination.get('technology', 'external')})")
    if props.get("kind") == "state-machine":
        print("- Runs on **runtime** and exchanges messages through **wire** (ambient, rule 6)")

    print("\n## Used by\n")
    for source, destination, description in edges(elements):
        if destination is c:
            boundary = (f" *({source.get('technology')}, across the FFM boundary)*"
                        if is_rust(source) != is_rust(destination) else "")
            print(f"- **{ident(source)}**{boundary}: {description}")

    rows = test_rows()
    print("\n## Tests (docs/tests.md)\n")
    print("| ID | Scenario | Expected | Level |\n|---|---|---|---|")
    for test in sorted(expand(props.get("tests", ""))):
        if test in rows:
            print(rows[test][0])
        else:
            print(f"| {test} | global invariant, see docs/tests.md | | |")

    if props.get("open"):
        print(f"\n## Open decisions\n\n{props['open']}: see README.md and docs/tests.md#open-decisions")
    return 0


if __name__ == "__main__":
    if len(sys.argv) >= 2 and sys.argv[1] == "check":
        sys.exit(check())
    if len(sys.argv) == 3 and sys.argv[1] == "brief":
        sys.exit(brief(sys.argv[2]))
    print(__doc__)
    sys.exit(2)
