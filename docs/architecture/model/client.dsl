// Components of the client library.

clientApi = component "Client API" "The public contract of GraphFS: file system operations, tags, relationships, query pipelines, transaction status, errors and request IDs. Depends on no implementation." "Kotlin" "Client,Port" {
    properties {
        kind "port"
        tests "ARC-04"
    }
}

clientSession = component "Client session" "Calls the API on some node: caches each object's leader and holders, follows redirects, and retries with the same RequestId so that a write is applied once." "Kotlin" "Client,Service" {
    properties {
        kind "service"
        tests "CON-02 RFT-03 INO-02 INO-03"
    }
}

clientSession -> clientApi "Implements"
