--!strict
--[[
	CreatureRoles.luau
	Canonical definitions for the 5 creature roles.
	PrimaryStats are validated against CreatureStats to prevent duplicated or stale identifiers.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local TableUtil = require(Shared:WaitForChild("Utilities"):WaitForChild("TableUtil"))
local CreatureStats = require(script.Parent:WaitForChild("CreatureStats"))

local ROLE_LIST: { Types.CreatureRoleDefinition } = {
	{
		Id = "Attacker",
		DisplayName = "Attacker",
		Order = 1,
		PrimaryStats = { "Attack", "SpecialAttack" },
		Description = "Specializes in high offensive pressure and damage output.",
	},
	{
		Id = "Defender",
		DisplayName = "Defender",
		Order = 2,
		PrimaryStats = { "HP", "Defense", "SpecialDefense" },
		Description = "Specializes in durability, mitigation, and holding the front line.",
	},
	{
		Id = "Speedster",
		DisplayName = "Speedster",
		Order = 3,
		PrimaryStats = { "Speed", "Attack" },
		Description = "Specializes in high action priority and rapid strikes.",
	},
	{
		Id = "Support",
		DisplayName = "Support",
		Order = 4,
		PrimaryStats = { "HP", "SpecialDefense", "Speed" },
		Description = "Specializes in team utility, buffs, healing, and status control.",
	},
	{
		Id = "Balanced",
		DisplayName = "Balanced",
		Order = 5,
		PrimaryStats = { "HP", "Attack", "Defense", "SpecialAttack", "SpecialDefense", "Speed" },
		Description = "Versatile stat distribution suited to adaptable team compositions.",
	},
}

local BY_ID: { [string]: Types.CreatureRoleDefinition } = {}
for _, definition in ipairs(ROLE_LIST) do
	BY_ID[definition.Id] = definition
end

local CreatureRoles = {
	ById = BY_ID,
	Ordered = ROLE_LIST,
}

function CreatureRoles.IsValid(id: string): boolean
	return BY_ID[id] ~= nil
end

function CreatureRoles.Get(id: string): Types.CreatureRoleDefinition?
	return BY_ID[id]
end

function CreatureRoles.GetOrdered(): { Types.CreatureRoleDefinition }
	return ROLE_LIST
end

function CreatureRoles.Count(): number
	return #ROLE_LIST
end

function CreatureRoles.Validate(): Types.ValidationResult
	local errors: { string } = {}
	local seenIds: { [string]: boolean } = {}
	local seenOrders: { [number]: boolean } = {}

	if #ROLE_LIST == 0 then
		table.insert(errors, "CreatureRoles list cannot be empty.")
	end

	for index, def in ipairs(ROLE_LIST) do
		if type(def.Id) ~= "string" or def.Id == "" then
			table.insert(errors, string.format("CreatureRoles[%d] has an invalid Id.", index))
		elseif seenIds[def.Id] then
			table.insert(errors, string.format("Duplicate CreatureRole Id '%s'.", def.Id))
		else
			seenIds[def.Id] = true
		end

		if type(def.Order) ~= "number" or def.Order < 1 then
			table.insert(errors, string.format("CreatureRole '%s' has an invalid Order.", tostring(def.Id)))
		elseif seenOrders[def.Order] then
			table.insert(errors, string.format("Duplicate CreatureRole Order %d.", def.Order))
		else
			seenOrders[def.Order] = true
		end

		if type(def.PrimaryStats) ~= "table" or #def.PrimaryStats == 0 then
			table.insert(errors, string.format("CreatureRole '%s' must define at least one PrimaryStat.", tostring(def.Id)))
		else
			for _, statId in ipairs(def.PrimaryStats) do
				if not CreatureStats.IsValid(statId) then
					table.insert(
						errors,
						string.format("CreatureRole '%s' references unknown stat '%s'.", tostring(def.Id), tostring(statId))
					)
				end
			end
		end
	end

	return {
		Success = #errors == 0,
		Errors = errors,
	}
end

return TableUtil.DeepFreeze(CreatureRoles)
