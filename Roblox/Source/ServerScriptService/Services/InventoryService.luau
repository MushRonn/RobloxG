--!strict
--[[
	InventoryService.luau
	Server-authoritative inventory and creature ownership scaffolding.
	Provides validated item quantity updates, creature instance storage,
	and active companion slot assignment without implementing RNG or full creature catalog yet.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Utilities = Shared:WaitForChild("Utilities")

local Types = require(Shared:WaitForChild("Types"))
local GameConfig = require(Config:WaitForChild("GameConfig"))
local ProfileConfig = require(Config:WaitForChild("ProfileConfig"))
local Logger = require(Utilities:WaitForChild("Logger"))

local ServicesFolder = ServerScriptService:WaitForChild("Services")
local PlayerSessionService = require(ServicesFolder:WaitForChild("PlayerSessionService"))
local CreatureCollectionService = require(ServicesFolder:WaitForChild("CreatureCollectionService"))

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

-- Creature Ownership Delegation (delegates to CreatureCollectionService to avoid duplicate APIs)

function InventoryService.GetOwnedCreatures(player: Player): { [string]: Types.CreatureInstance }?
	return CreatureCollectionService.GetOwnedCreatures(player)
end

function InventoryService.GetCreature(player: Player, uniqueId: string): Types.CreatureInstance?
	return CreatureCollectionService.GetCreatureByUniqueId(player, uniqueId)
end

function InventoryService.AddCreatureInstance(
	player: Player,
	definitionId: string,
	level: number?,
	experience: number?
): (boolean, Types.CreatureInstance?, string?)
	return CreatureCollectionService.AddCreature(player, definitionId, {
		Level = level,
		Experience = experience,
	})
end

function InventoryService.RemoveCreatureInstance(player: Player, uniqueId: string): (boolean, string?)
	return CreatureCollectionService.RemoveCreature(player, uniqueId)
end

function InventoryService.SetActiveCompanionSlot(
	player: Player,
	slotIndex: number,
	uniqueId: string?
): (boolean, string?)
	if uniqueId == nil then
		return CreatureCollectionService.UnassignCompanion(player, slotIndex)
	end
	return CreatureCollectionService.AssignCompanion(player, uniqueId, slotIndex, true)
end

function InventoryService:Init()
	Logger.Info(SCOPE, "InventoryService initialized (CompanionSlots=%d).", GameConfig.DefaultActiveCompanionSlots)
end

return InventoryService
