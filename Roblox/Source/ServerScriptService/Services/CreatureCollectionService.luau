--!strict
--[[
	CreatureCollectionService.luau
	Server-authoritative creature ownership, collection queries, and 3-slot companion management.
	- Validates all DefinitionIds against CreatureRegistry.
	- Returns defensive copies so callers cannot mutate internal profile tables.
	- Prevents duplicate UniqueIds, multi-slot companion assignment, and deletion of assigned companions.
]]

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local CreatureData = Shared:WaitForChild("CreatureData")
local Utilities = Shared:WaitForChild("Utilities")

local Types = require(Shared:WaitForChild("Types"))
local GameConfig = require(Config:WaitForChild("GameConfig"))
local ProgressionConfig = require(Config:WaitForChild("ProgressionConfig"))
local CreatureRegistry = require(CreatureData:WaitForChild("CreatureRegistry"))
local Logger = require(Utilities:WaitForChild("Logger"))

local ServicesFolder = ServerScriptService:WaitForChild("Services")
local PlayerSessionService = require(ServicesFolder:WaitForChild("PlayerSessionService"))

export type AddCreatureOptions = {
	Level: number?,
	Experience: number?,
	CreatedAt: number?,
	UniqueId: string?,
}

local CreatureCollectionService = {
	Name = "CreatureCollectionService",
}

local SCOPE = "CreatureCollectionService"
local testProfileResolver: ((Player) -> Types.PlayerProfile?)? = nil
local slotChangedListener: ((Player, number, string?) -> ())? = nil

local function isRealPlayer(player: any): boolean
	return typeof(player) == "Instance" and player:IsA("Player")
end

local function resolveProfile(player: Player): Types.PlayerProfile?
	if isRealPlayer(player) then
		-- Real Roblox Player instances always use the production profile resolver.
		-- Test resolvers never intercept real players, even while their profile is still loading.
		return PlayerSessionService.GetProfile(player)
	end
	if testProfileResolver then
		return testProfileResolver(player)
	end
	return nil
end

local function markDirty(player: Player)
	if isRealPlayer(player) then
		PlayerSessionService.MarkDirty(player)
	end
end

function CreatureCollectionService.ShouldMarkDirtyForPlayer(player: Player): boolean
	return isRealPlayer(player)
end

function CreatureCollectionService.SetTestProfileResolver(resolver: ((Player) -> Types.PlayerProfile?)?)
	testProfileResolver = resolver
end

function CreatureCollectionService.GetTestProfileResolver(): ((Player) -> Types.PlayerProfile?)?
	return testProfileResolver
end

function CreatureCollectionService.SetCompanionSlotChangedListener(listener: ((Player, number, string?) -> ())?)
	slotChangedListener = listener
end

function CreatureCollectionService.GetCompanionSlotChangedListener(): ((Player, number, string?) -> ())?
	return slotChangedListener
end

local function isNonEmptyString(value: any): boolean
	return type(value) == "string" and string.match(value, "%S") ~= nil
end

local function isFiniteNonNegativeInteger(value: any): boolean
	return type(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
		and value >= 0
		and value == math.floor(value)
end

local function isValidSlot(slot: any): boolean
	return type(slot) == "number"
		and slot == math.floor(slot)
		and slot >= 1
		and slot <= GameConfig.DefaultActiveCompanionSlots
end

local function copyCreatureInstance(instance: Types.CreatureInstance): Types.CreatureInstance
	return {
		UniqueId = instance.UniqueId,
		DefinitionId = instance.DefinitionId,
		Level = instance.Level,
		Experience = instance.Experience,
		CreatedAt = instance.CreatedAt,
	}
end

function CreatureCollectionService.GetOwnedCreatures(player: Player): { [string]: Types.CreatureInstance }?
	local profile = resolveProfile(player)
	if not profile then
		return nil
	end

	local copy: { [string]: Types.CreatureInstance } = {}
	for uniqueId, instance in pairs(profile.OwnedCreatures) do
		copy[uniqueId] = copyCreatureInstance(instance)
	end
	return copy
end

function CreatureCollectionService.GetCreatureByUniqueId(player: Player, uniqueId: string): Types.CreatureInstance?
	if not isNonEmptyString(uniqueId) then
		return nil
	end

	local profile = resolveProfile(player)
	if not profile then
		return nil
	end

	local instance = profile.OwnedCreatures[uniqueId]
	if not instance then
		return nil
	end

	return copyCreatureInstance(instance)
end

function CreatureCollectionService.HasCreature(player: Player, uniqueId: string): boolean
	if not isNonEmptyString(uniqueId) then
		return false
	end

	local profile = resolveProfile(player)
	if not profile then
		return false
	end

	return profile.OwnedCreatures[uniqueId] ~= nil
end

function CreatureCollectionService.GetCreatureCount(player: Player): number
	local profile = resolveProfile(player)
	if not profile then
		return 0
	end

	local count = 0
	for _ in pairs(profile.OwnedCreatures) do
		count += 1
	end
	return count
end

function CreatureCollectionService.AddCreature(
	player: Player,
	definitionId: string,
	optionalData: AddCreatureOptions?
): (boolean, Types.CreatureInstance?, string?)
	local profile = resolveProfile(player)
	if not profile then
		return false, nil, "SESSION_INACTIVE"
	end

	if not isNonEmptyString(definitionId) or not CreatureRegistry.Exists(definitionId) then
		return false, nil, "INVALID_DEFINITION"
	end

	if optionalData ~= nil and type(optionalData) ~= "table" then
		return false, nil, "INVALID_OPTIONS"
	end

	local level = if optionalData and optionalData.Level ~= nil
		then optionalData.Level
		else ProgressionConfig.MinCreatureLevel
	if not ProgressionConfig.IsValidLevel(level) then
		return false, nil, "INVALID_LEVEL"
	end

	local experience = if optionalData and optionalData.Experience ~= nil
		then optionalData.Experience
		else 0
	if not isFiniteNonNegativeInteger(experience) then
		return false, nil, "INVALID_EXPERIENCE"
	end

	local createdAt = if optionalData and optionalData.CreatedAt ~= nil
		then optionalData.CreatedAt
		else os.time()
	if not isFiniteNonNegativeInteger(createdAt) then
		return false, nil, "INVALID_TIMESTAMP"
	end

	local uniqueId: string
	if optionalData and optionalData.UniqueId ~= nil then
		if not isNonEmptyString(optionalData.UniqueId) then
			return false, nil, "INVALID_UNIQUE_ID"
		end
		if profile.OwnedCreatures[optionalData.UniqueId] ~= nil then
			return false, nil, "DUPLICATE_UNIQUE_ID"
		end
		uniqueId = optionalData.UniqueId
	else
		repeat
			uniqueId = HttpService:GenerateGUID(false)
		until profile.OwnedCreatures[uniqueId] == nil
	end

	local instance: Types.CreatureInstance = {
		UniqueId = uniqueId,
		DefinitionId = definitionId,
		Level = level,
		Experience = experience,
		CreatedAt = createdAt,
	}

	profile.OwnedCreatures[uniqueId] = instance
	markDirty(player)

	Logger.Debug(
		SCOPE,
		"Added creature '%s' (Def=%s, Lv=%d) to %s (%d).",
		uniqueId,
		definitionId,
		level,
		player.Name,
		player.UserId
	)

	return true, copyCreatureInstance(instance), nil
end

function CreatureCollectionService.IsCompanionAssigned(player: Player, uniqueId: string): (boolean, number?)
	if not isNonEmptyString(uniqueId) then
		return false, nil
	end

	local profile = resolveProfile(player)
	if not profile then
		return false, nil
	end

	for slotIndex = 1, GameConfig.DefaultActiveCompanionSlots do
		if profile.ActiveCompanionSlots[slotIndex] == uniqueId then
			return true, slotIndex
		end
	end

	return false, nil
end

function CreatureCollectionService.RemoveCreature(player: Player, uniqueId: string): (boolean, string?)
	local profile = resolveProfile(player)
	if not profile then
		return false, "SESSION_INACTIVE"
	end

	if not isNonEmptyString(uniqueId) then
		return false, "INVALID_UNIQUE_ID"
	end

	if profile.OwnedCreatures[uniqueId] == nil then
		return false, "CREATURE_NOT_FOUND"
	end

	local isAssigned = CreatureCollectionService.IsCompanionAssigned(player, uniqueId)
	if isAssigned then
		return false, "CREATURE_ASSIGNED_AS_COMPANION"
	end

	profile.OwnedCreatures[uniqueId] = nil
	markDirty(player)

	Logger.Debug(SCOPE, "Removed creature '%s' from %s (%d).", uniqueId, player.Name, player.UserId)
	return true, nil
end

function CreatureCollectionService.GetAssignedCompanions(player: Player): { [number]: Types.CreatureInstance }?
	local profile = resolveProfile(player)
	if not profile then
		return nil
	end

	local assigned: { [number]: Types.CreatureInstance } = {}
	for slotIndex = 1, GameConfig.DefaultActiveCompanionSlots do
		local uniqueId = profile.ActiveCompanionSlots[slotIndex]
		if type(uniqueId) == "string" then
			local instance = profile.OwnedCreatures[uniqueId]
			if instance then
				assigned[slotIndex] = copyCreatureInstance(instance)
			else
				Logger.Warn(
					SCOPE,
					"Corrupted companion slot %d for %s (%d): unowned creature '%s'.",
					slotIndex,
					player.Name,
					player.UserId,
					uniqueId
				)
			end
		end
	end

	return assigned
end

function CreatureCollectionService.GetActiveCompanionSlots(player: Player): { [number]: string? }?
	local profile = resolveProfile(player)
	if not profile then
		return nil
	end

	local slotsCopy: { [number]: string? } = {}
	for slotIndex = 1, GameConfig.DefaultActiveCompanionSlots do
		local uniqueId = profile.ActiveCompanionSlots[slotIndex]
		if type(uniqueId) == "string" and profile.OwnedCreatures[uniqueId] ~= nil then
			slotsCopy[slotIndex] = uniqueId
		end
	end
	return slotsCopy
end

function CreatureCollectionService.AssignCompanion(
	player: Player,
	uniqueId: string,
	slot: number,
	replaceOccupied: boolean?
): (boolean, string?)
	local profile = resolveProfile(player)
	if not profile then
		return false, "SESSION_INACTIVE"
	end

	if not isValidSlot(slot) then
		return false, "INVALID_SLOT"
	end

	if not isNonEmptyString(uniqueId) or profile.OwnedCreatures[uniqueId] == nil then
		return false, "CREATURE_NOT_OWNED"
	end

	-- Idempotent if already assigned to the exact requested slot
	if profile.ActiveCompanionSlots[slot] == uniqueId then
		return true, nil
	end

	-- Prevent same creature from occupying multiple slots
	for slotIndex = 1, GameConfig.DefaultActiveCompanionSlots do
		if slotIndex ~= slot and profile.ActiveCompanionSlots[slotIndex] == uniqueId then
			return false, "CREATURE_ALREADY_ASSIGNED"
		end
	end

	-- Prevent accidental overwrite of an occupied slot unless explicitly requested
	if profile.ActiveCompanionSlots[slot] ~= nil and replaceOccupied ~= true then
		return false, "SLOT_OCCUPIED"
	end

	profile.ActiveCompanionSlots[slot] = uniqueId
	markDirty(player)

	if slotChangedListener then
		slotChangedListener(player, slot, uniqueId)
	end

	Logger.Debug(SCOPE, "Assigned companion '%s' to slot %d for %s (%d).", uniqueId, slot, player.Name, player.UserId)
	return true, nil
end

function CreatureCollectionService.UnassignCompanion(player: Player, slot: number): (boolean, string?)
	local profile = resolveProfile(player)
	if not profile then
		return false, "SESSION_INACTIVE"
	end

	if not isValidSlot(slot) then
		return false, "INVALID_SLOT"
	end

	if profile.ActiveCompanionSlots[slot] ~= nil then
		profile.ActiveCompanionSlots[slot] = nil
		markDirty(player)
		if slotChangedListener then
			slotChangedListener(player, slot, nil)
		end
		Logger.Debug(SCOPE, "Unassigned companion slot %d for %s (%d).", slot, player.Name, player.UserId)
	end

	return true, nil
end

function CreatureCollectionService:Init()
	Logger.Info(
		SCOPE,
		"CreatureCollectionService initialized (%d creature definitions, %d companion slots).",
		CreatureRegistry.Count(),
		GameConfig.DefaultActiveCompanionSlots
	)
end

return CreatureCollectionService
