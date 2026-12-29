--!strict
--[[
	ElementTypes.luau
	Canonical definitions for the 18 elemental types.
	Supports future expansion and avoids duplicated type definitions.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local TableUtil = require(Shared:WaitForChild("Utilities"):WaitForChild("TableUtil"))

local ELEMENT_LIST: { Types.ElementTypeDefinition } = {
	{ Id = "Normal", DisplayName = "Normal", Order = 1, Color = Color3.fromRGB(168, 167, 122), Description = "Balanced, non-specialized elemental affinity." },
	{ Id = "Fighting", DisplayName = "Fighting", Order = 2, Color = Color3.fromRGB(194, 46, 40), Description = "Physical combat and martial discipline." },
	{ Id = "Rock", DisplayName = "Rock", Order = 3, Color = Color3.fromRGB(182, 161, 54), Description = "Hardened stone and resilient mineral armor." },
	{ Id = "Fire", DisplayName = "Fire", Order = 4, Color = Color3.fromRGB(238, 129, 48), Description = "Intense heat, flame, and volcanic energy." },
	{ Id = "Poison", DisplayName = "Poison", Order = 5, Color = Color3.fromRGB(163, 62, 161), Description = "Toxins, venom, and corrosive effects." },
	{ Id = "Ghost", DisplayName = "Ghost", Order = 6, Color = Color3.fromRGB(115, 87, 151), Description = "Spectral energy and ethereal phenomena." },
	{ Id = "Water", DisplayName = "Water", Order = 7, Color = Color3.fromRGB(99, 144, 240), Description = "Flowing currents, tides, and aquatic force." },
	{ Id = "Ground", DisplayName = "Ground", Order = 8, Color = Color3.fromRGB(226, 191, 101), Description = "Earth, sand, and tectonic power." },
	{ Id = "Dragon", DisplayName = "Dragon", Order = 9, Color = Color3.fromRGB(111, 53, 252), Description = "Ancient, high-potency draconic essence." },
	{ Id = "Electric", DisplayName = "Electric", Order = 10, Color = Color3.fromRGB(247, 208, 44), Description = "High-voltage arcs and storm energy." },
	{ Id = "Flying", DisplayName = "Flying", Order = 11, Color = Color3.fromRGB(169, 143, 243), Description = "Aerial agility and wind currents." },
	{ Id = "Dark", DisplayName = "Dark", Order = 12, Color = Color3.fromRGB(112, 87, 70), Description = "Shadowed tactics and nocturnal energy." },
	{ Id = "Grass", DisplayName = "Grass", Order = 13, Color = Color3.fromRGB(122, 199, 76), Description = "Botanical growth and natural vitality." },
	{ Id = "Psychic", DisplayName = "Psychic", Order = 14, Color = Color3.fromRGB(249, 85, 135), Description = "Telekinetic and mental resonance." },
	{ Id = "Steel", DisplayName = "Steel", Order = 15, Color = Color3.fromRGB(183, 183, 206), Description = "Refined alloys and metallic defense." },
	{ Id = "Ice", DisplayName = "Ice", Order = 16, Color = Color3.fromRGB(150, 217, 214), Description = "Sub-zero frost and crystalline chill." },
	{ Id = "Bug", DisplayName = "Bug", Order = 17, Color = Color3.fromRGB(166, 185, 26), Description = "Insectoid speed, swarms, and adaptation." },
	{ Id = "Fairy", DisplayName = "Fairy", Order = 18, Color = Color3.fromRGB(214, 133, 173), Description = "Mystic charm and radiant aura." },
}

local BY_ID: { [string]: Types.ElementTypeDefinition } = {}
for _, definition in ipairs(ELEMENT_LIST) do
	BY_ID[definition.Id] = definition
end

local ElementTypes = {
	-- Provisional multiplier constants; final matchup table will be added in the combat milestone.
	ProvisionalMultipliers = {
		SuperEffective = 2.0,
		Neutral = 1.0,
		NotVeryEffective = 0.5,
		Immune = 0.0,
	},
	ById = BY_ID,
	Ordered = ELEMENT_LIST,
}

function ElementTypes.IsValid(id: string): boolean
	return BY_ID[id] ~= nil
end

function ElementTypes.Get(id: string): Types.ElementTypeDefinition?
	return BY_ID[id]
end

function ElementTypes.GetOrdered(): { Types.ElementTypeDefinition }
	return ELEMENT_LIST
end

function ElementTypes.Count(): number
	return #ELEMENT_LIST
end

function ElementTypes.Validate(): Types.ValidationResult
	local errors: { string } = {}
	local seenIds: { [string]: boolean } = {}
	local seenOrders: { [number]: boolean } = {}

	if #ELEMENT_LIST == 0 then
		table.insert(errors, "ElementTypes list cannot be empty.")
	end

	for index, def in ipairs(ELEMENT_LIST) do
		if type(def.Id) ~= "string" or def.Id == "" then
			table.insert(errors, string.format("ElementTypes[%d] has an invalid Id.", index))
		elseif seenIds[def.Id] then
			table.insert(errors, string.format("Duplicate ElementType Id '%s'.", def.Id))
		else
			seenIds[def.Id] = true
		end

		if type(def.DisplayName) ~= "string" or def.DisplayName == "" then
			table.insert(errors, string.format("ElementType '%s' has an invalid DisplayName.", tostring(def.Id)))
		end

		if type(def.Order) ~= "number" or def.Order < 1 then
			table.insert(errors, string.format("ElementType '%s' has an invalid Order.", tostring(def.Id)))
		elseif seenOrders[def.Order] then
			table.insert(errors, string.format("Duplicate ElementType Order %d.", def.Order))
		else
			seenOrders[def.Order] = true
		end
	end

	return {
		Success = #errors == 0,
		Errors = errors,
	}
end

return TableUtil.DeepFreeze(ElementTypes)
