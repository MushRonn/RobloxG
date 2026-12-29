--!strict
--[[
	RollConfig.luau
	Configurable settings and provisional rarity probabilities for the free RNG roll system.
	Probabilities must be positive, finite, include all 8 rarity tiers, and sum to 100%.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local TableUtil = require(Shared:WaitForChild("Utilities"):WaitForChild("TableUtil"))
local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local RarityTiers = require(script.Parent:WaitForChild("RarityTiers"))

local PROBABILITY_TOLERANCE = 1e-6

local RollConfig = {
	FreeRollCooldownSeconds = GameConfig.Rolls.ProvisionalCooldownSeconds,
	MaxBonusRolls = 10_000,

	-- Anti-spam rate limiting
	MaxRequestsPerWindow = 5,
	RateLimitWindowSeconds = 2,
	ProcessedRequestCacheSize = 32,

	-- Fair-play invariants
	PaidLuckAllowed = false,
	Pity = {
		Enabled = false,
	},

	-- Provisional rarity probabilities (percent, must sum to 100.0)
	ProvisionalRarityProbabilities = {
		Common = 55.0,
		Uncommon = 25.0,
		Rare = 12.0,
		Epic = 5.0,
		Legendary = 2.0,
		Mythical = 0.9,
		Secret = 0.09,
		Celestial = 0.01,
	} :: { [string]: number },
}

function RollConfig.ValidateProbabilities(probabilities: any): Types.ValidationResult
	local errors: { string } = {}

	if type(probabilities) ~= "table" then
		return {
			Success = false,
			Errors = { "Rarity probabilities must be a table." },
		}
	end

	local sum = 0
	for _, tier in ipairs(RarityTiers.GetOrdered()) do
		local value = probabilities[tier.Id]
		if type(value) ~= "number" then
			table.insert(errors, string.format("Probability for '%s' must be a number.", tier.Id))
		elseif value ~= value or value == math.huge or value == -math.huge then
			table.insert(errors, string.format("Probability for '%s' must be finite.", tier.Id))
		elseif value <= 0 then
			table.insert(errors, string.format("Probability for '%s' must be > 0 (got %s).", tier.Id, tostring(value)))
		else
			sum += value
		end
	end

	for key in pairs(probabilities) do
		if type(key) ~= "string" or not RarityTiers.IsValid(key) then
			table.insert(errors, string.format("Unknown rarity key '%s' in probabilities.", tostring(key)))
		end
	end

	if #errors == 0 and math.abs(sum - 100.0) > PROBABILITY_TOLERANCE then
		table.insert(errors, string.format("Rarity probabilities must sum to 100%% (got %.6f%%).", sum))
	end

	return {
		Success = #errors == 0,
		Errors = errors,
	}
end

function RollConfig.Validate(): Types.ValidationResult
	local errors: { string } = {}

	if type(RollConfig.FreeRollCooldownSeconds) ~= "number"
		or RollConfig.FreeRollCooldownSeconds <= 0
		or RollConfig.FreeRollCooldownSeconds ~= math.floor(RollConfig.FreeRollCooldownSeconds)
	then
		table.insert(errors, "RollConfig.FreeRollCooldownSeconds must be a positive integer.")
	end

	if type(RollConfig.MaxBonusRolls) ~= "number"
		or RollConfig.MaxBonusRolls < 1
		or RollConfig.MaxBonusRolls ~= math.floor(RollConfig.MaxBonusRolls)
	then
		table.insert(errors, "RollConfig.MaxBonusRolls must be a positive integer.")
	end

	if type(RollConfig.MaxRequestsPerWindow) ~= "number" or RollConfig.MaxRequestsPerWindow < 1 then
		table.insert(errors, "RollConfig.MaxRequestsPerWindow must be >= 1.")
	end

	if type(RollConfig.RateLimitWindowSeconds) ~= "number" or RollConfig.RateLimitWindowSeconds <= 0 then
		table.insert(errors, "RollConfig.RateLimitWindowSeconds must be > 0.")
	end

	if RollConfig.PaidLuckAllowed ~= false then
		table.insert(errors, "RollConfig.PaidLuckAllowed must be false.")
	end

	if type(RollConfig.Pity) ~= "table" or RollConfig.Pity.Enabled ~= false then
		table.insert(errors, "RollConfig.Pity.Enabled must be false in Task 005.")
	end

	local probValidation = RollConfig.ValidateProbabilities(RollConfig.ProvisionalRarityProbabilities)
	if not probValidation.Success then
		for _, err in ipairs(probValidation.Errors) do
			table.insert(errors, err)
		end
	end

	return {
		Success = #errors == 0,
		Errors = errors,
	}
end

return TableUtil.DeepFreeze(RollConfig)
