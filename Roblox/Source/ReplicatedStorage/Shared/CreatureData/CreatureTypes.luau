--!strict
--[[
	CreatureTypes.luau
	Re-exports creature-related Luau types from ReplicatedStorage.Shared.Types
	to avoid duplicating type definitions across modules.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))

export type ElementTypeId = Types.ElementTypeId
export type RarityTierId = Types.RarityTierId
export type CreatureStatId = Types.CreatureStatId
export type CreatureRoleId = Types.CreatureRoleId
export type CreatureBaseStats = Types.CreatureBaseStats
export type CreatureDefinition = Types.CreatureDefinition
export type ValidationResult = Types.ValidationResult

return {}
