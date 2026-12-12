#!/bin/sh
# Validates the C4 model, checks its rules (c4.py), and renders every view into architecture.pdf.
# Needs Docker (Structurizr and PlantUML images), Python 3 and Typst.
set -e
cd "$(dirname "$0")"
user="$(id -u):$(id -g)"
structurizr() {
    docker run --rm --user "$user" -v "$PWD":/w structurizr/structurizr "$@" > /dev/null
}

structurizr validate -w /w/workspace.dsl
structurizr export -w /w/workspace.dsl -f json -o /w/diagrams
python3 c4.py check

rm -f diagrams/*.puml diagrams/*.svg
structurizr export -w /w/workspace.dsl -f plantuml/c4plantuml -o /w/diagrams
docker run --rm --user "$user" -e PLANTUML_LIMIT_SIZE=16384 -v "$PWD/diagrams":/data -w /data \
    plantuml/plantuml -tsvg '*.puml'

typst compile architecture.typ architecture.pdf
echo "architecture.pdf"
