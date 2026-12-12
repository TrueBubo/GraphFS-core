// Group 12, Security: end users only. Nodes and operators are trusted (no Byzantine faults).

group "12 Security" {

    authn = component "Authentication" "Checks who an end user is and keeps their session. The identity provider is not chosen yet." "Kotlin" "Security,Port" {
        properties {
            kind "port"
            tests "SEC-06"
        }
    }

    authz = component "Authorization" "Decides whether a user may do an operation: roles (reader, writer, index creator, script runner) and create, read, update and delete rights on directories, files and metadata, scoped to a root object and its descendants, given directly or through groups." "Kotlin" "Security,Service" {
        properties {
            kind "service"
            tests "SEC-01 SEC-02 SEC-03 SEC-04 SEC-06 SEC-07 SEC-08 SEC-10 NSP-18"
        }
    }

    grantStore = component "Grant store" "Grants and group memberships as replicated objects; a revocation is committed once and reaches every node within a stated time." "Kotlin" "Security,Service" {
        properties {
            kind "service"
            tests "SEC-05"
        }
    }

    secrets = component "Secrets" "Reads keys and tokens from environment variables and local properties, read-only. Nothing else in the node reads them, and no endpoint returns them." "Kotlin" "Security,Adapter" {
        properties {
            kind "adapter"
            tests "SEC-09"
        }
    }

    authz -> grantStore "Reads grants from"
    authn -> secrets "Reads its keys from"
}
