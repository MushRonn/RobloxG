--!strict
--[[
	LiveTestBridge.server.luau
	Studio-only BindableFunction bridge so the Roblox Studio Command Bar can invoke
	EconomyService, InventoryService, and PlayerSessionService inside the actual
	Server Script VM (avoiding the Command Bar's separate require() cache).
	Completely inert outside Roblox Studio.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

if not RunService:IsStudio() then
	return
end

local ServicesFolder = ServerScriptService:WaitForChild("Services")
local PlayerSessionService = require(ServicesFolder:WaitForChild("PlayerSessionService"))
local EconomyService = require(ServicesFolder:WaitForChild("EconomyService"))
local InventoryService = require(ServicesFolder:WaitForChild("InventoryService"))

local testsFolder = ServerStorage:FindFirstChild("Tests")
if not testsFolder then
	testsFolder = Instance.new("Folder")
	testsFolder.Name = "Tests"
	testsFolder.Parent = ServerStorage
end

local existingBridge = testsFolder:FindFirstChild("LiveTestBridge")
if existingBridge then
	existingBridge:Destroy()
end

local bridge = Instance.new("BindableFunction")
bridge.Name = "LiveTestBridge"
bridge.Parent = testsFolder

bridge.OnInvoke = function(action: string, targetPlayer: Player?)
	local player = targetPlayer or Players:GetPlayers()[1]
	if not player then
		return { Success = false, Error = "No player found in Players." }
	end

	if action == "InspectSession" then
		local session = PlayerSessionService.GetSession(player)
		return {
			Success = true,
			IsActive = PlayerSessionService.IsSessionActive(player),
			State = if session then session.State else "NONE",
			Coins = EconomyService.GetBalance(player, "Coins"),
			EventTokens = EconomyService.GetBalance(player, "EventTokens"),
			TestHerbQty = InventoryService.GetItemQuantity(player, "TestHerb"),
		}
	elseif action == "InspectCreatures" then
		local profile = PlayerSessionService.GetProfile(player)
		if not profile then
			return { Success = false, Error = "Player session is not active in Server VM." }
		end

		local creatures = {}
		local creatureCount = 0
		for uniqueId, creature in pairs(profile.OwnedCreatures) do
			creatureCount += 1
			creatures[uniqueId] = {
				UniqueId = creature.UniqueId,
				DefinitionId = creature.DefinitionId,
				Level = creature.Level,
				Experience = creature.Experience,
				CreatedAt = creature.CreatedAt,
			}
		end

		local companionSlots = {}
		for slotIndex, uniqueId in pairs(profile.ActiveCompanionSlots) do
			companionSlots[slotIndex] = uniqueId
		end

		return {
			Success = true,
			CreatureCount = creatureCount,
			OwnedCreatures = creatures,
			ActiveCompanionSlots = companionSlots,
		}
	elseif action == "RunSmokeTest" then
		if not PlayerSessionService.IsSessionActive(player) then
			return { Success = false, Error = "Player session is not active in Server VM." }
		end

		local addCoinsOk, coinsAfterAdd, addCoinsErr = EconomyService.AddCurrency(player, "Coins", 250, "studio_bridge_test")
		local spendCoinsOk, coinsAfterSpend, spendCoinsErr = EconomyService.SpendCurrency(player, "Coins", 50, "studio_bridge_test")
		local addItemOk, itemQty, addItemErr = InventoryService.AddItem(player, "TestHerb", 3, "studio_bridge_test")
		local addCreatureOk, creature, addCreatureErr = InventoryService.AddCreatureInstance(player, "Mossling", 5, 10)
		local equipOk, equipErr = false, "no creature"
		if addCreatureOk and creature then
			equipOk, equipErr = InventoryService.SetActiveCompanionSlot(player, 1, creature.UniqueId)
		end

		return {
			Success = addCoinsOk and spendCoinsOk and addItemOk and addCreatureOk and equipOk,
			AddCoins = { addCoinsOk, coinsAfterAdd, addCoinsErr },
			SpendCoins = { spendCoinsOk, coinsAfterSpend, spendCoinsErr },
			AddItem = { addItemOk, itemQty, addItemErr },
			AddCreature = { addCreatureOk, if creature then creature.UniqueId else nil, addCreatureErr },
			EquipCompanion = { equipOk, equipErr },
		}
	end

	return { Success = false, Error = string.format("Unknown action '%s'.", tostring(action)) }
end
