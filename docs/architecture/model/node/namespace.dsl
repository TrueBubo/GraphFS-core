// Group 11, Namespace: paths. A name belongs to the hierarchy edge between a directory and its
// child, so one object can have many paths and a rename changes one edge.

group "11 Namespace" {

    pathResolver = component "Path resolver" "Resolves a path to an ObjectId by following named hierarchy edges from the root, lists children and every path of an object, and sees a concurrent rename either fully before or fully after." "Kotlin" "Namespace,Service" {
        properties {
            kind "service"
            tests "NSP-01 NSP-03 NSP-04 NSP-07 I5"
        }
    }

    namespaceOps = component "Namespace operations" "Link, unlink, rename, move and copy as changes of hierarchy edges, made atomic across objects by two-phase commit. Refuses cycles and moves between components marked never to be joined." "Kotlin" "Namespace,Service" {
        properties {
            kind "service"
            tests "NSP-02 NSP-05 NSP-06 NSP-08 NSP-09 NSP-10 NSP-11 NSP-12 NSP-16 NSP-17"
            open "D5 D6 D7"
        }
    }

    deleteJob = component "Delete job" "Deletes an object or a subtree: removes the last path, keeps descendants that are still reachable from elsewhere and reports them, and runs as a resumable, repeatable job." "Kotlin" "Namespace,Service" {
        properties {
            kind "service"
            tests "NSP-13 NSP-14 NSP-15"
            open "D8"
        }
    }

    namespaceOps -> pathResolver "Resolves paths with"
    deleteJob -> pathResolver "Finds other paths to descendants with"
    deleteJob -> namespaceOps "Removes edges through"
}
