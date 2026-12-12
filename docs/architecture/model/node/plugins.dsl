// Group 14, Plugins: what users add without changing the core. GraphFS has no built-in handlers:
// users submit plugins and register each handler with a trigger.

group "14 Plugins" {

    pluginSpi = component "Plugin SPI" "The stable contract for plugins: handlers, each registered with a trigger (a condition on an object's tags, including keys inside document values, and its relationships; and a mode: every change, first only, periodic), value types, index kinds and query functions." "Kotlin" "Plugins,Port" {
        properties {
            kind "port"
            tests "PLG-01 PLG-02 PLG-03"
        }
    }

    pluginHost = component "Plugin host" "Loads the plugins users submit and keeps their triggers. Matches each committed change against the triggers' conditions and runs the matching handlers on a node that holds the object, by each trigger's mode. Isolates them: a plugin that throws or hangs is stopped after a timeout and marked failed, and the rest go on." "Kotlin" "Plugins,Service" {
        properties {
            kind "service"
            tests "PLG-01 PLG-02 PLG-03 PLG-06 PLG-07 PLG-08 PLG-09"
        }
    }

    pluginHost -> pluginSpi "Calls plugins through"
}
