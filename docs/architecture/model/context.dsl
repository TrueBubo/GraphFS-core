// L1: people and the systems around GraphFS. GraphFS itself is in containers.dsl.

dataUser = person "Data user" "A researcher or analyst who stores data, describes it with tags and relationships, and queries it."
operator = person "Cluster operator" "Runs the nodes and the cluster. Trusted: GraphFS does not defend against its operators."
pluginAuthor = person "Plugin author" "Writes handlers with their triggers, value types, index kinds and query functions."

sparqlLayer = softwareSystem "SPARQL layer" "A separate project: plans SPARQL queries and runs them as GraphFS query pipelines." "External"
clientApps = softwareSystem "Client applications" "The data catalogue, MCP tools for agents, natural language to SPARQL, and later S3 and HDFS gateways." "External"
monitoring = softwareSystem "Monitoring" "Prometheus and Elasticsearch." "External"
ntp = softwareSystem "NTP servers" "The time source of every node's wall clock." "External"
secretsTool = softwareSystem "Secrets management" "Vault or the operator's own tooling. Puts keys and tokens into each node's environment." "External"
eventConsumers = softwareSystem "Event consumers" "Systems that plugins stream events to: Cassandra, message queues, notification e-mail." "External"
timeBucketStore = softwareSystem "Time-bucket store" "An external key-value store that holds the time buckets of time-series indexes. Not chosen yet." "External"
identityProvider = softwareSystem "Identity provider" "Checks who an end user is. Not chosen yet." "External"
