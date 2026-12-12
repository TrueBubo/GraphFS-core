// From group 9, Objects.

idAllocator -> objectStore "Reserves blocks of the ObjectId counter in"
objectStateMachine -> raftCore "Implements the StateMachine port of"
objectService -> placementPolicy "Gets replica targets from"
objectService -> raftHost "Starts and stops object groups in"
objectService -> consistency "Sends commands at the object's level through"
locator -> objectStore "Reads remap entries from"
locator -> indexRouter "Looks up the object location index through"
