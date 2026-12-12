// Group 16, API: the node's edge, and the code that builds the node.

group "16 API" {

    apiServer = component "API server" "The node's endpoint for clients and the admin CLI: authenticates the caller, checks the right for the operation, and routes each request of the client API to the component that handles it." "Kotlin" "API,Adapter" {
        properties {
            kind "adapter"
            library "Ktor (proposal)"
            tests "SEC-09 ARC-04 RFT-03"
        }
    }

    nodeAssembly = component "Node assembly" "Builds the node: reads the config, creates every component with its chosen variant, binds the ports to production or simulated implementations, and starts and stops them in order. Wires every component; only the edges to its inputs are drawn." "Kotlin" "API,Root" {
        properties {
            kind "root"
            tests "CFG-03 MCL-01 CFG-06"
        }
    }
}
