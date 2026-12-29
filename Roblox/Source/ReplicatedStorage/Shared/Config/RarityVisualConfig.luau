--!strict
--[[
	RarityVisualConfig.luau
	Consistent visual presentation configuration for all 8 rarity tiers.
	Reuses colors from RarityTiers; never alters roll probabilities.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local TableUtil = require(Shared:WaitForChild("Utilities"):WaitForChild("TableUtil"))
local RarityTiers = require(script.Parent:WaitForChild("RarityTiers"))

export type RarityVisualDefinition = {
	Id: Types.RarityTierId,
	AccentColor: Color3,
	GlowColor: Color3,
	BadgeTextColor: Color3,
	RevealDuration: number,
	PulseIntensity: number,
	ShowAccentRing: boolean,
}

local function tierColor(id: Types.RarityTierId): Color3
	local def = RarityTiers.Get(id)
	return if def then def.Color else Color3.fromRGB(200, 200, 200)
end

local VISUAL_LIST: { RarityVisualDefinition } = {
	{
		Id = "Common",
		AccentColor = tierColor("Common"),
		GlowColor = Color3.fromRGB(140, 148, 165),
		BadgeTextColor = Color3.fromRGB(20, 24, 34),
		RevealDuration = 0.45,
		PulseIntensity = 0.05,
		ShowAccentRing = false,
	},
	{
		Id = "Uncommon",
		AccentColor = tierColor("Uncommon"),
		GlowColor = Color3.fromRGB(82, 178, 100),
		BadgeTextColor = Color3.fromRGB(15, 25, 18),
		RevealDuration = 0.55,
		PulseIntensity = 0.08,
		ShowAccentRing = false,
	},
	{
		Id = "Rare",
		AccentColor = tierColor("Rare"),
		GlowColor = Color3.fromRGB(74, 152, 240),
		BadgeTextColor = Color3.fromRGB(245, 248, 255),
		RevealDuration = 0.65,
		PulseIntensity = 0.14,
		ShowAccentRing = true,
	},
	{
		Id = "Epic",
		AccentColor = tierColor("Epic"),
		GlowColor = Color3.fromRGB(178, 92, 240),
		BadgeTextColor = Color3.fromRGB(248, 244, 255),
		RevealDuration = 0.80,
		PulseIntensity = 0.20,
		ShowAccentRing = true,
	},
	{
		Id = "Legendary",
		AccentColor = tierColor("Legendary"),
		GlowColor = Color3.fromRGB(255, 185, 64),
		BadgeTextColor = Color3.fromRGB(28, 20, 8),
		RevealDuration = 0.95,
		PulseIntensity = 0.28,
		ShowAccentRing = true,
	},
	{
		Id = "Mythical",
		AccentColor = tierColor("Mythical"),
		GlowColor = Color3.fromRGB(245, 78, 142),
		BadgeTextColor = Color3.fromRGB(255, 245, 250),
		RevealDuration = 1.10,
		PulseIntensity = 0.34,
		ShowAccentRing = true,
	},
	{
		Id = "Secret",
		AccentColor = tierColor("Secret"),
		GlowColor = Color3.fromRGB(56, 228, 210),
		BadgeTextColor = Color3.fromRGB(10, 26, 26),
		RevealDuration = 1.25,
		PulseIntensity = 0.40,
		ShowAccentRing = true,
	},
	{
		Id = "Celestial",
		AccentColor = tierColor("Celestial"),
		GlowColor = Color3.fromRGB(255, 240, 156),
		BadgeTextColor = Color3.fromRGB(30, 24, 10),
		RevealDuration = 1.40,
		PulseIntensity = 0.45,
		ShowAccentRing = true,
	},
}

local BY_ID: { [string]: RarityVisualDefinition } = {}
for _, def in ipairs(VISUAL_LIST) do
	BY_ID[def.Id] = def
end

local RarityVisualConfig = {
	ById = BY_ID,
}

function RarityVisualConfig.Get(rarityId: string): RarityVisualDefinition
	return BY_ID[rarityId] or BY_ID.Common
end

function RarityVisualConfig.Validate(): Types.ValidationResult
	local errors: { string } = {}
	for _, tier in ipairs(RarityTiers.GetOrdered()) do
		local visual = BY_ID[tier.Id]
		if not visual then
			table.insert(errors, string.format("Missing RarityVisualConfig for '%s'.", tier.Id))
		elseif visual.RevealDuration <= 0 then
			table.insert(errors, string.format("Invalid RevealDuration for '%s'.", tier.Id))
		end
	end
	return {
		Success = #errors == 0,
		Errors = errors,
	}
end

return TableUtil.DeepFreeze(RarityVisualConfig)
