// The test bench: what runs the test levels of docs/tests.md. It is part of the architecture
// because the node is built for it: every state machine runs on ports the simulator implements.

testBench = softwareSystem "GraphFS test bench" "Runs the test levels of docs/tests.md: simulated cluster (S), multi-node cluster (M), thrashing (T), conformance (F) and architecture (A)." "Test" {

    simulator = container "Simulator" "Runs many nodes in one JVM on simulated ports, driven by a seeded scheduler, so every run can be replayed from its seed." "Kotlin, JVM" "Test" {

        simScheduler = component "Sim scheduler" "One seeded event queue for all simulated nodes: delivers messages, fires timers and steps the nodes' runtimes, so a seed gives the same run every time." "Kotlin" "Test,State machine" {
            properties {
                kind "state-machine"
                tests "THR-01 THR-02"
            }
        }

        simNetwork = component "Sim network" "Delivers messages between simulated nodes with drops, delays, duplicates, reordering and partitions, including one-way links." "Kotlin" "Test,Service" {
            properties {
                kind "service"
                tests "MEM-08 MEM-09 RFT-04 THR-02"
            }
        }

        simStorage = component "Sim storage" "The memory variant of objectStore under the simulator's control: a crash keeps only the batches that were acknowledged, and a size limit makes a node's storage fill up. The storage engine itself is tested at levels C and M (D16)." "Kotlin" "Test,Service" {
            properties {
                kind "service"
                tests "STO-11 THR-03"
            }
        }

        simClock = component "Sim clock" "Monotonic and wall clocks per node, with skew, jumps and drift within or beyond the allowed factor." "Kotlin" "Test,Service" {
            properties {
                kind "service"
                tests "MEM-07 RFT-10 RFT-11 THR-03"
            }
        }

        faultPlan = component "Fault plan" "Chooses faults, scripted or at random from the seed: node crashes and restarts, partitions, clock drift, full disks. Saves the seed of every failing run." "Kotlin" "Test,Pure" {
            properties {
                kind "pure"
                tests "THR-01 THR-02 THR-03"
            }
        }

        simScheduler -> simNetwork "Delivers messages through"
        simScheduler -> simClock "Advances time of"
        faultPlan -> simNetwork "Drops, delays and partitions through"
        faultPlan -> simStorage "Crashes and fills"
        faultPlan -> simClock "Skews and drifts"
    }

    invariantChecker = container "Invariant checker" "Checks the global invariants I1 to I7 after every step of a simulated run, or once a real cluster is quiet." "Kotlin" "Test" {
        properties {
            tests "I1 I2 I3 I4 I5 I6 I7"
        }
    }

    thrashRunner = container "Thrash runner" "Long runs of a mixed workload with random faults (THR), in the simulator or on a real cluster." "Kotlin" "Test" {
        properties {
            tests "THR-01 THR-02 THR-03 THR-04"
        }
    }

    clusterScripts = container "Cluster scripts" "Start real node processes on one machine or the faculty cluster, kill them, cut and slow links with iptables and tc, and give them small loop-device disks." "Shell" "Test" {
        properties {
            tests "MEM-15 RFT-06 STO-11 THR-04"
        }
    }

    engineTests = container "Storage engine tests" "The storage engine's level C tests, in Rust: a test disk with crash points, torn writes and a size limit, under the engine alone (D16)." "Rust, cargo test" "Test" {
        properties {
            tests "STO-01 STO-02 STO-03 STO-04 STO-05 STO-06 STO-07 STO-08 STO-09 STO-10 STO-11 STO-14 STO-15 STO-16 STO-17 STO-18 MCL-03 MCL-04 MCL-05"
        }
    }

    archTests = container "Architecture tests" "ArchUnit rules ARC-01 to ARC-05 on the compiled modules, the same rules on the Rust crates through cargo metadata, and a check that the modules depend on each other only along the relationships of this model." "Kotlin, ArchUnit" "Test" {
        properties {
            tests "ARC-01 ARC-02 ARC-03 ARC-04 ARC-05"
        }
    }

    conformance = container "Conformance suite" "DCAT-AP 3 and PROV-O checklists and RDF round trips (CNF). The only user of an RDF library." "Kotlin, Apache Jena" "Test" {
        properties {
            tests "CNF-01 CNF-02 CNF-03 CNF-04 CNF-05 CNF-06 CNF-07"
        }
    }
}
