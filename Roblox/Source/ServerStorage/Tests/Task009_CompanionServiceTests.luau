--!strict
--[[
	Task009_CompanionServiceTests.luau
	Unit & integration test suite for Task 009 (Companion Spawning & Following).
	Uses isolated mock profiles and a temporary test folder; never mutates real DataStore records.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local CreatureData = Shared:WaitForChild("CreatureData")

local GameConfig = require(Config:WaitForChild("GameConfig"))
local ProfileConfig = require(Config:WaitForChild("ProfileConfig"))
local CompanionConfig = require(Config:WaitForChild("CompanionConfig"))
local CreatureRegistry = require(CreatureData:WaitForChild("CreatureRegistry"))

local DataFolder = ServerScriptService:WaitForChild("Data")
local ServicesFolder = ServerScriptService:WaitForChild("Services")

local ProfileSchema = require(DataFolder:WaitForChild("ProfileSchema"))
local CreatureCollectionService = require(ServicesFolder:WaitForChild("CreatureCollectionService"))
local CompanionService = require(ServicesFolder:WaitForChild("CompanionService"))

local Tests = {}

function Tests.RunAll(): (boolean, { string }, number)
	local failures: { string } = {}
	local passedCount = 0

	local function check(name: string, condition: boolean, detail: string?)
		if condition then
			passedCount += 1
		else
			table.insert(failures, string.format("[FAIL] %s: %s", name, detail or "assertion failed"))
		end
	end

	-- 1. Service & config initialization + Task 008 asset presence
	check("CompanionService.Name is CompanionService", CompanionService.Name == "CompanionService")
	check("CompanionConfig.Validate succeeds", CompanionConfig.Validate().Success)
	check("DataStore name unchanged", ProfileConfig.DataStoreName == "RobloxG_TEST_PlayerProfiles_v1")
	check("Three companion slots invariant", GameConfig.DefaultActiveCompanionSlots == 3)
	check("CreatureRegistry populated", CreatureRegistry.Count() >= 20)

	local assetsFolder = ServerStorage:FindFirstChild("Assets")
	local creaturesFolder = if assetsFolder then assetsFolder:FindFirstChild("Creatures") else nil
	local mosslingTemplate = if creaturesFolder then creaturesFolder:FindFirstChild("Mossling") else nil
	check("Mossling template exists in ServerStorage/Assets/Creatures/Mossling", mosslingTemplate ~= nil and mosslingTemplate:IsA("Model"))

	-- Isolated test world container & mock players
	local testContainer = Instance.new("Folder")
	testContainer.Name = "Task009_TestWorld"
	testContainer.Parent = ServerStorage

	local mockPlayerA = { UserId = 9901, Name = "CompTesterA", Parent = game } :: any
	local mockPlayerB = { UserId = 9902, Name = "CompTesterB", Parent = game } :: any
	local profileA = ProfileSchema.CreateDefault(9901, "CompTesterA", 1000)
	local profileB = ProfileSchema.CreateDefault(9902, "CompTesterB", 1000)

	CreatureCollectionService.SetTestProfileResolver(function(p: Player)
		if p == mockPlayerA then
			return profileA
		elseif p == mockPlayerB then
			return profileB
		end
		return nil
	end)

	CompanionService.ResetTestState()
	CompanionService.SetTestWorldParent(testContainer)
	CreatureCollectionService.SetCompanionSlotChangedListener(function(player: Player, slot: number)
		CompanionService.RefreshSlot(player, slot)
	end)

	local okRun, errRun = pcall(function()
		-- Seed creatures
		local okM1, m1 = CreatureCollectionService.AddCreature(mockPlayerA, "Mossling", { Level = 5 })
		local okM2, m2 = CreatureCollectionService.AddCreature(mockPlayerA, "Mossling", { Level = 8 })
		local okM3, m3 = CreatureCollectionService.AddCreature(mockPlayerA, "Mossling", { Level = 12 })
		local okM4, m4 = CreatureCollectionService.AddCreature(mockPlayerA, "Mossling", { Level = 15 })
		local okDew, dew = CreatureCollectionService.AddCreature(mockPlayerA, "Dewdrop", { Level = 4 })
		local okB1, b1 = CreatureCollectionService.AddCreature(mockPlayerB, "Mossling", { Level = 3 })
		check("Seeded mock creatures", okM1 and okM2 and okM3 and okM4 and okDew and okB1)

		-- 3. Unassigned slot cannot spawn
		local emptyOk, _, emptyErr = CompanionService.SpawnSlot(mockPlayerA, 1)
		check("Unassigned slot cannot spawn", not emptyOk and emptyErr == "SLOT_EMPTY")

		-- 4. Unowned creature cannot spawn (corrupted slot test)
		profileA.ActiveCompanionSlots[1] = (b1 :: any).UniqueId
		local unownedOk, _, unownedErr = CompanionService.SpawnSlot(mockPlayerA, 1)
		check("Unowned creature cannot spawn", not unownedOk and unownedErr == "CREATURE_NOT_OWNED")
		profileA.ActiveCompanionSlots[1] = nil

		-- 2 & 8. Valid assignment spawns Mossling via listener
		local assign1Ok = CreatureCollectionService.AssignCompanion(mockPlayerA, (m1 :: any).UniqueId, 1, false)
		check("Assign Mossling to Slot 1 succeeds", assign1Ok and CompanionService.GetSpawnedCount(mockPlayerA) == 1)

		local spawnedA = CompanionService.GetSpawnedCompanions(mockPlayerA)
		local slot1Record = spawnedA[1]
		check("Slot 1 spawned record exists", slot1Record ~= nil and slot1Record.DefinitionId == "Mossling")

		-- 14. Model integrity after cloning & stored template unchanged
		if slot1Record then
			local clonedMeshCount = 0
			local clonedWeldCount = 0
			local allMeshesValid = true
			for _, desc in ipairs(slot1Record.Model:GetDescendants()) do
				if desc:IsA("MeshPart") then
					clonedMeshCount += 1
					if desc.Anchored ~= false or desc.CanCollide ~= false or desc.Massless ~= true then
						allMeshesValid = false
					end
				elseif desc:IsA("WeldConstraint") then
					clonedWeldCount += 1
				end
			end
			check("Cloned Mossling preserves 18 MeshParts", clonedMeshCount == 18)
			check("Cloned Mossling preserves 18 WeldConstraints", clonedWeldCount == 18)
			check("Cloned MeshParts non-colliding & massless", allMeshesValid)
			check("Cloned RootPart anchored & non-colliding", slot1Record.RootPart.Anchored and not slot1Record.RootPart.CanCollide)
			check("Stored template untouched", mosslingTemplate ~= nil and slot1Record.Model ~= mosslingTemplate)
		end

		-- 6. Duplicate spawning prevention
		local dupOk, dupModel = CompanionService.SpawnSlot(mockPlayerA, 1)
		check(
			"Duplicate SpawnSlot reuses existing model",
			dupOk and slot1Record ~= nil and dupModel == slot1Record.Model and CompanionService.GetSpawnedCount(mockPlayerA) == 1
		)

		-- 7. Three-slot support
		CreatureCollectionService.AssignCompanion(mockPlayerA, (m2 :: any).UniqueId, 2, false)
		CreatureCollectionService.AssignCompanion(mockPlayerA, (m3 :: any).UniqueId, 3, false)
		check("Three-slot support spawns 3 companions", CompanionService.GetSpawnedCount(mockPlayerA) == 3)

		-- 10. Replacement cleanup
		local oldModel = CompanionService.GetSpawnedCompanions(mockPlayerA)[1].Model
		CreatureCollectionService.AssignCompanion(mockPlayerA, (m4 :: any).UniqueId, 1, true)
		local newRecord = CompanionService.GetSpawnedCompanions(mockPlayerA)[1]
		check("Replacement destroys old model and spawns new one", oldModel.Parent == nil and newRecord.UniqueId == (m4 :: any).UniqueId)

		-- 9. Unassignment cleanup
		CreatureCollectionService.UnassignCompanion(mockPlayerA, 2)
		check("Unassignment removes model (count = 2)", CompanionService.GetSpawnedCount(mockPlayerA) == 2)

		-- 5. Missing template handling (Dewdrop has no model)
		CreatureCollectionService.AssignCompanion(mockPlayerA, (dew :: any).UniqueId, 2, false)
		check("Missing template skips visual spawn without crashing", CompanionService.GetSpawnedCount(mockPlayerA) == 2)
		check("Missing template preserves assignment in profile", profileA.ActiveCompanionSlots[2] == (dew :: any).UniqueId)

		-- 11. Player respawn handling (no duplicates)
		CompanionService.RepositionPlayerCompanions(mockPlayerA)
		check("Respawn reposition preserves count without duplicates", CompanionService.GetSpawnedCount(mockPlayerA) == 2)

		-- 13. Multiple-player isolation
		CreatureCollectionService.AssignCompanion(mockPlayerB, (b1 :: any).UniqueId, 1, false)
		check("Player B spawns independently", CompanionService.GetSpawnedCount(mockPlayerB) == 1)

		-- 12. Player removal cleanup
		CompanionService.CleanupPlayer(mockPlayerA)
		check("CleanupPlayer removes all models for Player A", CompanionService.GetSpawnedCount(mockPlayerA) == 0)
		check("CleanupPlayer A does not affect Player B", CompanionService.GetSpawnedCount(mockPlayerB) == 1)
	end)

	CompanionService.ResetTestState()
	CreatureCollectionService.SetCompanionSlotChangedListener(nil)
	CreatureCollectionService.SetTestProfileResolver(nil)
	testContainer:Destroy()

	if not okRun then
		table.insert(failures, string.format("[ERROR] Test runner threw: %s", tostring(errRun)))
	end

	print(string.format("[Task009_CompanionServiceTests] Passed: %d, Failed: %d", passedCount, #failures))
	for _, msg in ipairs(failures) do
		warn(msg)
	end

	return #failures == 0, failures, passedCount
end

return Tests
