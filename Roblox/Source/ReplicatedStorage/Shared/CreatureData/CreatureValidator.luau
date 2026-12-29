--!strict
--[[
	CreatureValidator.luau
	Comprehensive validator for individual creature definitions and the full creature database.
	Reports exact creature IDs and field names on failure.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")

local Types = require(Shared:WaitForChild("Types"))
local ElementTypes = require(Config:WaitForChild("ElementTypes"))
local RarityTiers = require(Config:WaitForChild("RarityTiers"))
local CreatureStats = require(Config:WaitForChild("CreatureStats"))
local CreatureRoles = require(Config:WaitForChild("CreatureRoles"))

local CreatureValidator = {}

local function isNonEmptyString(value: any): boolean
	return type(value) == "string" and string.match(value, "%S") ~= nil
end

function CreatureValidator.ValidateDefinition(def: any, indexLabel: string?): Types.ValidationResult
	local errors: { string } = {}

	if type(def) ~= "table" then
		return {
			Success = false,
			Errors = { string.format("Creature[%s] must be a table.", indexLabel or "?") },
		}
	end

	local label = if isNonEmptyString(def.Id) then def.Id else (indexLabel or "?")

	if not isNonEmptyString(def.Id) then
		table.insert(errors, string.format("Creature[%s].Id must be a non-empty string.", label))
	end

	if not isNonEmptyString(def.DisplayName) then
		table.insert(errors, string.format("Creature '%s'.DisplayName must be a non-empty string.", label))
	end

	if not isNonEmptyString(def.Description) then
		table.insert(errors, string.format("Creature '%s'.Description must be a non-empty string.", label))
	end

	if not isNonEmptyString(def.ModelId) then
		table.insert(errors, string.format("Creature '%s'.ModelId must be a non-empty placeholder or asset string.", label))
	end

	if type(def.IsStarter) ~= "boolean" then
		table.insert(errors, string.format("Creature '%s'.IsStarter must be a boolean.", label))
	end

	-- Elemental types
	local validPrimary = type(def.PrimaryType) == "string" and ElementTypes.IsValid(def.PrimaryType)
	if not validPrimary then
		table.insert(errors, string.format("Creature '%s'.PrimaryType '%s' is invalid.", label, tostring(def.PrimaryType)))
	end

	if def.SecondaryType ~= nil then
		if type(def.SecondaryType) ~= "string" or not ElementTypes.IsValid(def.SecondaryType) then
			table.insert(errors, string.format("Creature '%s'.SecondaryType '%s' is invalid.", label, tostring(def.SecondaryType)))
		elseif validPrimary and def.SecondaryType == def.PrimaryType then
			table.insert(errors, string.format("Creature '%s'.SecondaryType cannot duplicate PrimaryType '%s'.", label, def.PrimaryType))
		end
	end

	-- Rarity & Role
	if type(def.Rarity) ~= "string" or not RarityTiers.IsValid(def.Rarity) then
		table.insert(errors, string.format("Creature '%s'.Rarity '%s' is invalid.", label, tostring(def.Rarity)))
	end

	if type(def.Role) ~= "string" or not CreatureRoles.IsValid(def.Role) then
		table.insert(errors, string.format("Creature '%s'.Role '%s' is invalid.", label, tostring(def.Role)))
	end

	-- BaseStats
	if type(def.BaseStats) ~= "table" then
		table.insert(errors, string.format("Creature '%s'.BaseStats must be a table.", label))
	else
		for _, statDef in ipairs(CreatureStats.GetOrdered()) do
			local value = def.BaseStats[statDef.Id]
			if value == nil then
				table.insert(errors, string.format("Creature '%s'.BaseStats.%s is missing.", label, statDef.Id))
			elseif type(value) ~= "number" or value ~= value or value ~= math.floor(value) then
				table.insert(errors, string.format("Creature '%s'.BaseStats.%s must be an integer.", label, statDef.Id))
			elseif value < statDef.MinBaseValue or value > statDef.MaxBaseValue then
				table.insert(
					errors,
					string.format(
						"Creature '%s'.BaseStats.%s (%d) is outside bounds [%d, %d].",
						label,
						statDef.Id,
						value,
						statDef.MinBaseValue,
						statDef.MaxBaseValue
					)
				)
			end
		end

		for statKey in pairs(def.BaseStats) do
			if type(statKey) ~= "string" or not CreatureStats.IsValid(statKey) then
				table.insert(errors, string.format("Creature '%s'.BaseStats contains unknown stat '%s'.", label, tostring(statKey)))
			end
		end
	end

	-- Optional Tags
	if def.Tags ~= nil then
		if type(def.Tags) ~= "table" then
			table.insert(errors, string.format("Creature '%s'.Tags must be an array of strings.", label))
		else
			for tagIdx, tag in pairs(def.Tags) do
				if type(tagIdx) ~= "number" or tagIdx < 1 or tagIdx ~= math.floor(tagIdx) then
					table.insert(errors, string.format("Creature '%s'.Tags must be a 1-based array.", label))
					break
				elseif not isNonEmptyString(tag) then
					table.insert(errors, string.format("Creature '%s'.Tags[%d] must be a non-empty string.", label, tagIdx))
				end
			end
		end
	end

	return {
		Success = #errors == 0,
		Errors = errors,
	}
end

function CreatureValidator.ValidateDatabase(definitions: { any }): Types.ValidationResult
	local errors: { string } = {}

	if type(definitions) ~= "table" or #definitions == 0 then
		return {
			Success = false,
			Errors = { "Creature database must be a non-empty array of definitions." },
		}
	end

	local seenIds: { [string]: boolean } = {}
	for index, def in ipairs(definitions) do
		local result = CreatureValidator.ValidateDefinition(def, tostring(index))
		for _, err in ipairs(result.Errors) do
			table.insert(errors, err)
		end

		if type(def) == "table" and isNonEmptyString(def.Id) then
			if seenIds[def.Id] then
				table.insert(errors, string.format("Duplicate creature DefinitionId '%s' at index %d.", def.Id, index))
			else
				seenIds[def.Id] = true
			end
		end
	end

	return {
		Success = #errors == 0,
		Errors = errors,
	}
end

return table.freeze(CreatureValidator)
