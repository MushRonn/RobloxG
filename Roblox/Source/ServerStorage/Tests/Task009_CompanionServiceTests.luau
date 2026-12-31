--!strict
--[[
	Task009_CompanionServiceTests.luau
	Unit & integration test suite for Task 009 (Companion Spawning & Following).
	Uses isolated mock profiles, mock character rigs, and a temporary test folder;
	never mutates real DataStore records or live Workspace.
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

local function createMockCharacter(parent: Instance, position: Vector3): (Model, Part)
	local charModel = Instance.new("Model")
	charModel.Name = "MockCharacter"

	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Size = Vector3.new(2, 2, 1)
	hrp.Anchored = true
	hrp.CFrame = CFrame.new(position)
	hrp.Parent = charModel

	charModel.PrimaryPart = hrp
	charModel.Parent = parent
	return charModel, hrp
end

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
	local dewTemplate = if creaturesFolder then creaturesFolder:FindFirstChild("Dewdrop") else nil
	check("Dewdrop template exists in ServerStorage/Assets/Creatures/Dewdrop", dewTemplate ~= nil and dewTemplate:IsA("Model"))
	local cinTemplate = if creaturesFolder then creaturesFolder:FindFirstChild("Cindervix") else nil
	check("Cindervix template exists in ServerStorage/Assets/Creatures/Cindervix", cinTemplate ~= nil and cinTemplate:IsA("Model"))

	-- Isolated test world container & mock players
	local testContainer = Instance.new("Folder")
	testContainer.Name = "Task009_TestWorld"
	testContainer.Parent = ServerStorage

	local charAddedEventA = Instance.new("BindableEvent")
	local mockPlayerA = {
		UserId = 9901,
		Name = "CompTesterA",
		Parent = game,
		Character = nil,
		CharacterAdded = charAddedEventA.Event,
	} :: any
	local mockPlayerB = { UserId = 9902, Name = "CompTesterB", Parent = game, Character = nil } :: any
	local profileA = ProfileSchema.CreateDefault(9901, "CompTesterA", 1000)
	local profileB = ProfileSchema.CreateDefault(9902, "CompTesterB", 1000)

	local prevProfileResolver = CreatureCollectionService.GetTestProfileResolver()
	local prevSlotListener = CreatureCollectionService.GetCompanionSlotChangedListener()

	CreatureCollectionService.SetTestProfileResolver(function(p: Player)
		if p == mockPlayerA then
			return profileA
		elseif p == mockPlayerB then
			return profileB
		end
		if prevProfileResolver then
			return prevProfileResolver(p)
		end
		return nil
	end)

	CompanionService.ResetTestState()
	CompanionService.SetTestWorldParent(testContainer)
	CreatureCollectionService.SetCompanionSlotChangedListener(function(player: Player, slot: number, uniqueId: string?)
		if typeof(player) ~= "Instance" then
			CompanionService.RefreshSlot(player, slot)
		elseif prevSlotListener then
			prevSlotListener(player, slot, uniqueId)
		end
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

		-- Unassigned slot cannot spawn
		local emptyOk, emptyModel, emptyErr = CompanionService.SpawnSlot(mockPlayerA, 1)
		check("Unassigned slot cannot spawn", not emptyOk and emptyModel == nil and emptyErr == "SLOT_EMPTY")

		-- Corrupted/unowned slot: CreatureCollectionService.GetActiveCompanionSlots() intentionally filters
		-- out unowned creature IDs, so CompanionService.SpawnSlot() sees an empty slot and returns SLOT_EMPTY.
		profileA.ActiveCompanionSlots[1] = (b1 :: any).UniqueId
		local unownedOk, unownedModel, unownedErr = CompanionService.SpawnSlot(mockPlayerA, 1)
		check(
			"Unowned/corrupted slot filtered by collection service returns SLOT_EMPTY",
			not unownedOk and unownedModel == nil and unownedErr == "SLOT_EMPTY"
		)
		profileA.ActiveCompanionSlots[1] = nil

		-- Missing character handling without errors
		local assignNoCharOk = CreatureCollectionService.AssignCompanion(mockPlayerA, (m1 :: any).UniqueId, 1, false)
		check("Assign Mossling without Character succeeds safely", assignNoCharOk and CompanionService.GetSpawnedCount(mockPlayerA) == 1)
		CompanionService.RepositionPlayerCompanions(mockPlayerA)
		CompanionService.StepFollowForTest(0.05)
		check("Missing character reposition and follow step do not error", CompanionService.GetSpawnedCount(mockPlayerA) == 1)

		-- Model integrity after cloning & stored template unchanged
		local spawnedA = CompanionService.GetSpawnedCompanions(mockPlayerA)
		local slot1Record = spawnedA[1]
		check("Slot 1 spawned record exists", slot1Record ~= nil and slot1Record.DefinitionId == "Mossling")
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

		-- Duplicate spawning prevention
		local dupOk, dupModel = CompanionService.SpawnSlot(mockPlayerA, 1)
		check(
			"Duplicate SpawnSlot reuses existing model",
			dupOk and slot1Record ~= nil and dupModel == slot1Record.Model and CompanionService.GetSpawnedCount(mockPlayerA) == 1
		)

		-- Attach mock Character with HumanoidRootPart and test 3-slot formation positioning
		local charA, hrpA = createMockCharacter(testContainer, Vector3.new(10, 5, 10))
		mockPlayerA.Character = charA
		CreatureCollectionService.AssignCompanion(mockPlayerA, (m2 :: any).UniqueId, 2, false)
		CreatureCollectionService.AssignCompanion(mockPlayerA, (m3 :: any).UniqueId, 3, false)
		CompanionService.RepositionPlayerCompanions(mockPlayerA)
		check("Three-slot support spawns 3 companions", CompanionService.GetSpawnedCount(mockPlayerA) == 3)

		local all3 = CompanionService.GetSpawnedCompanions(mockPlayerA)
		local p1 = all3[1].Model:GetPivot().Position
		local p2 = all3[2].Model:GetPivot().Position
		local p3 = all3[3].Model:GetPivot().Position
		local dist12 = (p1 - p2).Magnitude
		local dist23 = (p2 - p3).Magnitude
		local dist13 = (p1 - p3).Magnitude
		check(
			"Three companions occupy distinct non-overlapping formation positions",
			dist12 >= 2.0 and dist23 >= 2.0 and dist13 >= 2.0
		)
		check(
			"Companion Slot 1 positioned behind HumanoidRootPart at expected FollowDistance",
			math.abs((p1 - hrpA.Position).Z - CompanionConfig.SlotOffsets[1].Z) < 0.5
		)

		-- Following movement test (move HumanoidRootPart and step follow loop)
		local beforeFollowPos = all3[1].Model:GetPivot().Position
		hrpA.CFrame = CFrame.new(Vector3.new(10, 5, 0)) -- moved 10 studs forward (-Z)
		CompanionService.StepFollowForTest(0.05)
		local afterFollowPos = all3[1].Model:GetPivot().Position
		local movedDist = (afterFollowPos - beforeFollowPos).Magnitude
		check(
			"Follow loop moves companion toward player within speed clamp",
			movedDist > 0.05 and movedDist <= (CompanionConfig.MovementSpeed * 0.05 + 0.25)
		)

		-- Steady-state walking visibility check for Slot 2 (Dewdrop / side-rear slot)
		for stepIdx = 1, 10 do
			hrpA.CFrame = CFrame.new(Vector3.new(10, 5, -stepIdx * 0.8)) -- 16 studs/sec walk
			CompanionService.StepFollowForTest(0.05)
		end
		local slot2AfterWalk = all3[2].Model:GetPivot().Position
		check(
			"Slot 2 remains within visible camera range while walking forward",
			(slot2AfterWalk - hrpA.Position).Magnitude <= 6.5
		)

		-- Respawn repositioning test (distant respawn location without duplicates)
		hrpA.CFrame = CFrame.new(Vector3.new(120, 12, -80))
		CompanionService.RepositionPlayerCompanions(mockPlayerA)
		local respawnPos = all3[1].Model:GetPivot().Position
		check(
			"Respawn reposition moves companion near new character root without duplicates",
			(respawnPos - hrpA.Position).Magnitude < 10.0 and CompanionService.GetSpawnedCount(mockPlayerA) == 3
		)

		-- Character Model exists but has no HumanoidRootPart and no PrimaryPart
		local emptyChar = Instance.new("Model")
		emptyChar.Name = "EmptyCharacter"
		emptyChar.Parent = testContainer
		mockPlayerA.Character = emptyChar
		local posBeforeEmptyChar = all3[1].Model:GetPivot().Position
		CompanionService.RepositionPlayerCompanions(mockPlayerA)
		CompanionService.StepFollowForTest(0.05)
		local posAfterEmptyChar = all3[1].Model:GetPivot().Position
		check(
			"Character without HumanoidRootPart or PrimaryPart causes no errors or unwanted movement",
			(posAfterEmptyChar - posBeforeEmptyChar).Magnitude < 0.001 and CompanionService.GetSpawnedCount(mockPlayerA) == 3
		)

		-- Genuine CharacterAdded lifecycle test (automatic reposition without direct RepositionPlayerCompanions call)
		CompanionService.AttachCharacterLifecycleForTest(mockPlayerA)
		local newChar, newHrp = createMockCharacter(testContainer, Vector3.new(-60, 8, 95))
		mockPlayerA.Character = newChar
		charAddedEventA:Fire(newChar)
		task.wait(0.05)
		local autoRespawnPos = all3[1].Model:GetPivot().Position
		check(
			"CharacterAdded lifecycle automatically repositions existing companions",
			(autoRespawnPos - newHrp.Position).Magnitude < 10.0 and CompanionService.GetSpawnedCount(mockPlayerA) == 3
		)

		-- Replacement cleanup
		local oldModel = CompanionService.GetSpawnedCompanions(mockPlayerA)[1].Model
		CreatureCollectionService.AssignCompanion(mockPlayerA, (m4 :: any).UniqueId, 1, true)
		local newRecord = CompanionService.GetSpawnedCompanions(mockPlayerA)[1]
		check("Replacement destroys old model and spawns new one", oldModel.Parent == nil and newRecord.UniqueId == (m4 :: any).UniqueId)

		-- Unassignment cleanup
		CreatureCollectionService.UnassignCompanion(mockPlayerA, 2)
		check("Unassignment removes model (count = 2)", CompanionService.GetSpawnedCount(mockPlayerA) == 2)

		-- Dewdrop template now exists - successful spawn
		CreatureCollectionService.AssignCompanion(mockPlayerA, (dew :: any).UniqueId, 2, false)
		local dewRecord = CompanionService.GetSpawnedCompanions(mockPlayerA)[2]
		check("Dewdrop spawns successfully with model", dewRecord ~= nil and dewRecord.DefinitionId == "Dewdrop")
		check("Dewdrop record has correct UniqueId", dewRecord ~= nil and dewRecord.UniqueId == (dew :: any).UniqueId)
		check("Dewdrop spawned model has RootPart", dewRecord ~= nil and dewRecord.RootPart ~= nil and dewRecord.RootPart:IsA("BasePart"))
		check("Dewdrop RootPart is anchored & non-colliding", dewRecord ~= nil and dewRecord.RootPart.Anchored and not dewRecord.RootPart.CanCollide)
		check("Dewdrop model PrimaryPart is RootPart", dewRecord ~= nil and dewRecord.Model.PrimaryPart == dewRecord.RootPart)
		local dewVisualCount = 0
		local dewWeldCount = 0
		local dewPartsValid = true
		if dewRecord and dewRecord.Model then
			for _, desc in ipairs(dewRecord.Model:GetDescendants()) do
				if desc:IsA("BasePart") and desc ~= dewRecord.RootPart then
					dewVisualCount += 1
					if desc.Anchored ~= false or desc.CanCollide ~= false or desc.Massless ~= true then
						dewPartsValid = false
					end
					local weld = desc:FindFirstChild("Weld_" .. desc.Name)
					if weld and weld:IsA("WeldConstraint") then
						dewWeldCount += 1
					end
				end
			end
		end
		check("Dewdrop has visual parts", dewVisualCount > 0)
		check("Dewdrop visual parts non-colliding & massless", dewPartsValid)
		check("Dewdrop visual parts welded to RootPart", dewWeldCount == dewVisualCount)
		check("Dewdrop assignment preserved in profile", profileA.ActiveCompanionSlots[2] == (dew :: any).UniqueId)
		check("Three companions spawned after Dewdrop added", CompanionService.GetSpawnedCount(mockPlayerA) == 3)

		-- Multiple-player isolation & Player removal cleanup
		CreatureCollectionService.AssignCompanion(mockPlayerB, (b1 :: any).UniqueId, 1, false)
		check("Player B spawns independently", CompanionService.GetSpawnedCount(mockPlayerB) == 1)

		-- Cindervix template now exists - successful spawn (Fire-type ember fox)
		local okCin, cin = CreatureCollectionService.AddCreature(mockPlayerB, "Cindervix", { Level = 7 })
		check("Seeded Cindervix for spawning test", okCin and cin ~= nil)
		CreatureCollectionService.AssignCompanion(mockPlayerB, cin.UniqueId, 2, false)
		local cinRecord = CompanionService.GetSpawnedCompanions(mockPlayerB)[2]
		check("Cindervix spawns successfully with model", cinRecord ~= nil and cinRecord.DefinitionId == "Cindervix")
		check("Cindervix record has correct UniqueId", cinRecord ~= nil and cinRecord.UniqueId == cin.UniqueId)
		check("Cindervix spawned model has RootPart", cinRecord ~= nil and cinRecord.RootPart ~= nil and cinRecord.RootPart:IsA("BasePart"))
		check("Cindervix RootPart is anchored & non-colliding", cinRecord ~= nil and cinRecord.RootPart.Anchored and not cinRecord.RootPart.CanCollide)
		check("Cindervix model PrimaryPart is RootPart", cinRecord ~= nil and cinRecord.Model.PrimaryPart == cinRecord.RootPart)
		local cinVisualCount = 0
		local cinWeldCount = 0
		local cinPartsValid = true
		if cinRecord and cinRecord.Model then
			for _, desc in ipairs(cinRecord.Model:GetDescendants()) do
				if desc:IsA("BasePart") and desc ~= cinRecord.RootPart then
					cinVisualCount += 1
					if desc.Anchored ~= false or desc.CanCollide ~= false or desc.Massless ~= true then
						cinPartsValid = false
					end
					local weld = desc:FindFirstChild("Weld_" .. desc.Name)
					if weld and weld:IsA("WeldConstraint") then
						cinWeldCount += 1
					end
				end
			end
		end
		check("Cindervix has visual parts", cinVisualCount > 0)
		check("Cindervix visual parts non-colliding & massless", cinPartsValid)
		check("Cindervix visual parts welded to RootPart", cinWeldCount == cinVisualCount)
		check("Cindervix assignment preserved in profile", profileB.ActiveCompanionSlots[2] == cin.UniqueId)
		check("Player B now has 2 companions spawned", CompanionService.GetSpawnedCount(mockPlayerB) == 2)

		-- Missing template handling (Pebblin has no model)
		local okPeb, peb = CreatureCollectionService.AddCreature(mockPlayerB, "Pebblin", { Level = 3 })
		check("Seeded Pebblin for missing-template test", okPeb and peb ~= nil)
		CreatureCollectionService.AssignCompanion(mockPlayerB, peb.UniqueId, 3, false)
		local missingOk, missingModel, missingErr = CompanionService.SpawnSlot(mockPlayerB, 3)
		check("Missing template skips visual spawn without crashing", not missingOk and missingModel == nil and missingErr == "MISSING_TEMPLATE")
		check("Missing template preserves assignment in profile", profileB.ActiveCompanionSlots[3] == peb.UniqueId)

		CompanionService.CleanupPlayer(mockPlayerA)
		local activeFolder = testContainer:FindFirstChild(CompanionConfig.RuntimeWorkspaceFolderName)
		local playerAFolder = if activeFolder then activeFolder:FindFirstChild("Player_9901") else nil
		local playerBFolder = if activeFolder then activeFolder:FindFirstChild("Player_9902") else nil
		check("CleanupPlayer removes all models and Player_9901 folder", CompanionService.GetSpawnedCount(mockPlayerA) == 0 and playerAFolder == nil)
		check("CleanupPlayer A leaves Player B folder and companions intact", CompanionService.GetSpawnedCount(mockPlayerB) == 2 and playerBFolder ~= nil)

		-- Isolation guarantees: mock players never trigger production MarkDirty
		check("Mock player does not trigger production MarkDirty", not CreatureCollectionService.ShouldMarkDirtyForPlayer(mockPlayerA))

		-- NEW: Mock players use isolated profiles (test resolver, not production)
		local isoProfA = CreatureCollectionService.GetOwnedCreatures(mockPlayerA)
		check("Mock player A uses isolated test profile", isoProfA ~= nil and next(isoProfA) ~= nil)
		local isoProfB = CreatureCollectionService.GetOwnedCreatures(mockPlayerB)
		check("Mock player B uses isolated test profile", isoProfB ~= nil and next(isoProfB) ~= nil)
		check("Mock profiles are isolated by UserId",
			isoProfA and isoProfB and isoProfA[(m1 :: any).UniqueId] ~= nil and isoProfB[(b1 :: any).UniqueId] ~= nil)

		-- NEW: Without test resolver, mock players get nil (no production profile interception for mocks)
		CreatureCollectionService.SetTestProfileResolver(nil)
		local nilProf = CreatureCollectionService.GetOwnedCreatures(mockPlayerA)
		check("Mock player without resolver returns nil (no production fallback)", nilProf == nil)
		-- Restore resolver for remaining checks
		CreatureCollectionService.SetTestProfileResolver(function(p: Player)
			if p == mockPlayerA then
				return profileA
			elseif p == mockPlayerB then
				return profileB
			end
			return nil
		end)

		-- NEW: Session restoration: RestorePlayerCompanions recreates assigned companions
		-- Player A ActiveCompanionSlots: slot1=m4 (Mossling), slot2=dew (Dewdrop, has template), slot3=m3 (Mossling)
		CompanionService.RestorePlayerCompanions(mockPlayerA)
		local restored = CompanionService.GetSpawnedCompanions(mockPlayerA)
		check("RestorePlayerCompanions spawns Mossling m4 in slot 1",
			restored[1] ~= nil and restored[1].DefinitionId == "Mossling" and restored[1].UniqueId == (m4 :: any).UniqueId)
		check("RestorePlayerCompanions spawns Dewdrop in slot 2",
			restored[2] ~= nil and restored[2].DefinitionId == "Dewdrop" and restored[2].UniqueId == (dew :: any).UniqueId)
		check("RestorePlayerCompanions spawns Mossling m3 in slot 3",
			restored[3] ~= nil and restored[3].DefinitionId == "Mossling" and restored[3].UniqueId == (m3 :: any).UniqueId)
		check("RestorePlayerCompanions spawns exactly 3 models", CompanionService.GetSpawnedCount(mockPlayerA) == 3)
		check("Dewdrop assignment preserved in profile", profileA.ActiveCompanionSlots[2] == (dew :: any).UniqueId)

		-- NEW: ResetTestState clears test-only state, not production state
		CompanionService.ResetTestState()
		check("ResetTestState clears test player A state", CompanionService.GetSpawnedCount(mockPlayerA) == 0)
		check("ResetTestState clears test player B state", CompanionService.GetSpawnedCount(mockPlayerB) == 0)

		-- Re-establish test harness for consistency (cleanup will run after pcall block)
		CompanionService.SetTestWorldParent(testContainer)
		CreatureCollectionService.SetTestProfileResolver(function(p: Player)
			if p == mockPlayerA then
				return profileA
			elseif p == mockPlayerB then
				return profileB
			end
			return nil
		end)
		CreatureCollectionService.SetCompanionSlotChangedListener(function(player: Player, slot: number, uniqueId: string?)
			if typeof(player) ~= "Instance" then
				CompanionService.RefreshSlot(player, slot)
			elseif prevSlotListener then
				prevSlotListener(player, slot, uniqueId)
			end
		end)
	end)

	pcall(function()
		CompanionService.ResetTestState()
	end)
	pcall(function()
		CreatureCollectionService.SetCompanionSlotChangedListener(prevSlotListener)
	end)
	pcall(function()
		CreatureCollectionService.SetTestProfileResolver(prevProfileResolver)
	end)
	pcall(function()
		charAddedEventA:Destroy()
	end)
	if testContainer.Parent then
		testContainer:Destroy()
	end

	check("Test cleanup restores previous profile resolver", CreatureCollectionService.GetTestProfileResolver() == prevProfileResolver)
	check("Test cleanup restores previous slot-changed listener", CreatureCollectionService.GetCompanionSlotChangedListener() == prevSlotListener)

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
