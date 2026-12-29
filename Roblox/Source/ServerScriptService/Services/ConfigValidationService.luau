--!strict
--[[
	ConfigValidationService.luau
	Validates all shared configuration modules during server initialization.
	Fails fast on startup if any configuration invariant is broken.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Utilities = Shared:WaitForChild("Utilities")

local ConfigValidator = require(Config:WaitForChild("ConfigValidator"))
local ElementTypes = require(Config:WaitForChild("ElementTypes"))
local RarityTiers = require(Config:WaitForChild("RarityTiers"))
local CreatureStats = require(Config:WaitForChild("CreatureStats"))
local CreatureRoles = require(Config:WaitForChild("CreatureRoles"))
local GameConfig = require(Config:WaitForChild("GameConfig"))
local Logger = require(Utilities:WaitForChild("Logger"))

local ConfigValidationService = {
	Name = "ConfigValidationService",
}

local SCOPE = "ConfigValidationService"

function ConfigValidationService:Init()
	local result = ConfigValidator.ValidateAll()
	if not result.Success then
		local joined = table.concat(result.Errors, "\n - ")
		error(string.format("Configuration validation failed:\n - %s", joined))
	end

	Logger.Info(
		SCOPE,
		"Validated configs: %d ElementTypes, %d RarityTiers, %d CreatureStats, %d CreatureRoles, MaxLevel=%d, Companions=%d.",
		ElementTypes.Count(),
		RarityTiers.Count(),
		CreatureStats.Count(),
		CreatureRoles.Count(),
		GameConfig.MaxCreatureLevel,
		GameConfig.DefaultActiveCompanionSlots
	)
end

return ConfigValidationService
