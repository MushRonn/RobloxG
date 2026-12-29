--!strict
--[[
	RarityTiers.luau
	Canonical definitions for the 8 creature rarity tiers.
	ProvisionalWeight values are configurable and not final RNG probabilities.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local TableUtil = require(Shared:WaitForChild("Utilities"):WaitForChild("TableUtil"))

local RARITY_LIST: { Types.RarityTierDefinition } = {
	{ Id = "Common", DisplayName = "Common", Rank = 1, Color = Color3.fromRGB(180, 180, 180), ProvisionalWeight = 55.0 },
	{ Id = "Uncommon", DisplayName = "Uncommon", Rank = 2, Color = Color3.fromRGB(92, 196, 108), ProvisionalWeight = 25.0 },
	{ Id = "Rare", DisplayName = "Rare", Rank = 3, Color = Color3.fromRGB(74, 144, 226), ProvisionalWeight = 12.0 },
	{ Id = "Epic", DisplayName = "Epic", Rank = 4, Color = Color3.fromRGB(163, 73, 224), ProvisionalWeight = 5.0 },
	{ Id = "Legendary", DisplayName = "Legendary", Rank = 5, Color = Color3.fromRGB(245, 166, 35), ProvisionalWeight = 2.0 },
	{ Id = "Mythical", DisplayName = "Mythical", Rank = 6, Color = Color3.fromRGB(235, 64, 122), ProvisionalWeight = 0.9 },
	{ Id = "Secret", DisplayName = "Secret", Rank = 7, Color = Color3.fromRGB(45, 212, 191), ProvisionalWeight = 0.09 },
	{ Id = "Celestial", DisplayName = "Celestial", Rank = 8, Color = Color3.fromRGB(255, 232, 128), ProvisionalWeight = 0.01 },
}

local BY_ID: { [string]: Types.RarityTierDefinition } = {}
for _, definition in ipairs(RARITY_LIST) do
	BY_ID[definition.Id] = definition
end

local RarityTiers = {
	ById = BY_ID,
	Ordered = RARITY_LIST,
}

function RarityTiers.IsValid(id: string): boolean
	return BY_ID[id] ~= nil
end

function RarityTiers.Get(id: string): Types.RarityTierDefinition?
	return BY_ID[id]
end

function RarityTiers.GetOrdered(): { Types.RarityTierDefinition }
	return RARITY_LIST
end

function RarityTiers.Count(): number
	return #RARITY_LIST
end

function RarityTiers.Compare(a: string, b: string): number?
	local defA = BY_ID[a]
	local defB = BY_ID[b]
	if not defA or not defB then
		return nil
	end
	if defA.Rank < defB.Rank then
		return -1
	elseif defA.Rank > defB.Rank then
		return 1
	end
	return 0
end

function RarityTiers.Validate(): Types.ValidationResult
	local errors: { string } = {}
	local seenIds: { [string]: boolean } = {}
	local seenRanks: { [number]: boolean } = {}

	if #RARITY_LIST == 0 then
		table.insert(errors, "RarityTiers list cannot be empty.")
	end

	for index, def in ipairs(RARITY_LIST) do
		if type(def.Id) ~= "string" or def.Id == "" then
			table.insert(errors, string.format("RarityTiers[%d] has an invalid Id.", index))
		elseif seenIds[def.Id] then
			table.insert(errors, string.format("Duplicate RarityTier Id '%s'.", def.Id))
		else
			seenIds[def.Id] = true
		end

		if type(def.DisplayName) ~= "string" or def.DisplayName == "" then
			table.insert(errors, string.format("RarityTier '%s' has an invalid DisplayName.", tostring(def.Id)))
		end

		if type(def.Rank) ~= "number" or def.Rank < 1 then
			table.insert(errors, string.format("RarityTier '%s' has an invalid Rank.", tostring(def.Id)))
		elseif seenRanks[def.Rank] then
			table.insert(errors, string.format("Duplicate RarityTier Rank %d.", def.Rank))
		else
			seenRanks[def.Rank] = true
		end

		if type(def.ProvisionalWeight) ~= "number" or def.ProvisionalWeight <= 0 then
			table.insert(errors, string.format("RarityTier '%s' ProvisionalWeight must be > 0.", tostring(def.Id)))
		end
	end

	return {
		Success = #errors == 0,
		Errors = errors,
	}
end

return TableUtil.DeepFreeze(RarityTiers)
