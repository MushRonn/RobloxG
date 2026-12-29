--!strict
--[[
	GameConfig.luau
	Core game-wide configuration and architectural invariants.
	Provisional gameplay values are clearly marked and kept configurable.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local TableUtil = require(Shared:WaitForChild("Utilities"):WaitForChild("TableUtil"))

local GameConfig = {
	-- Identity
	ProjectName = "RobloxG",
	MilestoneVersion = "0.1.0-foundation",

	-- Core creature & companion rules
	MinElementTypesPerCreature = 1,
	MaxElementTypesPerCreature = 2,
	DefaultActiveCompanionSlots = 3,
	MaxCreatureLevel = 100,

	-- Free RNG roll settings (provisional, configurable; 3s prototype cooldown)
	Rolls = {
		FreeRollsEnabled = true,
		PaidLuckUpgradesAllowed = false,
		ProvisionalCooldownSeconds = 3,
		MilestoneRewardsEnabled = true,
	},

	-- Currency identifiers (personal, server-authoritative)
	Currencies = {
		Primary = "Coins",
		Event = "EventTokens",
	},

	-- Security & architecture flags
	Security = {
		ServerAuthoritativeGameplay = true,
		TrustClientValues = false,
	},
}

function GameConfig.Validate(): Types.ValidationResult
	local errors: { string } = {}

	if type(GameConfig.ProjectName) ~= "string" or GameConfig.ProjectName == "" then
		table.insert(errors, "GameConfig.ProjectName must be a non-empty string.")
	end

	if GameConfig.MinElementTypesPerCreature < 1 then
		table.insert(errors, "GameConfig.MinElementTypesPerCreature must be >= 1.")
	end

	if GameConfig.MaxElementTypesPerCreature < GameConfig.MinElementTypesPerCreature then
		table.insert(errors, "GameConfig.MaxElementTypesPerCreature must be >= MinElementTypesPerCreature.")
	end

	if GameConfig.DefaultActiveCompanionSlots ~= 3 then
		table.insert(errors, "GameConfig.DefaultActiveCompanionSlots must be 3 for the initial game design.")
	end

	if GameConfig.MaxCreatureLevel ~= 100 then
		table.insert(errors, "GameConfig.MaxCreatureLevel must be 100 for the initial game design.")
	end

	if GameConfig.Rolls.PaidLuckUpgradesAllowed ~= false then
		table.insert(errors, "GameConfig.Rolls.PaidLuckUpgradesAllowed must be false (no pay-to-win).")
	end

	if GameConfig.Rolls.ProvisionalCooldownSeconds <= 0 then
		table.insert(errors, "GameConfig.Rolls.ProvisionalCooldownSeconds must be > 0.")
	end

	if GameConfig.Security.ServerAuthoritativeGameplay ~= true or GameConfig.Security.TrustClientValues ~= false then
		table.insert(errors, "GameConfig.Security must enforce server authority and never trust client values.")
	end

	return {
		Success = #errors == 0,
		Errors = errors,
	}
end

return TableUtil.DeepFreeze(GameConfig)
