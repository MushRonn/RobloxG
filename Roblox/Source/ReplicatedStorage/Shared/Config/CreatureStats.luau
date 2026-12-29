--!strict
--[[
	CreatureStats.luau
	Canonical definitions for the 6 creature statistics.
	Base value bounds are provisional and configurable.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local TableUtil = require(Shared:WaitForChild("Utilities"):WaitForChild("TableUtil"))

local STAT_LIST: { Types.CreatureStatDefinition } = {
	{
		Id = "HP",
		DisplayName = "HP",
		ShortName = "HP",
		Order = 1,
		MinBaseValue = 1,
		MaxBaseValue = 255,
		Description = "Determines maximum health and endurance.",
	},
	{
		Id = "Attack",
		DisplayName = "Attack",
		ShortName = "ATK",
		Order = 2,
		MinBaseValue = 1,
		MaxBaseValue = 255,
		Description = "Influences physical outgoing damage.",
	},
	{
		Id = "Defense",
		DisplayName = "Defense",
		ShortName = "DEF",
		Order = 3,
		MinBaseValue = 1,
		MaxBaseValue = 255,
		Description = "Reduces physical incoming damage.",
	},
	{
		Id = "SpecialAttack",
		DisplayName = "Special Attack",
		ShortName = "SPA",
		Order = 4,
		MinBaseValue = 1,
		MaxBaseValue = 255,
		Description = "Influences elemental and special outgoing damage.",
	},
	{
		Id = "SpecialDefense",
		DisplayName = "Special Defense",
		ShortName = "SPD",
		Order = 5,
		MinBaseValue = 1,
		MaxBaseValue = 255,
		Description = "Reduces elemental and special incoming damage.",
	},
	{
		Id = "Speed",
		DisplayName = "Speed",
		ShortName = "SPE",
		Order = 6,
		MinBaseValue = 1,
		MaxBaseValue = 255,
		Description = "Contributes to turn action priority and agility.",
	},
}

local BY_ID: { [string]: Types.CreatureStatDefinition } = {}
for _, definition in ipairs(STAT_LIST) do
	BY_ID[definition.Id] = definition
end

local CreatureStats = {
	ById = BY_ID,
	Ordered = STAT_LIST,
}

function CreatureStats.IsValid(id: string): boolean
	return BY_ID[id] ~= nil
end

function CreatureStats.Get(id: string): Types.CreatureStatDefinition?
	return BY_ID[id]
end

function CreatureStats.GetOrdered(): { Types.CreatureStatDefinition }
	return STAT_LIST
end

function CreatureStats.Count(): number
	return #STAT_LIST
end

function CreatureStats.Validate(): Types.ValidationResult
	local errors: { string } = {}
	local seenIds: { [string]: boolean } = {}
	local seenOrders: { [number]: boolean } = {}

	if #STAT_LIST == 0 then
		table.insert(errors, "CreatureStats list cannot be empty.")
	end

	for index, def in ipairs(STAT_LIST) do
		if type(def.Id) ~= "string" or def.Id == "" then
			table.insert(errors, string.format("CreatureStats[%d] has an invalid Id.", index))
		elseif seenIds[def.Id] then
			table.insert(errors, string.format("Duplicate CreatureStat Id '%s'.", def.Id))
		else
			seenIds[def.Id] = true
		end

		if type(def.Order) ~= "number" or def.Order < 1 then
			table.insert(errors, string.format("CreatureStat '%s' has an invalid Order.", tostring(def.Id)))
		elseif seenOrders[def.Order] then
			table.insert(errors, string.format("Duplicate CreatureStat Order %d.", def.Order))
		else
			seenOrders[def.Order] = true
		end

		if def.MinBaseValue < 1 or def.MaxBaseValue < def.MinBaseValue then
			table.insert(errors, string.format("CreatureStat '%s' has invalid base value bounds.", tostring(def.Id)))
		end
	end

	return {
		Success = #errors == 0,
		Errors = errors,
	}
end

return TableUtil.DeepFreeze(CreatureStats)
