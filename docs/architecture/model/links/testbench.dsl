// From the test bench. The container relationships come first, so that Structurizr does not
// imply them from the components' relationships with a less fitting label.

simulator -> node "Runs many nodes in one JVM, on simulated ports, as"
engineTests -> node "Tests the storage engine of"

simScheduler -> runtime "Implements the event loop of"
simScheduler -> nodeAssembly "Starts simulated nodes through"
simNetwork -> transport "Implements the port of"
simStorage -> objectStore "Wraps the memory variant of"
simClock -> runtime "Implements the clocks and timers of"
invariantChecker -> simScheduler "Inspects the state after every step of"
invariantChecker -> clientSession "Reads a real cluster's state through"
thrashRunner -> faultPlan "Draws random faults from"
thrashRunner -> invariantChecker "Checks every step with"
thrashRunner -> clusterScripts "Runs long real-cluster runs with"
clusterScripts -> node "Starts, kills and partitions the processes of"
engineTests -> blockDevice "Implements the port of, with a test disk,"
archTests -> node "Checks the module dependencies of"
archTests -> clientLibrary "Checks the module dependencies of"
conformance -> clientSession "Imports and exports DCAT-AP and PROV-O catalogues through"
