// Group 1, Runtime: the seam between the node's logic and the outside world. Every
// state-machine component runs on `runtime` and exchanges messages through `wire`, and any
// component may publish to `telemetry`. These ambient uses are not drawn (README.md, rule 6).

group "1 Runtime" {

    runtime = component "Runtime" "Runs the node's state machines: feeds them messages, timer firings and requests with the current monotonic time, and carries out the effects they return (send, set a timer, persist, reply). Offers the monotonic and wall clocks, timers and a seeded random source. The simulator implements the same port, so a run can be replayed from its seed." "Kotlin" "Runtime,Port" {
        properties {
            kind "port"
            tests "MEM-07 RFT-10 THR-01"
        }
    }

    transport = component "Transport" "Moves framed messages and long byte streams between nodes. Knows nothing about what they carry." "Kotlin" "Runtime,Adapter" {
        properties {
            kind "adapter"
            library "Netty (proposal)"
            tests "MEM-08 MEM-09 RFT-04"
        }
    }

    wire = component "Wire" "The envelope, codecs and routing of messages between nodes. Each protocol component registers its own message types and a handler; wire checks the cluster ID and delivers each message to its handler. Refuses to encode a type marked @NodeLocal." "Kotlin" "Runtime,Adapter" {
        properties {
            kind "adapter"
            library "kotlinx.serialization (proposal)"
            tests "ARC-05 MEM-03"
        }
    }

    timeSync = component "Time sync" "Says how far the wall clock can be trusted: checks the NTP offset and the drift rate against the allowed factor, and tells lease holders to stop when it is exceeded. Variants: an NTP check (reference), a stricter synchronisation later." "Kotlin" "Runtime,Port,Variation point" {
        properties {
            kind "port"
            variants "ntp-check, strict"
            tests "RFT-10 RFT-11 LIM-05"
        }
    }

    telemetry = component "Telemetry" "Counters, gauges and histograms that any component publishes, exported for Prometheus." "Kotlin" "Runtime,Adapter" {
        properties {
            kind "adapter"
            library "Prometheus Java client (proposal)"
            tests "none: operational"
        }
    }

    runtime -> wire "Sends the messages of effects and receives routed messages through"
    wire -> transport "Frames messages onto"
    runtime -> timeSync "Asks whether wall time and leases can be trusted"
}
