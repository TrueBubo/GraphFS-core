// Group 10, Content and metadata: what an object holds: its bytes, its tags and its
// relationships. See docs/data-model.md for tags and relationships.

group "10 Content and metadata" {

    contentService = component "Content service" "Reads and writes an object's content: small writes as one command, large uploads as a session written copy-on-write and published by one version switch; readers get the last complete version or wait for the newest." "Kotlin" "Content,Service" {
        properties {
            kind "service"
            tests "RFT-05 RFT-06 RFT-07 STO-09 QRY-09"
        }
    }

    chunking = component "Chunking" "Splits content too large for one node into chunk objects with replicas of their own, nested if needed, and sends each read or write of a byte range to the chunks that hold it." "Kotlin" "Content,Service" {
        properties {
            kind "service"
            tests "STO-12 STO-13"
            open "D13"
        }
    }

    tagService = component "Tag service" "Adds, changes and removes the tags of an object: checks value types and the schema, keeps the tag's consistency level, and claims a unique value in its index before committing it." "Kotlin" "Content,Service" {
        properties {
            kind "service"
            tests "TAG-01 TAG-04 TAG-05 TAG-06 TAG-07 TAG-08 TAG-10 TAG-11 TAG-12 CON-08"
            open "D4"
        }
    }

    schemaValidator = component "Schema validator" "Checks a change against the schema rules of the subtree it falls in, such as the mandatory DCAT-AP properties, and names the rule it breaks." "Kotlin" "Content,Pure" {
        properties {
            kind "pure"
            tests "TAG-09 CNF-02"
        }
    }

    relationshipService = component "Relationship service" "Creates and removes typed relationships, with tags of their own, on both ends in one atomic step; and entities (a project, a person), objects of their own that relationships point to." "Kotlin" "Content,Service" {
        properties {
            kind "service"
            tests "TAG-02 TAG-03 TAG-14 INO-06 INO-09"
            open "D3"
        }
    }

    contentService -> chunking "Splits huge content with"
    tagService -> schemaValidator "Checks changes with"
}
