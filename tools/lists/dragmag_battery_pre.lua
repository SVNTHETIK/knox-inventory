-- B42's timed action queue checks these player states at load time.
local state = {instance = function() return {} end}
ClimbThroughWindowState, ClimbOverFenceState, ClimbOverWallState = state, state, state
ClimbState, ClimbDownState = state, state
CloseWindowState, OpenWindowState, ForceOpenState = state, state, state
