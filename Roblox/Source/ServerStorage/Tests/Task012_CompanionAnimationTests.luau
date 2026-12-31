--!strict
--[[
	Task012_CompanionAnimationTests.luau
	Unit & integration tests for Task 012 (Creature Companion Animation System).
	Uses isolated cloned models, mock profiles, and a temporary ServerStorage test folder.
	Never modifies real DataStore records or live Workspace.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Utilities = Shared:WaitForChild("Utilities")

local ProfileConfig = require(Config:WaitForChild("ProfileConfig"))
local CompanionAnimationConfig = require(Config:WaitForChild("CompanionAnimationConfig"))
local CompanionRigUtil = require(Utilities:WaitForChild("CompanionRigUtil"))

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

	-- 1. Config & invariants
	check("CompanionAnimationConfig.Validate succeeds", CompanionAnimationConfig.Validate().Success)
	check("DataStore name unchanged", ProfileConfig.DataStoreName == "RobloxG_TEST_PlayerProfiles_v1")

	-- 2. Creature-specific profiles & fallback
	local mossProfile = CompanionAnimationConfig.GetProfile("Mossling")
	local dewProfile = CompanionAnimationConfig.GetProfile("Dewdrop")
	local cinProfile = CompanionAnimationConfig.GetProfile("Cindervix")
	local unknownProfile = CompanionAnimationConfig.GetProfile("FutureCreature_999")
	check("Mossling profile is Organic", mossProfile.Style == "Organic")
	check("Dewdrop profile is Bouncy", dewProfile.Style == "Bouncy")
	check("Cindervix profile is Agile", cinProfile.Style == "Agile")
	check("Missing animation config falls back to DefaultProfile", unknownProfile == CompanionAnimationConfig.DefaultProfile)

	-- Isolated test container & mock players
	local testContainer = Instance.new("Folder")
	testContainer.Name = "Task012_AnimTestWorld"
	testContainer.Parent = ServerStorage

	local mockPlayerA = { UserId = 9911, Name = "AnimTesterA", Parent = game, Character = nil } :: any
	local mockPlayerB = { UserId = 9912, Name = "AnimTesterB", Parent = game, Character = nil } :: any
	local profileA = ProfileSchema.CreateDefault(9911, "AnimTesterA", 1000)
	local profileB = ProfileSchema.CreateDefault(9912, "AnimTesterB", 1000)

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
		-- 3. Supported companion models are recognized & rigged with Motor6D
		local assetsFolder = ServerStorage:FindFirstChild("Assets")
		local creaturesFolder = if assetsFolder then assetsFolder:FindFirstChild("Creatures") else nil
		check("ServerStorage/Assets/Creatures exists", creaturesFolder ~= nil)

		local _, mInst = CreatureCollectionService.AddCreature(mockPlayerA, "Mossling", { Level = 4 })
		local _, dInst = CreatureCollectionService.AddCreature(mockPlayerA, "Dewdrop", { Level = 6 })
		local _, cInst = CreatureCollectionService.AddCreature(mockPlayerA, "Cindervix", { Level = 9 })
		local _, bInst = CreatureCollectionService.AddCreature(mockPlayerB, "Mossling", { Level = 2 })

		CreatureCollectionService.AssignCompanion(mockPlayerA, (mInst :: any).UniqueId, 1, false)
		CreatureCollectionService.AssignCompanion(mockPlayerA, (dInst :: any).UniqueId, 2, false)
		CreatureCollectionService.AssignCompanion(mockPlayerA, (cInst :: any).UniqueId, 3, false)
		CreatureCollectionService.AssignCompanion(mockPlayerB, (bInst :: any).UniqueId, 1, false)

		local spawnedA = CompanionService.GetSpawnedCompanions(mockPlayerA)
		check("All 3 supported companions spawned for Player A", CompanionService.GetSpawnedCount(mockPlayerA) == 3)

		local mossModel = spawnedA[1].Model
		local dewModel = spawnedA[2].Model
		local cinModel = spawnedA[3].Model
		check("Spawned models carry DefinitionId attribute", mossModel:GetAttribute("DefinitionId") == "Mossling")

		local mossRig = CompanionRigUtil.SetupRig(mossModel)
		local dewRig = CompanionRigUtil.SetupRig(dewModel)
		local cinRig = CompanionRigUtil.SetupRig(cinModel)
		check("Mossling rig sets up Motor6D joints", mossRig ~= nil and #mossRig.Joints == 18)
		check("Dewdrop rig sets up Motor6D joints", dewRig ~= nil and #dewRig.Joints > 0)
		check("Cindervix rig sets up Motor6D joints", cinRig ~= nil and #cinRig.Joints > 0)

		-- Verify WeldConstraints were replaced by Motor6Ds on the animated clone
		if mossRig then
			local remainingWelds = 0
			for _, desc in ipairs(mossModel:GetDescendants()) do
				if desc:IsA("WeldConstraint") then
					remainingWelds += 1
				end
			end
			check("Rig setup replaces WeldConstraints with Motor6Ds", remainingWelds == 0)

			-- 4. Idle state works
			CompanionRigUtil.UpdateRig(mossRig, 0.05, 0)
			check("Idle state active at 0 speed", mossRig.State == "Idle")
			local idleHasTransform = false
			for _, j in ipairs(mossRig.Joints) do
				if j.Motor.Transform ~= CFrame.new() then
					idleHasTransform = true
					break
				end
			end
			check("Idle update applies non-identity Motor6D Transform", idleHasTransform)

			-- 5. Walking state & smooth transition
			for _ = 1, 20 do
				CompanionRigUtil.UpdateRig(mossRig, 0.05, 6.0)
			end
			check("Walk state active at follow speed 6.0", mossRig.State == "Walk" and mossRig.WalkWeight > 0.5)

			-- 6. Running state & smooth transition
			for _ = 1, 25 do
				CompanionRigUtil.UpdateRig(mossRig, 0.05, 20.0)
			end
			check("Run state active at fast speed 20.0", mossRig.State == "Run" and mossRig.RunWeight > 0.5)

			-- Transition back to Idle
			for _ = 1, 35 do
				CompanionRigUtil.UpdateRig(mossRig, 0.05, 0)
			end
			check("Transitions smoothly back to Idle", mossRig.State == "Idle" and mossRig.RunWeight < 0.1)

			-- 7. Invalid / missing joints handled safely
			mossRig.Joints[1].Motor.Parent = nil
			local okMissingJoint = pcall(function()
				CompanionRigUtil.UpdateRig(mossRig, 0.05, 4.0)
			end)
			check("Missing/destroyed joint handled safely without error", okMissingJoint)
		end

		-- 8. Invalid model without RootPart handled safely
		local badModel = Instance.new("Model")
		badModel.Name = "BrokenModel"
		badModel.Parent = testContainer
		check("Model without RootPart returns nil rig safely", CompanionRigUtil.SetupRig(badModel) == nil)

		-- 9. Destroyed companion & player cleanup isolation
		CompanionService.CleanupPlayer(mockPlayerA)
		check("Player A cleanup destroys animated models", CompanionService.GetSpawnedCount(mockPlayerA) == 0 and mossModel.Parent == nil)
		check("Player A cleanup leaves Player B companion intact", CompanionService.GetSpawnedCount(mockPlayerB) == 1)
		if mossRig then
			local okDestroyed = pcall(function()
				CompanionRigUtil.UpdateRig(mossRig, 0.05, 5.0)
			end)
			check("Updating destroyed rig is a safe no-op", okDestroyed)
		end

		-- 10. Existing restoration still works
		CompanionService.RestorePlayerCompanions(mockPlayerB)
		check("Player B restoration preserves 1 companion", CompanionService.GetSpawnedCount(mockPlayerB) == 1)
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
	if testContainer.Parent then
		testContainer:Destroy()
	end

	if not okRun then
		table.insert(failures, string.format("[ERROR] Test runner threw: %s", tostring(errRun)))
	end

	print(string.format("[Task012_CompanionAnimationTests] Passed: %d, Failed: %d", passedCount, #failures))
	for _, msg in ipairs(failures) do
		warn(msg)
	end

	return #failures == 0, failures, passedCount
end

return Tests
