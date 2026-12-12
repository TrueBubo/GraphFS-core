// Where the containers run: production, the simulator (levels S and T), and a real test cluster
// (level M).

production = deploymentEnvironment "Production" {
    // One deployment group per rack's servers, so that a node is drawn using its own disks only.
    rackA1 = deploymentGroup "Rack A1"
    rackA2 = deploymentGroup "Rack A2"
    rackB1 = deploymentGroup "Rack B1"

    deploymentNode "Site A" "A server room." {
        deploymentNode "Rack A1" {
            deploymentNode "Server" "3 to 5 data disks of 10 to 16 TB, a small SSD, about 250 GB RAM." "Linux, JDK 26" "" 3 {
                containerInstance node rackA1
                deploymentNode "SSD" "" "NVMe" {
                    containerInstance metadataStore rackA1
                }
                deploymentNode "Data disk" "" "HDD or NVMe" "" 4 {
                    containerInstance dataDisk rackA1
                }
            }
        }
        deploymentNode "Rack A2" {
            deploymentNode "Server" "" "Linux, JDK 26" "" 3 {
                containerInstance node rackA2
                deploymentNode "SSD" "" "NVMe" {
                    containerInstance metadataStore rackA2
                }
                deploymentNode "Data disk" "" "HDD or NVMe" "" 4 {
                    containerInstance dataDisk rackA2
                }
            }
        }
    }
    deploymentNode "Site B" "Another server room, anywhere in the world." {
        deploymentNode "Rack B1" {
            deploymentNode "Server" "" "Linux, JDK 26" "" 3 {
                containerInstance node rackB1
                deploymentNode "SSD" "" "NVMe" {
                    containerInstance metadataStore rackB1
                }
                deploymentNode "Data disk" "" "HDD or NVMe" "" 4 {
                    containerInstance dataDisk rackB1
                }
            }
        }
    }
    deploymentNode "Services" "The operator's infrastructure." {
        softwareSystemInstance ntp rackA1,rackA2,rackB1
        softwareSystemInstance monitoring rackA1,rackA2,rackB1
        softwareSystemInstance secretsTool rackA1,rackA2,rackB1
    }
}

simulation = deploymentEnvironment "Simulation" {
    deploymentNode "Test JVM" "One process; one seed gives the same run every time." "JDK 26" {
        containerInstance simulator
        containerInstance invariantChecker
        containerInstance thrashRunner
        deploymentNode "Simulated node" "Runs on the simulator's clock, network and disk." "" "" 5 {
            containerInstance node
        }
    }
}

testCluster = deploymentEnvironment "Test cluster" {
    deploymentNode "Machine or faculty cluster" "One machine, or 6 to 10 faculty nodes, or about 30 lab PCs or VMs." "Linux" {
        containerInstance clusterScripts
        containerInstance invariantChecker
        containerInstance thrashRunner
        deploymentNode "Node process" "" "JDK 26" "" 5 {
            containerInstance node
            deploymentNode "Loop device" "512 MB, so that disks fill up in seconds." "" {
                containerInstance dataDisk
                containerInstance metadataStore
            }
        }
    }
}
