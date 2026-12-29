--!strict
--[[
	CreatureRegistry.luau
	Indexed, immutable, deterministic registry of all creature definitions.
	Provides O(1) lookups by DefinitionId, Rarity, ElementType, and Role.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Utilities = Shared:WaitForChild("Utilities")

local Types = require(Shared:WaitForChild("Types"))
local ElementTypes = require(Config:WaitForChild("ElementTypes"))
local RarityTiers = require(Config:WaitForChild("RarityTiers"))
local CreatureRoles = require(Config:WaitForChild("CreatureRoles"))
local TableUtil = require(Utilities:WaitForChild("TableUtil"))

local CreatureDefinitions = require(script.Parent:WaitForChild("CreatureDefinitions"))
local CreatureValidator = require(script.Parent:WaitForChild("CreatureValidator"))

local byId: { [string]: Types.CreatureDefinition } = {}
local byRarity: { [string]: { Types.CreatureDefinition } } = {}
local byElement: { [string]: { Types.CreatureDefinition } } = {}
local byRole: { [string]: { Types.CreatureDefinition } } = {}
local orderedAll: { Types.CreatureDefinition } = {}

local EMPTY_LIST: { Types.CreatureDefinition } = table.freeze({})

for _, tier in ipairs(RarityTiers.GetOrdered()) do
	byRarity[tier.Id] = {}
end
for _, element in ipairs(ElementTypes.GetOrdered()) do
	byElement[element.Id] = {}
end
for _, role in ipairs(CreatureRoles.GetOrdered()) do
	byRole[role.Id] = {}
end

for _, def in ipairs(CreatureDefinitions) do
	if byId[def.Id] then
		error(string.format("[CreatureRegistry] Duplicate DefinitionId '%s'.", def.Id))
	end

	byId[def.Id] = def
	table.insert(orderedAll, def)

	if byRarity[def.Rarity] then
		table.insert(byRarity[def.Rarity], def)
	end

	if byElement[def.PrimaryType] then
		table.insert(byElement[def.PrimaryType], def)
	end

	if def.SecondaryType and def.SecondaryType ~= def.PrimaryType and byElement[def.SecondaryType] then
		table.insert(byElement[def.SecondaryType], def)
	end

	if byRole[def.Role] then
		table.insert(byRole[def.Role], def)
	end
end

TableUtil.DeepFreeze(byId)
TableUtil.DeepFreeze(byRarity)
TableUtil.DeepFreeze(byElement)
TableUtil.DeepFreeze(byRole)
TableUtil.DeepFreeze(orderedAll)

local CreatureRegistry = {}

function CreatureRegistry.Exists(definitionId: string): boolean
	if type(definitionId) ~= "string" then
		return false
	end
	return byId[definitionId] ~= nil
end

function CreatureRegistry.GetById(definitionId: string): Types.CreatureDefinition?
	if type(definitionId) ~= "string" then
		return nil
	end
	return byId[definitionId]
end

function CreatureRegistry.GetAll(): { Types.CreatureDefinition }
	return orderedAll
end

function CreatureRegistry.GetByRarity(rarity: Types.RarityTierId): { Types.CreatureDefinition }
	return byRarity[rarity] or EMPTY_LIST
end

function CreatureRegistry.GetByElementType(elementType: Types.ElementTypeId): { Types.CreatureDefinition }
	return byElement[elementType] or EMPTY_LIST
end

function CreatureRegistry.GetByRole(role: Types.CreatureRoleId): { Types.CreatureDefinition }
	return byRole[role] or EMPTY_LIST
end

function CreatureRegistry.Count(): number
	return #orderedAll
end

function CreatureRegistry.Validate(): Types.ValidationResult
	return CreatureValidator.ValidateDatabase(orderedAll)
end

return table.freeze(CreatureRegistry)
