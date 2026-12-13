// From group 9, Objects.

objectStateMachine -> raftCore "Implements the StateMachine port of"
objectService -> adaptivePlacer "Gets replica targets from"
objectService -> raftHost "Adds objects to and removes them from the groups of their replica sets in"
objectService -> consistency "Sends commands at the object's level through"
locator -> objectStore "Reads remap entries from"
locator -> indexRouter "Looks up the inode index through"
