deployment graphfs production "Deploy-Production" "Production: replicas spread over racks and sites, small SSDs for the WAL and metadata, large data disks." {
    include *
    autoLayout lr
}

deployment * simulation "Deploy-Simulation" "Levels S and T: many nodes in one JVM on the simulator's ports." {
    include *
    autoLayout lr
}

deployment * testCluster "Deploy-TestCluster" "Level M: real processes, real network and small real disks." {
    include *
    autoLayout lr
}
