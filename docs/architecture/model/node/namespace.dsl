// Group 11, Namespace: paths. A name belongs to the hierarchy edge between a directory and its
// child, so one object can have many paths and a rename changes one edge.

group "11 Namespace" {

    pathResolver = component "Path resolver" "Resolves a path to an ObjectId by following named hierarchy edges from the root, lists children and every path of an object, and sees a concurrent rename either fully before or fully after." "Kotlin" "Namespace,Service" {
        properties {
            kind "service"
            tests "NSP-01 NSP-03 NSP-04 NSP-07 I5"
        }
    }

    namespaceOps = component "Namespace operations" "Link, unlink, rename (a new name, a new parent directory, or both) and copy as changes of hierarchy edges, made atomic across objects by two-phase commit. Refuses cycles." "Kotlin" "Namespace,Service" {
        properties {
            kind "service"
            tests "NSP-02 NSP-05 NSP-06 NSP-08 NSP-12 NSP-16"
            open "D5"
        }
    }

    deleteOps = component "Delete" "Deletes one hierarchy edge or one object. A directory is deleted only when it is empty, and there is no recursive delete. Removing the last path to a file keeps the file, reachable by its tags and inode." "Kotlin" "Namespace,Service" {
        properties {
            kind "service"
            tests "NSP-13 NSP-14 NSP-15"
        }
    }

    namespaceOps -> pathResolver "Resolves paths with"
    deleteOps -> namespaceOps "Removes edges through"
}
