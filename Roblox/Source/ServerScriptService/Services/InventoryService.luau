--!strict
--[[
	InventoryService.luau
	Server-authoritative inventory and creature ownership scaffolding.
	Provides validated item quantity updates, creature instance storage,
	and active companion slot assignment without implementing RNG or full creature catalog yet.
]]

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Utilities = Shared:WaitForChild("Utilities")

local Types = require(Shared:WaitForChild("Types"))
local GameConfig = require(Config:WaitForChild("GameConfig"))
local ProfileConfig = require(Config:WaitForChild("ProfileConfig"))
local ProgressionConfig = require(Config:WaitForChild("ProgressionConfig"))
local Logger = require(Utilities:WaitForChild("Logger"))

local ServicesFolder = ServerScriptService:WaitForChild("Services")
local PlayerSessionService = require(ServicesFolder:WaitForChild("PlayerSessionService"))

local InventoryService = {
	Name = "InventoryService",
}

local SCOPE = "InventoryService"

local function isValidNonEmptyId(id: any): boolean
	return type(id) == "string" and id ~= ""
end

local function isValidPositiveInteger(value: any): boolean
	return type(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
		and value > 0
		and value == math.floor(value)
end

-- Inventory Items API

function InventoryService.GetItemQuantity(player: Player, itemId: string): number
	if not isValidNonEmptyId(itemId) then
		return 0
	end

	local profile = PlayerSessionService.GetProfile(player)
	if not profile then
		return 0
	end

	local entry = profile.Inventory[itemId]
	return if entry then entry.Quantity else 0
end

function InventoryService.HasItem(player: Player, itemId: string, quantity: number): boolean
	if not isValidPositiveInteger(quantity) then
		return false
	end
	return InventoryService.GetItemQuantity(player, itemId) >= quantity
end

function InventoryService.AddItem(
	player: Player,
	itemId: string,
	quantity: number,
	reason: string?
): (boolean, number?, string?)
	if not isValidNonEmptyId(itemId) then
		return false, nil, "Invalid itemId."
	end

	if not isValidPositiveInteger(quantity) then
		return false, nil, "Quantity must be a positive integer."
	end

	local profile = PlayerSessionService.GetProfile(player)
	if not profile then
		return false, nil, "Player session is not active."
	end

	local existing = profile.Inventory[itemId]
	local currentQty = if existing then existing.Quantity else 0
	local nextQty = currentQty + quantity

	if nextQty > ProfileConfig.MaxInventoryItemQuantity then
		return false, currentQty, "Item quantity would exceed MaxInventoryItemQuantity."
	end

	profile.Inventory[itemId] = {
		ItemId = itemId,
		Quantity = nextQty,
	}
	PlayerSessionService.MarkDirty(player)

	Logger.Debug(
		SCOPE,
		"+%d item '%s' for %s (%d) -> %d [%s]",
		quantity,
		itemId,
		player.Name,
		player.UserId,
		nextQty,
		reason or "unspecified"
	)

	return true, nextQty, nil
end

function InventoryService.RemoveItem(
	player: Player,
	itemId: string,
	quantity: number,
	reason: string?
): (boolean, number?, string?)
	if not isValidNonEmptyId(itemId) then
		return false, nil, "Invalid itemId."
	end

	if not isValidPositiveInteger(quantity) then
		return false, nil, "Quantity must be a positive integer."
	end

	local profile = PlayerSessionService.GetProfile(player)
	if not profile then
		return false, nil, "Player session is not active."
	end

	local existing = profile.Inventory[itemId]
	if not existing or existing.Quantity < quantity then
		return false, if existing then existing.Quantity else 0, "Insufficient item quantity."
	end

	local nextQty = existing.Quantity - quantity
	if nextQty == 0 then
		profile.Inventory[itemId] = nil
	else
		existing.Quantity = nextQty
	end
	PlayerSessionService.MarkDirty(player)

	Logger.Debug(
		SCOPE,
		"-%d item '%s' for %s (%d) -> %d [%s]",
		quantity,
		itemId,
		player.Name,
		player.UserId,
		nextQty,
		reason or "unspecified"
	)

	return true, nextQty, nil
end

-- Creature Ownership Scaffolding API

function InventoryService.GetOwnedCreatures(player: Player): { [string]: Types.CreatureInstance }?
	local profile = PlayerSessionService.GetProfile(player)
	if not profile then
		return nil
	end
	return profile.OwnedCreatures
end

function InventoryService.GetCreature(player: Player, uniqueId: string): Types.CreatureInstance?
	if not isValidNonEmptyId(uniqueId) then
		return nil
	end

	local profile = PlayerSessionService.GetProfile(player)
	if not profile then
		return nil
	end

	return profile.OwnedCreatures[uniqueId]
end

function InventoryService.AddCreatureInstance(
	player: Player,
	definitionId: string,
	level: number?,
	experience: number?
): (boolean, Types.CreatureInstance?, string?)
	if not isValidNonEmptyId(definitionId) then
		return false, nil, "Invalid definitionId."
	end

	local resolvedLevel = level or ProgressionConfig.MinCreatureLevel
	if not ProgressionConfig.IsValidLevel(resolvedLevel) then
		return false, nil, "Invalid creature level."
	end

	local resolvedExp = experience or 0
	if type(resolvedExp) ~= "number" or resolvedExp < 0 or resolvedExp ~= math.floor(resolvedExp) then
		return false, nil, "Invalid creature experience."
	end

	local profile = PlayerSessionService.GetProfile(player)
	if not profile then
		return false, nil, "Player session is not active."
	end

	local uniqueId: string
	repeat
		uniqueId = HttpService:GenerateGUID(false)
	until not profile.OwnedCreatures[uniqueId]
	local instance: Types.CreatureInstance = {
		UniqueId = uniqueId,
		DefinitionId = definitionId,
		Level = resolvedLevel,
		Experience = resolvedExp,
		CreatedAt = os.time(),
	}

	profile.OwnedCreatures[uniqueId] = instance
	PlayerSessionService.MarkDirty(player)

	Logger.Debug(
		SCOPE,
		"Added creature '%s' (Def=%s, Lv=%d) to %s (%d).",
		uniqueId,
		definitionId,
		resolvedLevel,
		player.Name,
		player.UserId
	)

	return true, instance, nil
end

function InventoryService.RemoveCreatureInstance(player: Player, uniqueId: string): (boolean, string?)
	if not isValidNonEmptyId(uniqueId) then
		return false, "Invalid uniqueId."
	end

	local profile = PlayerSessionService.GetProfile(player)
	if not profile then
		return false, "Player session is not active."
	end

	if not profile.OwnedCreatures[uniqueId] then
		return false, "Creature not found."
	end

	-- Clear from any active companion slots first
	for slotIndex = 1, GameConfig.DefaultActiveCompanionSlots do
		if profile.ActiveCompanionSlots[slotIndex] == uniqueId then
			profile.ActiveCompanionSlots[slotIndex] = nil
		end
	end

	profile.OwnedCreatures[uniqueId] = nil
	PlayerSessionService.MarkDirty(player)

	Logger.Debug(SCOPE, "Removed creature '%s' from %s (%d).", uniqueId, player.Name, player.UserId)
	return true, nil
end

function InventoryService.SetActiveCompanionSlot(
	player: Player,
	slotIndex: number,
	uniqueId: string?
): (boolean, string?)
	if type(slotIndex) ~= "number"
		or slotIndex < 1
		or slotIndex > GameConfig.DefaultActiveCompanionSlots
		or slotIndex ~= math.floor(slotIndex)
	then
		return false, "Invalid companion slot index."
	end

	local profile = PlayerSessionService.GetProfile(player)
	if not profile then
		return false, "Player session is not active."
	end

	if uniqueId == nil then
		profile.ActiveCompanionSlots[slotIndex] = nil
		PlayerSessionService.MarkDirty(player)
		return true, nil
	end

	if not isValidNonEmptyId(uniqueId) or not profile.OwnedCreatures[uniqueId] then
		return false, "Player does not own specified creature."
	end

	-- Prevent equipping the same creature in multiple slots
	for idx = 1, GameConfig.DefaultActiveCompanionSlots do
		if idx ~= slotIndex and profile.ActiveCompanionSlots[idx] == uniqueId then
			return false, "Creature is already equipped in another companion slot."
		end
	end

	profile.ActiveCompanionSlots[slotIndex] = uniqueId
	PlayerSessionService.MarkDirty(player)
	return true, nil
end

function InventoryService:Init()
	Logger.Info(SCOPE, "InventoryService initialized (CompanionSlots=%d).", GameConfig.DefaultActiveCompanionSlots)
end

return InventoryService
