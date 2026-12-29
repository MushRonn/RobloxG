--!strict
--[[
	Task006_RollUITests.luau
	Unit & network integration tests for Task 006 (Roll Interaction, Reveal & Gameplay UI).
	Uses isolated mock profiles; never modifies real DataStore records.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Network = Shared:WaitForChild("Network")

local RarityTiers = require(Config:WaitForChild("RarityTiers"))
local RarityVisualConfig = require(Config:WaitForChild("RarityVisualConfig"))
local RemoteNames = require(Network:WaitForChild("RemoteNames"))

local DataFolder = ServerScriptService:WaitForChild("Data")
local ServicesFolder = ServerScriptService:WaitForChild("Services")

local ProfileSchema = require(DataFolder:WaitForChild("ProfileSchema"))
local CreatureCollectionService = require(ServicesFolder:WaitForChild("CreatureCollectionService"))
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

	-- 1. RemoteNames & RarityVisualConfig coverage
	check("RemoteNames.RollRequest defined", RemoteNames.RollRequest == "RollRequest")
	check("RemoteNames.RollResult defined", RemoteNames.RollResult == "RollResult")
	check("RemoteNames.RollStateSync defined", RemoteNames.RollStateSync == "RollStateSync")
	check("RarityVisualConfig.Validate succeeds", RarityVisualConfig.Validate().Success)

	for _, tier in ipairs(RarityTiers.GetOrdered()) do
		local vis = RarityVisualConfig.Get(tier.Id)
		check("Visual config exists for " .. tier.Id, vis.Id == tier.Id and vis.RevealDuration > 0)
	end
	check("Unknown rarity visual falls back safely", RarityVisualConfig.Get("UnknownTier").Id == "Common")

	-- 2. Network handler validation with isolated mock profile
	local mockPlayer = { UserId = 7001, Name = "UITester" } :: any
	local mockProfile = ProfileSchema.CreateDefault(7001, "UITester", 1000)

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
			return 0.0
		end,
		NextCreature01 = function()
			return 0.0
		end,
	})

	local okRun, errRun = pcall(function()
		-- Malformed requests
		local nilRes = RollNetworkService.HandleRollRequest(mockPlayer, nil)
		check("Rejects nil payload", not nilRes.Success and nilRes.ErrorCode == "INVALID_REQUEST")

		local badModeRes = RollNetworkService.HandleRollRequest(mockPlayer, { RollMode = "Paid", RequestId = "r1" })
		check("Rejects invalid RollMode", not badModeRes.Success and badModeRes.ErrorCode == "INVALID_ROLL_MODE")

		local emptyIdRes = RollNetworkService.HandleRollRequest(mockPlayer, { RollMode = "Free", RequestId = "" })
		check("Rejects empty RequestId", not emptyIdRes.Success and emptyIdRes.ErrorCode == "INVALID_REQUEST")

		-- Valid Free roll
		local freeRes = RollNetworkService.HandleRollRequest(mockPlayer, { RollMode = "Free", RequestId = "ui-req-1" })
		check("Valid Free roll via network handler succeeds", freeRes.Success and type(freeRes.ServerTime) == "number")
		check("Free roll returns NextFreeRollAt > 0", type(freeRes.NextFreeRollAt) == "number" and freeRes.NextFreeRollAt > 0)

		-- Duplicate request protection
		local dupRes = RollNetworkService.HandleRollRequest(mockPlayer, { RollMode = "Free", RequestId = "ui-req-1" })
		check("Duplicate RequestId rejected", not dupRes.Success and dupRes.ErrorCode == "DUPLICATE_REQUEST")

		-- Cooldown active rejection
		local cdRes = RollNetworkService.HandleRollRequest(mockPlayer, { RollMode = "Free", RequestId = "ui-req-2" })
		check("Cooldown active rejected", not cdRes.Success and cdRes.ErrorCode == "COOLDOWN_ACTIVE")

		-- Bonus roll flow
		RollService.AwardBonusRolls(mockPlayer, 1, "ui_test")
		local bonusRes = RollNetworkService.HandleRollRequest(mockPlayer, { RollMode = "Bonus", RequestId = "ui-req-3" })
		check("Valid Bonus roll succeeds", bonusRes.Success and bonusRes.RemainingBonusRolls == 0)
	end)

	RollService.SetTestProfileResolver(nil)
	RollService.SetTestRandomProvider(nil)
	RollService.ResetTestRequestState(nil)
	CreatureCollectionService.SetTestProfileResolver(nil)

	if not okRun then
		table.insert(failures, string.format("[ERROR] Test runner threw: %s", tostring(errRun)))
	end

	print(string.format("[Task006_RollUITests] Passed: %d, Failed: %d", passedCount, #failures))
	for _, msg in ipairs(failures) do
		warn(msg)
	end

	return #failures == 0, failures, passedCount
end

return Tests
