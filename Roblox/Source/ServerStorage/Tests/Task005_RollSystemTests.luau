--!strict
--[[
	Task005_RollSystemTests.luau
	Deterministic unit test suite for Task 005 (Creature Rolling & RNG System).
	Uses isolated mock profiles and deterministic RNG providers.
	Never reads or modifies real DataStore records.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local CreatureData = Shared:WaitForChild("CreatureData")

local RollConfig = require(Config:WaitForChild("RollConfig"))
local RarityTiers = require(Config:WaitForChild("RarityTiers"))
local CreatureRegistry = require(CreatureData:WaitForChild("CreatureRegistry"))

local DataFolder = ServerScriptService:WaitForChild("Data")
local ServicesFolder = ServerScriptService:WaitForChild("Services")

local ProfileSchema = require(DataFolder:WaitForChild("ProfileSchema"))
local CreatureCollectionService = require(ServicesFolder:WaitForChild("CreatureCollectionService"))
local RollService = require(ServicesFolder:WaitForChild("RollService"))

local Tests = {}

local function copyProbs(): { [string]: number }
	local t: { [string]: number } = {}
	for k, v in pairs(RollConfig.ProvisionalRarityProbabilities) do
		t[k] = v
	end
	return t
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

	-- 1-7. RollConfig & Probability validation
	check("RollConfig.Validate succeeds", RollConfig.Validate().Success)
	check("All 8 rarities configured", RarityTiers.Count() == 8)

	local badSum = copyProbs()
	badSum.Common = 50.0
	check("Rejects probability sum != 100", not RollConfig.ValidateProbabilities(badSum).Success)

	local negProb = copyProbs()
	negProb.Common = -1
	negProb.Uncommon = 81
	check("Rejects negative probability", not RollConfig.ValidateProbabilities(negProb).Success)

	local zeroProb = copyProbs()
	zeroProb.Celestial = 0
	zeroProb.Secret = 0.10
	check("Rejects zero probability", not RollConfig.ValidateProbabilities(zeroProb).Success)

	local strProb: { [string]: any } = copyProbs()
	strProb.Common = "55"
	check("Rejects non-numeric probability", not RollConfig.ValidateProbabilities(strProb).Success)

	local nanProb = copyProbs()
	nanProb.Common = 0 / 0
	check("Rejects NaN probability", not RollConfig.ValidateProbabilities(nanProb).Success)

	local infProb = copyProbs()
	infProb.Common = math.huge
	check("Rejects infinite probability", not RollConfig.ValidateProbabilities(infProb).Success)

	-- 8-9. Deterministic weighted rarity selection & boundary handling
	-- Cumulative: Common [0,55), Uncommon [55,80), Rare [80,92), Epic [92,97), Legendary [97,99), Mythical [99,99.9), Secret [99.9,99.99), Celestial [99.99,100)
	local okC, rC = RollService.SelectRarity(nil, 0.0)
	check("Boundary 0.0 -> Common", okC and rC == "Common")

	local okU, rU = RollService.SelectRarity(nil, 0.55)
	check("Boundary 0.55 -> Uncommon", okU and rU == "Uncommon")

	local okR, rR = RollService.SelectRarity(nil, 0.80)
	check("Boundary 0.80 -> Rare", okR and rR == "Rare")

	local okCel, rCel = RollService.SelectRarity(nil, 0.99995)
	check("Boundary 0.99995 -> Celestial", okCel and rCel == "Celestial")

	-- 10-14. Creature pool retrieval, equal selection, empty pool, rarity consistency
	local commonPool = CreatureRegistry.GetByRarity("Common")
	check("Common pool non-empty", #commonPool >= 2)
	local cOk1, def1 = RollService.SelectCreatureForRarity("Common", 0.0)
	local cOk2, def2 = RollService.SelectCreatureForRarity("Common", 0.99)
	check("Selects first and last creature in pool", cOk1 and cOk2 and def1 ~= nil and def2 ~= nil and def1.Id ~= def2.Id)
	check("Selected creature matches rarity", def1 ~= nil and def1.Rarity == "Common")

	RollService.SetTestPoolOverride(function()
		return {}
	end)
	local emptyOk, _, emptyErr = RollService.SelectCreatureForRarity("Common", 0.0)
	check("Empty rarity pool returns EMPTY_RARITY_POOL", not emptyOk and emptyErr == "EMPTY_RARITY_POOL")
	RollService.SetTestPoolOverride(nil)

	-- Profile-backed tests using isolated mock profile
	local mockPlayer = { UserId = 8001, Name = "RollTester" } :: any
	local inactivePlayer = { UserId = 8002, Name = "InactiveRoller" } :: any
	local mockProfile = ProfileSchema.CreateDefault(8001, "RollTester", 1000)

	local inactiveRes = RollService.Roll(inactivePlayer, "Free", { NowOverride = 1000 })
	check("Rejects inactive session", not inactiveRes.Success and inactiveRes.ErrorCode == "SESSION_NOT_ACTIVE")

	local resolver = function(p: Player)
		if p == mockPlayer then
			return mockProfile
		end
		return nil
	end

	RollService.SetTestProfileResolver(resolver)
	CreatureCollectionService.SetTestProfileResolver(resolver)
	RollService.SetTestRandomProvider({
		NextRarity01 = function()
			return 0.0 -- Common
		end,
		NextCreature01 = function()
			return 0.0 -- First Common (Mossling)
		end,
	})

	local okRun, errRun = pcall(function()
		-- 15-19. Free roll, cooldown activation, cooldown rejection, remaining cooldown, persistence
		local freeRes = RollService.Roll(mockPlayer, "Free", { NowOverride = 1000, RequestId = "req-1" })
		check("Valid free roll succeeds", freeRes.Success and freeRes.RollMode == "Free")
		check("Free roll sets NextFreeRollAt", freeRes.NextFreeRollAt == 1000 + RollConfig.FreeRollCooldownSeconds)
		check("Result includes DefinitionId & UniqueId", freeRes.DefinitionId ~= nil and freeRes.UniqueId ~= nil)
		if freeRes.UniqueId then
			check("Rolled creature added to collection", CreatureCollectionService.HasCreature(mockPlayer, freeRes.UniqueId))
		end

		local cdRes = RollService.Roll(mockPlayer, "Free", { NowOverride = 1015, RequestId = "req-2" })
		check("Free roll during cooldown rejected", not cdRes.Success and cdRes.ErrorCode == "COOLDOWN_ACTIVE")
		check("Remaining cooldown accurate", cdRes.RemainingCooldownSeconds == RollConfig.FreeRollCooldownSeconds - 15)
		check("GetRemainingCooldown accurate", RollService.GetRemainingCooldown(mockPlayer, 1015) == RollConfig.FreeRollCooldownSeconds - 15)

		-- Simulate rejoin persistence: NextFreeRollAt is stored in mockProfile
		check("Cooldown persisted in profile", mockProfile.NextFreeRollAt == 1000 + RollConfig.FreeRollCooldownSeconds)

		-- 20-24. Bonus roll balance, award, consumption, zero-balance rejection, max limit
		local zeroBonusRes = RollService.Roll(mockPlayer, "Bonus", { NowOverride = 1020, RequestId = "req-3" })
		check("Bonus roll with 0 balance rejected", not zeroBonusRes.Success and zeroBonusRes.ErrorCode == "NO_BONUS_ROLLS")

		local badAwardOk = RollService.AwardBonusRolls(mockPlayer, -2, "test")
		check("Rejects negative bonus roll award", not badAwardOk)

		local overAwardOk, _, overErr = RollService.AwardBonusRolls(mockPlayer, RollConfig.MaxBonusRolls + 1, "test")
		check("Rejects award exceeding MaxBonusRolls", not overAwardOk and overErr == "BONUS_ROLL_LIMIT_EXCEEDED")

		local awardOk, newBal = RollService.AwardBonusRolls(mockPlayer, 2, "milestone_test")
		check("Awards 2 bonus rolls", awardOk and newBal == 2)

		local bonusRes = RollService.Roll(mockPlayer, "Bonus", { NowOverride = 1025, RequestId = "req-4" })
		check("Valid bonus roll succeeds during free cooldown", bonusRes.Success and bonusRes.RollMode == "Bonus")
		check("Bonus roll consumes 1 bonus roll", bonusRes.RemainingBonusRolls == 1 and mockProfile.BonusRolls == 1)
		check("Bonus roll preserves free cooldown", mockProfile.NextFreeRollAt == 1000 + RollConfig.FreeRollCooldownSeconds)

		-- 25-26. Failed creature creation does not consume bonus roll or start cooldown
		CreatureCollectionService.SetTestProfileResolver(function()
			return nil -- Force AddCreature to fail
		end)
		local prevNextFree = mockProfile.NextFreeRollAt
		local failBonusRes = RollService.Roll(mockPlayer, "Bonus", { NowOverride = 1030, RequestId = "req-5" })
		check("Failed creature creation fails roll", not failBonusRes.Success and failBonusRes.ErrorCode == "CREATURE_CREATION_FAILED")
		check("Failed roll does not consume bonus roll", mockProfile.BonusRolls == 1)
		local failFreeRes = RollService.Roll(mockPlayer, "Free", { NowOverride = 2000, RequestId = "req-6" })
		check("Failed free roll does not start cooldown", not failFreeRes.Success and mockProfile.NextFreeRollAt == prevNextFree)
		CreatureCollectionService.SetTestProfileResolver(resolver)

		-- 27-29. Invalid roll mode, duplicate request, rate limiting
		local badModeRes = RollService.Roll(mockPlayer, "Paid" :: any, { NowOverride = 2000 })
		check("Rejects invalid roll mode", not badModeRes.Success and badModeRes.ErrorCode == "INVALID_ROLL_MODE")

		local dupReqRes = RollService.Roll(mockPlayer, "Bonus", { NowOverride = 2000, RequestId = "req-4" })
		check("Rejects duplicate RequestId", not dupReqRes.Success and dupReqRes.ErrorCode == "DUPLICATE_REQUEST")

		RollService.ResetTestRequestState(8001)
		local hitRateLimit = false
		for i = 1, RollConfig.MaxRequestsPerWindow + 2 do
			local r = RollService.Roll(mockPlayer, "Bonus", { NowOverride = 2000 + i })
			if not r.Success and r.ErrorCode == "RATE_LIMITED" then
				hitRateLimit = true
				break
			end
		end
		check("Rate limiter blocks rapid request spam", hitRateLimit)

		-- 33. Defensive copy check
		if bonusRes.DefinitionId then
			local regDef = CreatureRegistry.GetById(bonusRes.DefinitionId)
			check("Registry definition remains frozen", regDef ~= nil and table.isfrozen(regDef))
		end

		-- 34-35. Legacy Mossling profile schema migration compatibility
		local legacyRaw: { [string]: any } = {
			SchemaVersion = 1,
			PlayerId = 3620740713,
			Username = "MushRonn",
			Coins = 200,
			EventTokens = 0,
			OwnedCreatures = {
				["cca17d11-e252-4cc9-b53d-af127aa68250"] = {
					UniqueId = "cca17d11-e252-4cc9-b53d-af127aa68250",
					DefinitionId = "Mossling",
					Level = 5,
					Experience = 10,
					CreatedAt = 1700000000,
				},
			},
			ActiveCompanionSlots = { "cca17d11-e252-4cc9-b53d-af127aa68250" },
			Inventory = {
				TestHerb = { ItemId = "TestHerb", Quantity = 3 },
			},
			Progression = { PlayerLevel = 1, TotalExperience = 0 },
			Settings = { MusicEnabled = true, SfxEnabled = true },
			CreatedAt = 1700000000,
			UpdatedAt = 1700000000,
		}
		local migOk, migrated, migErr = ProfileSchema.MigrateIfNeeded(legacyRaw)
		check("Legacy Mossling profile migrates cleanly", migOk and migrated ~= nil, migErr)
		if migrated then
			check("Migrated profile backfills NextFreeRollAt=0 & BonusRolls=0", migrated.NextFreeRollAt == 0 and migrated.BonusRolls == 0)
			check("Migrated profile preserves Coins & Mossling", migrated.Coins == 200 and migrated.OwnedCreatures["cca17d11-e252-4cc9-b53d-af127aa68250"] ~= nil)
		end
	end)

	-- Cleanup all test hooks
	RollService.SetTestProfileResolver(nil)
	RollService.SetTestRandomProvider(nil)
	RollService.SetTestPoolOverride(nil)
	RollService.ResetTestRequestState(nil)
	CreatureCollectionService.SetTestProfileResolver(nil)

	if not okRun then
		table.insert(failures, string.format("[ERROR] Test runner threw: %s", tostring(errRun)))
	end

	print(string.format("[Task005_RollSystemTests] Passed: %d, Failed: %d", passedCount, #failures))
	for _, msg in ipairs(failures) do
		warn(msg)
	end

	return #failures == 0, failures, passedCount
end

return Tests
