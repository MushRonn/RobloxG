--!strict
--[[
	RemoteNames.luau
	Canonical names for ReplicatedStorage.Remotes instances.
]]

local RemoteNames = table.freeze({
	RollRequest = "RollRequest",
	RollResult = "RollResult",
	RollStateSync = "RollStateSync",
	CollectionRequest = "CollectionRequest",
	CollectionSync = "CollectionSync",
	CompanionActionRequest = "CompanionActionRequest",
	CompanionActionResult = "CompanionActionResult",
})

return RemoteNames
