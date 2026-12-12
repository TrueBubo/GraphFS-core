// People and external systems. The relationships between whole systems come first, so that
// Structurizr does not imply them, with a less fitting label, from the relationships of their
// components.

testBench -> graphfs "Runs GraphFS at the test levels and checks the invariants of"

dataUser -> clientApps "Stores, describes and finds data with"
operator -> adminCommands "Runs the cluster with"
operator -> monitoring "Watches the cluster in"
pluginAuthor -> pluginSpi "Writes plugins against"
clientApps -> sparqlLayer "Queries through"
clientApps -> clientSession "Reads and writes files, tags and relationships through"
sparqlLayer -> clientSession "Runs query pipelines through"
monitoring -> telemetry "Scrapes metrics from"
secretsTool -> secrets "Places keys and tokens in the environment read by"
