--!strict
--[[
	Task004_CreatureCollectionTests.luau
	Unit test suite for Task 004 (Creature Ownership, Collection & Companion Management).
	Uses isolated in-memory mock profiles via CreatureCollectionService.SetTestProfileResolver().
	Never reads or modifies real DataStore records.
]]

local ServerScriptService = game:GetService("ServerScriptService")

local DataFolder = ServerScriptService:WaitForChild("Data")
local ServicesFolder = ServerScriptService:WaitForChild("Services")

local ProfileSchema = require(DataFolder:WaitForChild("ProfileSchema"))
local CreatureCollectionService = require(ServicesFolder:WaitForChild("CreatureCollectionService"))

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

	local mockPlayer = { UserId = 9001, Name = "MockCollector" } :: any
	local inactivePlayer = { UserId = 9002, Name = "InactiveCollector" } :: any
	local mockProfile = ProfileSchema.CreateDefault(9001, "MockCollector", 1000)

	-- 1. Service initialization & inactive session rejection (before resolver attached)
	check("Service Name is CreatureCollectionService", CreatureCollectionService.Name == "CreatureCollectionService")
	local noSessOk, _, noSessErr = CreatureCollectionService.AddCreature(inactivePlayer, "Mossling")
	check("Rejects AddCreature on inactive session", not noSessOk and noSessErr == "SESSION_INACTIVE")
	check("GetOwnedCreatures nil on inactive session", CreatureCollectionService.GetOwnedCreatures(inactivePlayer) == nil)
	check("GetCreatureCount 0 on inactive session", CreatureCollectionService.GetCreatureCount(inactivePlayer) == 0)

	CreatureCollectionService.SetTestProfileResolver(function(player)
		if player == mockPlayer then
			return mockProfile
		end
		return nil
	end)

	local ok, runErr = pcall(function()
		-- 2 & 3. Valid definition acceptance & unknown definition rejection
		local badDefOk, _, badDefErr = CreatureCollectionService.AddCreature(mockPlayer, "UnknownCreature_999")
		check("Rejects unknown DefinitionId", not badDefOk and badDefErr == "INVALID_DEFINITION")

		-- 4. Invalid creature inputs (level, experience, timestamp)
		local badLvOk, _, badLvErr = CreatureCollectionService.AddCreature(mockPlayer, "Mossling", { Level = 101 })
		check("Rejects invalid level > 100", not badLvOk and badLvErr == "INVALID_LEVEL")

		local zeroLvOk = CreatureCollectionService.AddCreature(mockPlayer, "Mossling", { Level = 0 })
		check("Rejects level 0", not zeroLvOk)

		local badExpOk, _, badExpErr = CreatureCollectionService.AddCreature(mockPlayer, "Mossling", { Experience = -5 })
		check("Rejects negative experience", not badExpOk and badExpErr == "INVALID_EXPERIENCE")

		local badTsOk, _, badTsErr = CreatureCollectionService.AddCreature(mockPlayer, "Mossling", { CreatedAt = -1 })
		check("Rejects invalid timestamp", not badTsOk and badTsErr == "INVALID_TIMESTAMP")

		-- 5 & 6. Creature creation, UniqueId generation, and duplicate ID prevention
		local add1Ok, c1, add1Err = CreatureCollectionService.AddCreature(mockPlayer, "Mossling", { Level = 5, Experience = 10 })
		check("Adds valid Mossling", add1Ok and c1 ~= nil and add1Err == nil)
		if c1 then
			check("Generated UniqueId non-empty", type(c1.UniqueId) == "string" and c1.UniqueId ~= "")
			local dupOk, _, dupErr = CreatureCollectionService.AddCreature(mockPlayer, "Dewdrop", { UniqueId = c1.UniqueId })
			check("Rejects duplicate UniqueId", not dupOk and dupErr == "DUPLICATE_UNIQUE_ID")
		end

		-- 7, 8, 9, 10. Ownership retrieval, lookup, HasCreature, Count, and defensive copy
		local add2Ok, c2 = CreatureCollectionService.AddCreature(mockPlayer, "Cindervix")
		local add3Ok, c3 = CreatureCollectionService.AddCreature(mockPlayer, "Tiderune")
		local add4Ok, c4 = CreatureCollectionService.AddCreature(mockPlayer, "Astravion")
		check("Multiple creature ownership succeeds", add2Ok and add3Ok and add4Ok)
		check("GetCreatureCount == 4", CreatureCollectionService.GetCreatureCount(mockPlayer) == 4)

		if c1 then
			check("HasCreature returns true for owned", CreatureCollectionService.HasCreature(mockPlayer, c1.UniqueId))
			check("HasCreature returns false for unowned", not CreatureCollectionService.HasCreature(mockPlayer, "missing-id"))
			local fetched = CreatureCollectionService.GetCreatureByUniqueId(mockPlayer, c1.UniqueId)
			check("GetCreatureByUniqueId returns Mossling Lv5", fetched ~= nil and fetched.DefinitionId == "Mossling" and fetched.Level == 5)
			if fetched then
				fetched.Level = 99
				local refetched = CreatureCollectionService.GetCreatureByUniqueId(mockPlayer, c1.UniqueId)
				check("Mutating returned copy does not mutate profile", refetched ~= nil and refetched.Level == 5)
			end
		end

		local ownedMap = CreatureCollectionService.GetOwnedCreatures(mockPlayer)
		check("GetOwnedCreatures returns table", ownedMap ~= nil)

		-- 11-18. Companion assignment, slots 1..3, duplicate prevention, occupied slot handling
		if c1 and c2 and c3 and c4 then
			local unownedOk, unownedErr = CreatureCollectionService.AssignCompanion(mockPlayer, "not-owned-id", 1)
			check("Rejects assigning unowned creature", not unownedOk and unownedErr == "CREATURE_NOT_OWNED")

			local badSlot0Ok, badSlot0Err = CreatureCollectionService.AssignCompanion(mockPlayer, c1.UniqueId, 0)
			check("Rejects slot 0", not badSlot0Ok and badSlot0Err == "INVALID_SLOT")

			local badSlot4Ok, badSlot4Err = CreatureCollectionService.AssignCompanion(mockPlayer, c1.UniqueId, 4)
			check("Rejects slot 4 (max 3 companions)", not badSlot4Ok and badSlot4Err == "INVALID_SLOT")

			local assign1Ok = CreatureCollectionService.AssignCompanion(mockPlayer, c1.UniqueId, 1)
			check("Assigns slot 1", assign1Ok)

			local idemOk = CreatureCollectionService.AssignCompanion(mockPlayer, c1.UniqueId, 1)
			check("Re-assigning same creature to same slot is idempotent", idemOk)

			local multiSlotOk, multiSlotErr = CreatureCollectionService.AssignCompanion(mockPlayer, c1.UniqueId, 2)
			check("Prevents same creature in multiple slots", not multiSlotOk and multiSlotErr == "CREATURE_ALREADY_ASSIGNED")

			local occOk, occErr = CreatureCollectionService.AssignCompanion(mockPlayer, c2.UniqueId, 1, false)
			check("Rejects overwriting occupied slot without explicit flag", not occOk and occErr == "SLOT_OCCUPIED")

			local replaceOk = CreatureCollectionService.AssignCompanion(mockPlayer, c2.UniqueId, 1, true)
			check("Allows explicit occupied slot replacement", replaceOk)
			check("Replaced creature c1 still owned", CreatureCollectionService.HasCreature(mockPlayer, c1.UniqueId))

			check("Assigns slot 2 (c1)", CreatureCollectionService.AssignCompanion(mockPlayer, c1.UniqueId, 2))
			check("Assigns slot 3 (c3)", CreatureCollectionService.AssignCompanion(mockPlayer, c3.UniqueId, 3))

			local assigned = CreatureCollectionService.GetAssignedCompanions(mockPlayer)
			check("GetAssignedCompanions returns all 3 slots", assigned ~= nil and assigned[1] ~= nil and assigned[2] ~= nil and assigned[3] ~= nil)

			-- 19-21. Removal of assigned vs unassigned creatures
			local rmAssignedOk, rmAssignedErr = CreatureCollectionService.RemoveCreature(mockPlayer, c1.UniqueId)
			check("Rejects removing assigned companion", not rmAssignedOk and rmAssignedErr == "CREATURE_ASSIGNED_AS_COMPANION")

			local unassignOk = CreatureCollectionService.UnassignCompanion(mockPlayer, 2)
			check("Unassigns slot 2", unassignOk)
			check("Ownership preserved after unassignment", CreatureCollectionService.HasCreature(mockPlayer, c1.UniqueId))

			local rmUnassignedOk = CreatureCollectionService.RemoveCreature(mockPlayer, c4.UniqueId)
			check("Removes unassigned creature c4", rmUnassignedOk)
			check("Creature count decremented to 3", CreatureCollectionService.GetCreatureCount(mockPlayer) == 3)
		end

		-- 22. Corrupted companion reference handling
		mockProfile.ActiveCompanionSlots[2] = "corrupted-missing-uid"
		local safeAssigned = CreatureCollectionService.GetAssignedCompanions(mockPlayer)
		check("GetAssignedCompanions safely skips corrupted reference", safeAssigned ~= nil and safeAssigned[2] == nil)
		mockProfile.ActiveCompanionSlots[2] = nil

		-- 23. Existing Mossling profile persistence compatibility
		local legacyProfile = ProfileSchema.CreateDefault(3620740713, "MushRonn", 1700000000)
		legacyProfile.OwnedCreatures["cca17d11-e252-4cc9-b53d-af127aa68250"] = {
			UniqueId = "cca17d11-e252-4cc9-b53d-af127aa68250",
			DefinitionId = "Mossling",
			Level = 5,
			Experience = 10,
			CreatedAt = 1700000000,
		}
		legacyProfile.ActiveCompanionSlots[1] = "cca17d11-e252-4cc9-b53d-af127aa68250"
		local legacyVal = ProfileSchema.ValidateProfile(legacyProfile)
		check("Existing Mossling profile validates", legacyVal.Success, table.concat(legacyVal.Errors, "; "))
	end)

	CreatureCollectionService.SetTestProfileResolver(nil)

	if not ok then
		table.insert(failures, string.format("[ERROR] Test runner threw: %s", tostring(runErr)))
	end

	print(string.format("[Task004_CreatureCollectionTests] Passed: %d, Failed: %d", passedCount, #failures))
	for _, msg in ipairs(failures) do
		warn(msg)
	end

	return #failures == 0, failures, passedCount
end

return Tests
