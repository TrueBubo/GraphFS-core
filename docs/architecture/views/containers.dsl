container graphfs "Containers" "L2: what runs where. Every node runs the same process; there is no master." {
    include *
    autoLayout lr
}

container testBench "TestBench" "L2: what runs the test levels of docs/tests.md." {
    include *
    autoLayout lr
}
