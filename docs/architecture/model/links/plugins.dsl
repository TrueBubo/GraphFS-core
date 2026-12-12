// From group 14, Plugins.

pluginHost -> changeFeed "Follows changes for handlers in"
pluginHost -> jobRunner "Runs handlers as jobs on"
pluginHost -> tagService "Writes handlers' tags through"
pluginSpi -> indexSpi "Lets plugins add index kinds through"
pluginHost -> functionRegistry "Registers plugin functions in"
pluginHost -> eventConsumers "Streams plugin events to"
