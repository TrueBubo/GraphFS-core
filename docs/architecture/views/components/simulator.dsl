component simulator "C3-Simulator" "L3: the simulator. It implements the node's runtime and transport ports and wraps its object store, so the same node code runs in one JVM, replayable from a seed." {
    include *
    include runtime transport objectStore nodeAssembly
    autoLayout lr
}
