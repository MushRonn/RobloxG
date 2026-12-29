--!strict
--[[
	Task002_DataFoundationTests.luau
	Safe, manually-invoked Unit & Mock DataStore test suite accessible in Roblox Studio
	at game:GetService("ServerStorage").Tests.Task002_DataFoundationTests.
	NEVER auto-runs on player join. Uses in-memory mock DataStore adapters only.
]]

local ServerScriptService = game:GetService("ServerScriptService")

local DataFolder = ServerScriptService:WaitForChild("Data")
local ServicesFolder = ServerScriptService:WaitForChild("Services")

local ProfileSchema = require(DataFolder:WaitForChild("ProfileSchema"))
local ProfileStore = require(DataFolder:WaitForChild("ProfileStore"))
local EconomyService = require(ServicesFolder:WaitForChild("EconomyService"))
local InventoryService = require(ServicesFolder:WaitForChild("InventoryService"))

local Tests = {}

local function createMockAdapter(failCountBeforeSuccess: number?)
	local storage: { [string]: any } = {}
	local remainingFailures = failCountBeforeSuccess or 0
	local attempts = 0
	local adapter = {}

	function adapter:UpdateAsync(key: string, transform: (any) -> any)
		attempts += 1
		if remainingFailures > 0 then
			remainingFailures -= 1
			error("Simulated transient DataStore failure")
		end
		local nextValue = transform(storage[key])
		if nextValue ~= nil then
			storage[key] = nextValue
		end
		return storage[key], nil
	end

	function adapter:GetAttempts(): number
		return attempts
	end

	return adapter, storage
end

function Tests.RunMockTests(): (boolean, { string })
	local failures: { string } = {}
	local passedCount = 0

	local function check(name: string, condition: boolean, detail: string?)
		if condition then
			passedCount += 1
		else
			table.insert(failures, string.format("[FAIL] %s: %s", name, detail or "assertion failed"))
		end
	end

	-- 1. Default profile creation & validation
	local defaultProfile = ProfileSchema.CreateDefault(12345, "TestPlayer", 1000)
	local valResult = ProfileSchema.ValidateProfile(defaultProfile)
	check("Default profile validates", valResult.Success, table.concat(valResult.Errors, "; "))
	check("Default Coins == 0", defaultProfile.Coins == 0)
	check("Default EventTokens == 0", defaultProfile.EventTokens == 0)

	-- 2. Invalid profile rejection
	local negCoins = ProfileSchema.CreateDefault(12345, "TestPlayer", 1000)
	negCoins.Coins = -10
	check("Rejects negative Coins", not ProfileSchema.ValidateProfile(negCoins).Success)

	local badCompanion = ProfileSchema.CreateDefault(12345, "TestPlayer", 1000)
	badCompanion.ActiveCompanionSlots[1] = "nonexistent-uid"
	check("Rejects unowned companion slot", not ProfileSchema.ValidateProfile(badCompanion).Success)

	-- 3. Schema version handling
	local futureProfile = ProfileSchema.CreateDefault(12345, "TestPlayer", 1000)
	futureProfile.SchemaVersion = 999
	local migOk = ProfileSchema.MigrateIfNeeded(futureProfile)
	check("Rejects future SchemaVersion", not migOk)

	-- 4. Mock DataStore LoadAndLock, Session Lock conflict, Expiry recovery, & SaveProfile
	local mockAdapter, rawStorage = createMockAdapter(0)
	ProfileStore.SetTestAdapter(mockAdapter)

	local load1 = ProfileStore.LoadAndLock(101, "Alice", "sess-A", "srv-1", 1000)
	check("Mock LoadAndLock fresh profile succeeds", load1.Success and load1.Profile ~= nil)

	local loadConflict = ProfileStore.LoadAndLock(101, "Alice", "sess-B", "srv-2", 1050)
	check("Blocks concurrent session while lock active", not loadConflict.Success and loadConflict.Status == "SESSION_LOCKED")

	local loadRecovered = ProfileStore.LoadAndLock(101, "Alice", "sess-B", "srv-2", 2000)
	check("Recovers expired session lock", loadRecovered.Success and loadRecovered.Status == "SUCCESS")

	if load1.Profile then
		local staleSave = ProfileStore.SaveProfile(101, "sess-A", "srv-1", load1.Profile, true, 2005)
		check("Rejects save when lock lost", not staleSave.Success and staleSave.Status == "LOCK_LOST")
	end

	if loadRecovered.Profile then
		-- Verify releaseLock=true releases lock so another session can immediately load
		local releaseSave = ProfileStore.SaveProfile(101, "sess-B", "srv-2", loadRecovered.Profile, true, 2010)
		check("SaveProfile with releaseLock=true succeeds", releaseSave.Success)
		local loadAfterRelease = ProfileStore.LoadAndLock(101, "Alice", "sess-C", "srv-3", 2011)
		check("New session loads immediately after releaseLock=true", loadAfterRelease.Success and loadAfterRelease.Status == "SUCCESS")
	end

	-- Verify creature & companion preservation in ProfileSchema
	local creatureProfile = ProfileSchema.CreateDefault(555, "CreatureTester", 1000)
	creatureProfile.OwnedCreatures["cid-1"] = {
		UniqueId = "cid-1",
		DefinitionId = "Mossling",
		Level = 12,
		Experience = 340,
		CreatedAt = 1000,
	}
	creatureProfile.ActiveCompanionSlots[1] = "cid-1"
	check("Profile with valid creature and companion validates", ProfileSchema.ValidateProfile(creatureProfile).Success)

	-- 5. Corrupt DataStore entry preservation
	rawStorage["Player_202"] = "corrupted_string"
	local corruptLoad = ProfileStore.LoadAndLock(202, "Bob", "sess-C", "srv-1", 1000)
	check("Rejects corrupt data without overwriting", not corruptLoad.Success and corruptLoad.Status == "CORRUPT_DATA")
	check("Preserves corrupt raw entry", rawStorage["Player_202"] == "corrupted_string")

	-- 6. Retry behavior (2 transient failures -> succeeds on 3rd attempt)
	local retryAdapter = createMockAdapter(2)
	ProfileStore.SetTestAdapter(retryAdapter)
	local retryLoad = ProfileStore.LoadAndLock(303, "RetryUser", "sess-R", "srv-1", 1000)
	check("Retries transient failures and succeeds", retryLoad.Success and retryAdapter:GetAttempts() == 3)

	-- 7. Bounded retry exhaustion (10 failures -> RETRIES_EXHAUSTED)
	local failAdapter = createMockAdapter(10)
	ProfileStore.SetTestAdapter(failAdapter)
	local exhaustedLoad = ProfileStore.LoadAndLock(404, "FailUser", "sess-F", "srv-1", 1000)
	check("Stops after MaxRetries with RETRIES_EXHAUSTED", not exhaustedLoad.Success and exhaustedLoad.Status == "RETRIES_EXHAUSTED")

	ProfileStore.SetTestAdapter(nil)

	-- 8. Economy & Inventory input validation guards (with nil/inactive player)
	local fakePlayer = { UserId = -999, Name = "Fake" } :: any
	local addOk, _, addErr = EconomyService.AddCurrency(fakePlayer, "Coins", -50, "test")
	check("EconomyService rejects negative amount", not addOk and addErr ~= nil)
	local inactiveOk, _, inactiveErr = EconomyService.AddCurrency(fakePlayer, "Coins", 10, "test")
	check("EconomyService rejects inactive session", not inactiveOk and inactiveErr == "Player session is not active.")
	local invOk = InventoryService.AddItem(fakePlayer, "", 1, "test")
	check("InventoryService rejects empty itemId", not invOk)
	local invInactiveOk, _, invInactiveErr = InventoryService.AddItem(fakePlayer, "TestHerb", 1, "test")
	check("InventoryService rejects inactive session", not invInactiveOk and invInactiveErr == "Player session is not active.")

	print(string.format("[Task002_DataFoundationTests] Passed: %d, Failed: %d", passedCount, #failures))
	for _, msg in ipairs(failures) do
		warn(msg)
	end

	return #failures == 0, failures
end

function Tests.RunAll(): (boolean, { string })
	return Tests.RunMockTests()
end

return Tests
