// Group 13, Query: the endpoints the SPARQL layer builds on. Planning a query is the SPARQL
// layer's job; GraphFS runs the pipeline it is given.

group "13 Query" {

    queryEndpoints = component "Query endpoints" "The query contract: a pipeline of a starting set, expansions along edges, filters and terminal operations (sort, distinct, collect), function calls by name, and a result status (complete, cut off, partial with warnings)." "Kotlin" "Query,Port" {
        properties {
            kind "port"
            tests "QRY-01 QRY-06 QRY-10"
        }
    }

    queryCoordinator = component "Query coordinator" "Runs a pipeline across the nodes: sends each stage to where its data is, has batched results streamed straight to the requesting node and on to the client, retries idempotent stages on another replica, and never returns a result twice." "Kotlin" "Query,State machine" {
        properties {
            kind "state-machine"
            tests "QRY-01 QRY-02 QRY-04 QRY-08 QRY-09 QRY-13 CON-06"
        }
    }

    stageRunner = component "Stage runner" "Runs one stage on one node: a starting set from an index or a path, an expansion along edges, a filter with functions; leaves out the objects the user cannot read." "Kotlin" "Query,Service" {
        properties {
            kind "service"
            tests "QRY-01 QRY-08 SEC-10"
        }
    }

    mergeSpill = component "Merge and spill" "Merges, sorts and deduplicates result streams; past the memory limit it spills sorted runs to local disk, and buffers a result larger than memory on disk until the client has read it." "Kotlin" "Query,Service" {
        properties {
            kind "service"
            tests "QRY-03 QRY-12"
        }
    }

    queryGuard = component "Query guard" "Soft and hard limits on result size, timeouts, and fail-fast: when one kind of operation keeps failing, one retry runs and identical requests fail at once until it recovers." "Kotlin" "Query,State machine" {
        properties {
            kind "state-machine"
            tests "QRY-05 QRY-06"
        }
    }

    functionRegistry = component "Function registry" "The functions a query can call by name: built-ins, including comparisons that an index answers, and those that plugins add. An unknown name is a clear error." "Kotlin" "Query,Service" {
        properties {
            kind "service"
            tests "QRY-10"
        }
    }

    queryCoordinator -> queryEndpoints "Implements"
    queryCoordinator -> stageRunner "Sends stages to"
    queryCoordinator -> mergeSpill "Merges streams with"
    queryCoordinator -> queryGuard "Checks limits and timeouts with"
    stageRunner -> functionRegistry "Calls filter functions from"
}
