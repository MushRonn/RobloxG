--!strict
--[[
	ConfigValidator.luau
	Aggregates validation across all shared configuration modules.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local ElementTypes = require(script.Parent:WaitForChild("ElementTypes"))
local RarityTiers = require(script.Parent:WaitForChild("RarityTiers"))
local CreatureStats = require(script.Parent:WaitForChild("CreatureStats"))
local CreatureRoles = require(script.Parent:WaitForChild("CreatureRoles"))
local ProgressionConfig = require(script.Parent:WaitForChild("ProgressionConfig"))
local ProfileConfig = require(script.Parent:WaitForChild("ProfileConfig"))
local RollConfig = require(script.Parent:WaitForChild("RollConfig"))
local RarityVisualConfig = require(script.Parent:WaitForChild("RarityVisualConfig"))
local CompanionConfig = require(script.Parent:WaitForChild("CompanionConfig"))
local CompanionAnimationConfig = require(script.Parent:WaitForChild("CompanionAnimationConfig"))
local CreatureRegistry = require(Shared:WaitForChild("CreatureData"):WaitForChild("CreatureRegistry"))

local ConfigValidator = {}

type ValidatableConfig = {
	Name: string,
	Validate: () -> Types.ValidationResult,
}

local CONFIG_MODULES: { ValidatableConfig } = {
	{ Name = "GameConfig", Validate = GameConfig.Validate },
	{ Name = "ElementTypes", Validate = ElementTypes.Validate },
	{ Name = "RarityTiers", Validate = RarityTiers.Validate },
	{ Name = "CreatureStats", Validate = CreatureStats.Validate },
	{ Name = "CreatureRoles", Validate = CreatureRoles.Validate },
	{ Name = "ProgressionConfig", Validate = ProgressionConfig.Validate },
	{ Name = "ProfileConfig", Validate = ProfileConfig.Validate },
	{ Name = "RollConfig", Validate = RollConfig.Validate },
	{ Name = "RarityVisualConfig", Validate = RarityVisualConfig.Validate },
	{ Name = "CompanionConfig", Validate = CompanionConfig.Validate },
	{ Name = "CompanionAnimationConfig", Validate = CompanionAnimationConfig.Validate },
	{ Name = "CreatureRegistry", Validate = CreatureRegistry.Validate },
}

function ConfigValidator.ValidateAll(): Types.ValidationResult
	local allErrors: { string } = {}

	for _, entry in ipairs(CONFIG_MODULES) do
		local ok, result = pcall(entry.Validate)
		if not ok then
			table.insert(allErrors, string.format("[%s] Validation threw error: %s", entry.Name, tostring(result)))
		elseif not result.Success then
			for _, err in ipairs(result.Errors) do
				table.insert(allErrors, string.format("[%s] %s", entry.Name, err))
			end
		end
	end

	return {
		Success = #allErrors == 0,
		Errors = allErrors,
	}
end

return table.freeze(ConfigValidator)
