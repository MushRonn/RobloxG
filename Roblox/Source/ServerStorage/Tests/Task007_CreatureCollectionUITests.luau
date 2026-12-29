--!strict
--[[
	Task007_CreatureCollectionUITests.luau
	Unit & network integration tests for Task 007 (Creature Collection UI & Companion Management).
	Uses isolated in-memory mock profiles; never reads or modifies real DataStore records.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local CreatureData = Shared:WaitForChild("CreatureData")
local Network = Shared:WaitForChild("Network")
local Utilities = Shared:WaitForChild("Utilities")

local ProfileConfig = require(Config:WaitForChild("ProfileConfig"))
local CreatureRegistry = require(CreatureData:WaitForChild("CreatureRegistry"))
local RemoteNames = require(Network:WaitForChild("RemoteNames"))
local CollectionQueryUtil = require(Utilities:WaitForChild("CollectionQueryUtil"))

local DataFolder = ServerScriptService:WaitForChild("Data")
local ServicesFolder = ServerScriptService:WaitForChild("Services")

local ProfileSchema = require(DataFolder:WaitForChild("ProfileSchema"))
local CreatureCollectionService = require(ServicesFolder:WaitForChild("CreatureCollectionService"))
local CollectionNetworkService = require(ServicesFolder:WaitForChild("CollectionNetworkService"))
local RollService = require(ServicesFolder:WaitForChild("RollService"))
local RollNetworkService = require(ServicesFolder:WaitForChild("RollNetworkService"))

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

	-- 1. RemoteNames & ProfileConfig invariants
	check("RemoteNames.CollectionRequest defined", RemoteNames.CollectionRequest == "CollectionRequest")
	check("RemoteNames.CollectionSync defined", RemoteNames.CollectionSync == "CollectionSync")
	check("RemoteNames.CompanionActionRequest defined", RemoteNames.CompanionActionRequest == "CompanionActionRequest")
	check("RemoteNames.CompanionActionResult defined", RemoteNames.CompanionActionResult == "CompanionActionResult")
	check("DataStore name unchanged", ProfileConfig.DataStoreName == "RobloxG_TEST_PlayerProfiles_v1")

	local mockPlayer = { UserId = 8001, Name = "CollectionTester" } :: any
	local otherPlayer = { UserId = 8002, Name = "OtherTester" } :: any
	local unauthorizedPlayer = { UserId = 8003, Name = "NoSessionTester" } :: any

	local mockProfile = ProfileSchema.CreateDefault(8001, "CollectionTester", 1000)
	local otherProfile = ProfileSchema.CreateDefault(8002, "OtherTester", 1000)

	local resolver = function(p: Player)
		if p == mockPlayer then
			return mockProfile
		elseif p == otherPlayer then
			return otherProfile
		end
		return nil
	end

	CreatureCollectionService.SetTestProfileResolver(resolver)
	RollService.SetTestProfileResolver(resolver)
	RollService.SetTestRandomProvider({
		NextRarity01 = function()
			return 0.0
		end,
		NextCreature01 = function()
			return 0.0
		end,
	})
	CollectionNetworkService.ResetTestRequestState(nil)
	RollService.ResetTestRequestState(nil)

	local okRun, errRun = pcall(function()
		-- 2. Unauthorized / inactive session requests
		local unauthSnap = CollectionNetworkService.HandleCollectionRequest(unauthorizedPlayer)
		check("Rejects unauthorized collection request", not unauthSnap.Success and unauthSnap.ErrorCode == "SESSION_INACTIVE")

		local unauthAssign = CollectionNetworkService.HandleCompanionAction(unauthorizedPlayer, {
			Action = "Assign",
			UniqueId = "fake-id",
			Slot = 1,
			RequestId = "unauth-1",
		})
		check("Rejects unauthorized companion action", not unauthAssign.Success and unauthAssign.ErrorCode == "SESSION_INACTIVE")

		-- 3. Empty collection retrieval
		local emptySnap = CollectionNetworkService.HandleCollectionRequest(mockPlayer)
		check("Empty collection retrieval succeeds", emptySnap.Success and #emptySnap.Creatures == 0)

		-- 4. Seed creatures for collection, details, sorting, filtering, search, and companion tests
		local ok1, c1 = CreatureCollectionService.AddCreature(mockPlayer, "Mossling", { Level = 5, Experience = 120 })
		local ok2, c2 = CreatureCollectionService.AddCreature(mockPlayer, "Cindervix", { Level = 18, Experience = 450 })
		local ok3, c3 = CreatureCollectionService.AddCreature(mockPlayer, "Tiderune", { Level = 12, Experience = 300 })
		local ok4, c4 = CreatureCollectionService.AddCreature(mockPlayer, "Astravion", { Level = 30, Experience = 900 })
		local okOther, cOther = CreatureCollectionService.AddCreature(otherPlayer, "Mossling", { Level = 1, Experience = 0 })
		check("Seeded test creatures", ok1 and ok2 and ok3 and ok4 and okOther and c1 ~= nil and c2 ~= nil and c3 ~= nil and c4 ~= nil and cOther ~= nil)

		-- 5. Collection retrieval & creature details
		local snap = CollectionNetworkService.HandleCollectionRequest(mockPlayer)
		check("Collection retrieval returns 4 owned creatures", snap.Success and #snap.Creatures == 4)

		local entries = CollectionQueryUtil.BuildEntries(snap.Creatures, snap.ActiveCompanionSlots)
		check("BuildEntries resolves all 4 definitions", #entries == 4)

		local firstEntry = entries[1]
		if firstEntry then
			local stats = firstEntry.Definition.BaseStats
			check(
				"Creature details include all 6 stats, description, and exp",
				type(stats.HP) == "number"
					and type(stats.Attack) == "number"
					and type(stats.Defense) == "number"
					and type(stats.SpecialAttack) == "number"
					and type(stats.SpecialDefense) == "number"
					and type(stats.Speed) == "number"
					and type(firstEntry.Definition.Description) == "string"
					and firstEntry.Definition.Description ~= ""
					and type(firstEntry.Instance.Experience) == "number"
			)
		end

		-- 6. Sorting (Rarity, Level, Name, Type, Role)
		local byLevelDesc = CollectionQueryUtil.SortEntries(entries, "Level", false)
		check("Sort by Level descending puts Lv.30 first", byLevelDesc[1].Instance.Level == 30 and byLevelDesc[4].Instance.Level == 5)

		local byLevelAsc = CollectionQueryUtil.SortEntries(entries, "Level", true)
		check("Sort by Level ascending puts Lv.5 first", byLevelAsc[1].Instance.Level == 5)

		local byNameAsc = CollectionQueryUtil.SortEntries(entries, "Name", true)
		check("Sort by Name ascending orders alphabetically", byNameAsc[1].Definition.DisplayName <= byNameAsc[2].Definition.DisplayName)

		local byRarityDesc = CollectionQueryUtil.SortEntries(entries, "Rarity", false)
		check("Sort by Rarity returns all entries", #byRarityDesc == 4)

		local byTypeAsc = CollectionQueryUtil.SortEntries(entries, "Type", true)
		check("Sort by Type returns all entries", #byTypeAsc == 4)

		local byRoleAsc = CollectionQueryUtil.SortEntries(entries, "Role", true)
		check("Sort by Role returns all entries", #byRoleAsc == 4)

		-- 7. Name search & filtering (Rarity, Type, Role)
		local searchRes = CollectionQueryUtil.FilterEntries(entries, { SearchText = "moss" })
		check("Name search 'moss' finds Mossling", #searchRes == 1 and searchRes[1].Definition.Id == "Mossling")

		local mossDef = CreatureRegistry.GetById("Mossling")
		if mossDef then
			local rarityRes = CollectionQueryUtil.FilterEntries(entries, { Rarity = mossDef.Rarity })
			check("Filter by Rarity includes Mossling", #rarityRes >= 1)

			local typeRes = CollectionQueryUtil.FilterEntries(entries, { ElementType = mossDef.PrimaryType })
			check("Filter by ElementType includes Mossling", #typeRes >= 1)

			local roleRes = CollectionQueryUtil.FilterEntries(entries, { Role = mossDef.Role })
			check("Filter by Role includes Mossling", #roleRes >= 1)
		end

		-- 8. Invalid RemoteEvent payloads
		local nilPayload = CollectionNetworkService.HandleCompanionAction(mockPlayer, nil)
		check("Rejects nil CompanionAction payload", not nilPayload.Success and nilPayload.ErrorCode == "INVALID_REQUEST")

		local badAction = CollectionNetworkService.HandleCompanionAction(mockPlayer, { Action = "DeleteAll", Slot = 1, RequestId = "bad-1" })
		check("Rejects invalid Action", not badAction.Success and badAction.ErrorCode == "INVALID_ACTION")

		local badSlot0 = CollectionNetworkService.HandleCompanionAction(mockPlayer, { Action = "Assign", UniqueId = (c1 :: any).UniqueId, Slot = 0, RequestId = "bad-2" })
		check("Rejects Slot 0", not badSlot0.Success and badSlot0.ErrorCode == "INVALID_SLOT")

		local badSlot4 = CollectionNetworkService.HandleCompanionAction(mockPlayer, { Action = "Assign", UniqueId = (c1 :: any).UniqueId, Slot = 4, RequestId = "bad-3" })
		check("Rejects Slot 4 (3-slot limit)", not badSlot4.Success and badSlot4.ErrorCode == "INVALID_SLOT")

		local emptyReqId = CollectionNetworkService.HandleCompanionAction(mockPlayer, { Action = "Assign", UniqueId = (c1 :: any).UniqueId, Slot = 1, RequestId = "" })
		check("Rejects empty RequestId", not emptyReqId.Success and emptyReqId.ErrorCode == "INVALID_REQUEST")

		-- 9. Unauthorized creature ownership check (cannot assign another player's creature)
		local stealAttempt = CollectionNetworkService.HandleCompanionAction(mockPlayer, {
			Action = "Assign",
			UniqueId = (cOther :: any).UniqueId,
			Slot = 1,
			RequestId = "steal-1",
		})
		check("Rejects assigning unowned creature", not stealAttempt.Success and stealAttempt.ErrorCode == "CREATURE_NOT_OWNED")

		-- 10. Valid companion assignments, duplicate prevention, slot occupied, persistence, and unassignment
		local assign1 = CollectionNetworkService.HandleCompanionAction(mockPlayer, {
			Action = "Assign",
			UniqueId = (c1 :: any).UniqueId,
			Slot = 1,
			RequestId = "assign-1",
		})
		check("Assigns creature 1 to Slot 1", assign1.Success and assign1.ActiveCompanionSlots[1] == (c1 :: any).UniqueId)

		-- Duplicate RequestId rejection
		local dupReq = CollectionNetworkService.HandleCompanionAction(mockPlayer, {
			Action = "Assign",
			UniqueId = (c1 :: any).UniqueId,
			Slot = 1,
			RequestId = "assign-1",
		})
		check("Rejects duplicate RequestId", not dupReq.Success and dupReq.ErrorCode == "DUPLICATE_REQUEST")

		-- Duplicate creature across slots
		local dupCreature = CollectionNetworkService.HandleCompanionAction(mockPlayer, {
			Action = "Assign",
			UniqueId = (c1 :: any).UniqueId,
			Slot = 2,
			RequestId = "assign-dup-creature",
		})
		check("Rejects duplicate creature in Slot 2", not dupCreature.Success and dupCreature.ErrorCode == "CREATURE_ALREADY_ASSIGNED")

		-- Occupied slot without ReplaceOccupied
		local occAttempt = CollectionNetworkService.HandleCompanionAction(mockPlayer, {
			Action = "Assign",
			UniqueId = (c2 :: any).UniqueId,
			Slot = 1,
			ReplaceOccupied = false,
			RequestId = "assign-occ",
		})
		check("Rejects overwriting occupied slot when ReplaceOccupied=false", not occAttempt.Success and occAttempt.ErrorCode == "SLOT_OCCUPIED")

		-- Fill remaining slots (3-slot limit)
		local assign2 = CollectionNetworkService.HandleCompanionAction(mockPlayer, {
			Action = "Assign",
			UniqueId = (c2 :: any).UniqueId,
			Slot = 2,
			RequestId = "assign-2",
		})
		local assign3 = CollectionNetworkService.HandleCompanionAction(mockPlayer, {
			Action = "Assign",
			UniqueId = (c3 :: any).UniqueId,
			Slot = 3,
			RequestId = "assign-3",
		})
		check("Assigns Slot 2 and Slot 3", assign2.Success and assign3.Success)

		-- Verify assignment persistence in profile & snapshot
		check(
			"Assignments persist in profile.ActiveCompanionSlots",
			mockProfile.ActiveCompanionSlots[1] == (c1 :: any).UniqueId
				and mockProfile.ActiveCompanionSlots[2] == (c2 :: any).UniqueId
				and mockProfile.ActiveCompanionSlots[3] == (c3 :: any).UniqueId
		)

		-- Filter by Companions vs Unassigned
		CollectionNetworkService.ResetTestRequestState(mockPlayer.UserId)
		local snapAfterAssign = CollectionNetworkService.HandleCollectionRequest(mockPlayer)
		local entriesAfterAssign = CollectionQueryUtil.BuildEntries(snapAfterAssign.Creatures, snapAfterAssign.ActiveCompanionSlots)
		local onlyCompanions = CollectionQueryUtil.FilterEntries(entriesAfterAssign, { CompanionFilter = "Companions" })
		local onlyUnassigned = CollectionQueryUtil.FilterEntries(entriesAfterAssign, { CompanionFilter = "Unassigned" })
		check("Companion filter returns 3 assigned creatures", #onlyCompanions == 3)
		check("Unassigned filter returns 1 unassigned creature", #onlyUnassigned == 1 and onlyUnassigned[1].Instance.UniqueId == (c4 :: any).UniqueId)

		-- Assigned creature cannot be removed via CreatureCollectionService
		local removeAssignedOk, removeAssignedErr = CreatureCollectionService.RemoveCreature(mockPlayer, (c1 :: any).UniqueId)
		check("Assigned companion cannot be removed", not removeAssignedOk and removeAssignedErr == "CREATURE_ASSIGNED_AS_COMPANION")

		-- Unassign Slot 2
		local unassign2 = CollectionNetworkService.HandleCompanionAction(mockPlayer, {
			Action = "Unassign",
			Slot = 2,
			RequestId = "unassign-2",
		})
		check("Unassigns Slot 2", unassign2.Success and unassign2.ActiveCompanionSlots[2] == nil and mockProfile.ActiveCompanionSlots[2] == nil)

		-- 11. Collection refresh after rolling
		local rollRes = RollNetworkService.HandleRollRequest(mockPlayer, {
			RollMode = "Free",
			RequestId = "coll-roll-1",
		})
		check("Free roll succeeds", rollRes.Success and type(rollRes.UniqueId) == "string")

		local snapAfterRoll = CollectionNetworkService.HandleCollectionRequest(mockPlayer)
		check("Collection refresh after roll includes new creature (count = 5)", snapAfterRoll.Success and #snapAfterRoll.Creatures == 5)

		local foundRolled = false
		for _, item in ipairs(snapAfterRoll.Creatures) do
			if item.UniqueId == rollRes.UniqueId then
				foundRolled = true
				break
			end
		end
		check("Newly rolled UniqueId present in refreshed collection", foundRolled)
	end)

	CreatureCollectionService.SetTestProfileResolver(nil)
	RollService.SetTestProfileResolver(nil)
	RollService.SetTestRandomProvider(nil)
	RollService.ResetTestRequestState(nil)
	CollectionNetworkService.ResetTestRequestState(nil)

	if not okRun then
		table.insert(failures, string.format("[ERROR] Test runner threw: %s", tostring(errRun)))
	end

	print(string.format("[Task007_CreatureCollectionUITests] Passed: %d, Failed: %d", passedCount, #failures))
	for _, msg in ipairs(failures) do
		warn(msg)
	end

	return #failures == 0, failures, passedCount
end

return Tests
