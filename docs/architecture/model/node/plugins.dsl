// Group 14, Plugins: what use cases add without changing the core.

group "14 Plugins" {

    pluginSpi = component "Plugin SPI" "The stable contract for plugins: parsers, value types, change handlers (every change, first only, periodic) and query functions." "Kotlin" "Plugins,Port" {
        properties {
            kind "port"
            tests "PLG-01 PLG-02 PLG-03"
        }
    }

    pluginHost = component "Plugin host" "Loads plugins and runs their handlers on a node that holds the file, by each handler's mode. Isolates them: a plugin that throws or hangs is stopped after a timeout and marked failed, and the rest go on." "Kotlin" "Plugins,Service" {
        properties {
            kind "service"
            tests "PLG-01 PLG-02 PLG-03 PLG-06 PLG-07 PLG-09"
        }
    }

    builtinParsers = component "Built-in parsers" "JSON and CSV parsers, one file each: they extract tags from a file on the node that holds it." "Kotlin" "Plugins,Adapter" {
        properties {
            kind "adapter"
            library "Jackson (proposal)"
            tests "PLG-08"
        }
    }

    jsonLdParser = component "JSON-LD parser" "Extracts tags and relationships from JSON-LD files, such as DCAT-AP descriptions, on the node that holds the file." "Kotlin" "Plugins,Adapter" {
        properties {
            kind "adapter"
            library "Titanium JSON-LD (proposal)"
            tests "PLG-08 CNF-04"
        }
    }

    pluginHost -> pluginSpi "Calls plugins through"
    builtinParsers -> pluginSpi "Implements"
    jsonLdParser -> pluginSpi "Implements"
}
