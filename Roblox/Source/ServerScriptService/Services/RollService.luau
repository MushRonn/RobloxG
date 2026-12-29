--!strict
--[[
	RollService.luau
	Server-authoritative creature rolling, weighted rarity selection, free-roll cooldowns,
	bonus-roll balance management, and anti-spam / duplicate-request protection.
	Never writes directly to DataStore; relies on PlayerSessionService autosave/lifecycle.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local CreatureData = Shared:WaitForChild("CreatureData")
local Utilities = Shared:WaitForChild("Utilities")

local Types = require(Shared:WaitForChild("Types"))
local RarityTiers = require(Config:WaitForChild("RarityTiers"))
local RollConfig = require(Config:WaitForChild("RollConfig"))
local CreatureRegistry = require(CreatureData:WaitForChild("CreatureRegistry"))
local Logger = require(Utilities:WaitForChild("Logger"))

local ServicesFolder = ServerScriptService:WaitForChild("Services")
local PlayerSessionService = require(ServicesFolder:WaitForChild("PlayerSessionService"))
local CreatureCollectionService = require(ServicesFolder:WaitForChild("CreatureCollectionService"))

export type RollOptions = {
	RequestId: string?,
	NowOverride: number?,
}

export type TestRandomProvider = {
	NextRarity01: (() -> number)?,
	NextCreature01: (() -> number)?,
}

local RollService = {
	Name = "RollService",
}

local SCOPE = "RollService"
local serverRandom = Random.new()

local inFlightRequests: { [number]: boolean } = {}
local requestTimestamps: { [number]: { number } } = {}
local processedRequestIds: { [number]: { [string]: boolean } } = {}
local processedRequestOrder: { [number]: { string } } = {}

-- Server/test-only overrides (never exposed to clients)
local testProfileResolver: ((Player) -> Types.PlayerProfile?)? = nil
local testRandomProvider: TestRandomProvider? = nil
local testPoolOverride: ((Types.RarityTierId) -> { Types.CreatureDefinition }?)? = nil

local function resolveProfile(player: Player): Types.PlayerProfile?
	if testProfileResolver then
		return testProfileResolver(player)
	end
	return PlayerSessionService.GetProfile(player)
end

local function markDirty(player: Player)
	if not testProfileResolver then
		PlayerSessionService.MarkDirty(player)
	end
end

function RollService.SetTestProfileResolver(resolver: ((Player) -> Types.PlayerProfile?)?)
	testProfileResolver = resolver
end

function RollService.SetTestRandomProvider(provider: TestRandomProvider?)
	testRandomProvider = provider
end

function RollService.SetTestPoolOverride(overrideFn: ((Types.RarityTierId) -> { Types.CreatureDefinition }?)?)
	testPoolOverride = overrideFn
end

function RollService.ResetTestRequestState(userId: number?)
	if userId then
		inFlightRequests[userId] = nil
		requestTimestamps[userId] = nil
		processedRequestIds[userId] = nil
		processedRequestOrder[userId] = nil
	else
		table.clear(inFlightRequests)
		table.clear(requestTimestamps)
		table.clear(processedRequestIds)
		table.clear(processedRequestOrder)
	end
end

local function isFiniteNonNegativeInteger(value: any): boolean
	return type(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
		and value >= 0
		and value == math.floor(value)
end

local function makeFailure(
	errorCode: string,
	errorMessage: string,
	rollMode: Types.RollMode?,
	extra: {
		RemainingBonusRolls: number?,
		NextFreeRollAt: number?,
		RemainingCooldownSeconds: number?,
	}?
): Types.RollResult
	return {
		Success = false,
		RollMode = rollMode,
		ErrorCode = errorCode,
		ErrorMessage = errorMessage,
		RemainingBonusRolls = if extra then extra.RemainingBonusRolls else nil,
		NextFreeRollAt = if extra then extra.NextFreeRollAt else nil,
		RemainingCooldownSeconds = if extra then extra.RemainingCooldownSeconds else nil,
	}
end

-- Pure RNG Selection Logic

function RollService.SelectRarity(
	probabilitiesOverride: { [string]: number }?,
	randomRoll01: number?
): (boolean, Types.RarityTierId?, string?)
	local probs = probabilitiesOverride or RollConfig.ProvisionalRarityProbabilities
	local probValidation = RollConfig.ValidateProbabilities(probs)
	if not probValidation.Success then
		return false, nil, "INVALID_ROLL_CONFIG"
	end

	local r01: number
	if randomRoll01 ~= nil then
		if type(randomRoll01) ~= "number" or randomRoll01 ~= randomRoll01 or randomRoll01 < 0 or randomRoll01 >= 1 then
			return false, nil, "INVALID_RANDOM_VALUE"
		end
		r01 = randomRoll01
	elseif testRandomProvider and testRandomProvider.NextRarity01 then
		r01 = math.clamp(testRandomProvider.NextRarity01(), 0, 0.999999999999)
	else
		r01 = serverRandom:NextNumber()
	end

	local target = r01 * 100.0
	local cumulative = 0.0
	local orderedTiers = RarityTiers.GetOrdered()

	for _, tier in ipairs(orderedTiers) do
		local weight = probs[tier.Id]
		cumulative += weight
		if target < cumulative then
			return true, tier.Id, nil
		end
	end

	-- Floating-point safety fallback to final tier
	local lastTier = orderedTiers[#orderedTiers]
	return true, lastTier.Id, nil
end

function RollService.SelectCreatureForRarity(
	rarity: Types.RarityTierId,
	randomIndex01: number?
): (boolean, Types.CreatureDefinition?, string?)
	if type(rarity) ~= "string" or not RarityTiers.IsValid(rarity) then
		return false, nil, "INVALID_RARITY"
	end

	local pool: { Types.CreatureDefinition }? = nil
	if testPoolOverride then
		pool = testPoolOverride(rarity)
	end
	if pool == nil then
		pool = CreatureRegistry.GetByRarity(rarity)
	end

	if not pool or #pool == 0 then
		return false, nil, "EMPTY_RARITY_POOL"
	end

	local r01: number
	if randomIndex01 ~= nil then
		if type(randomIndex01) ~= "number" or randomIndex01 ~= randomIndex01 or randomIndex01 < 0 or randomIndex01 >= 1 then
			return false, nil, "INVALID_RANDOM_VALUE"
		end
		r01 = randomIndex01
	elseif testRandomProvider and testRandomProvider.NextCreature01 then
		r01 = math.clamp(testRandomProvider.NextCreature01(), 0, 0.999999999999)
	else
		r01 = serverRandom:NextNumber()
	end

	local index = math.clamp(math.floor(r01 * #pool) + 1, 1, #pool)
	local chosen = pool[index]

	if not chosen or not CreatureRegistry.Exists(chosen.Id) or chosen.Rarity ~= rarity then
		return false, nil, "INVALID_CREATURE_POOL_ENTRY"
	end

	return true, chosen, nil
end

-- Bonus Rolls & Cooldown API

function RollService.GetBonusRolls(player: Player): number
	local profile = resolveProfile(player)
	if not profile then
		return 0
	end
	return profile.BonusRolls
end

function RollService.AwardBonusRolls(
	player: Player,
	amount: number,
	reason: string?
): (boolean, number?, string?)
	local profile = resolveProfile(player)
	if not profile then
		return false, nil, "SESSION_NOT_ACTIVE"
	end

	if not isFiniteNonNegativeInteger(amount) or amount < 1 then
		return false, profile.BonusRolls, "INVALID_BONUS_AMOUNT"
	end

	local nextBalance = profile.BonusRolls + amount
	if nextBalance > RollConfig.MaxBonusRolls then
		return false, profile.BonusRolls, "BONUS_ROLL_LIMIT_EXCEEDED"
	end

	profile.BonusRolls = nextBalance
	markDirty(player)

	Logger.Debug(
		SCOPE,
		"+%d BonusRolls for %s (%d) -> %d [%s]",
		amount,
		player.Name,
		player.UserId,
		nextBalance,
		reason or "unspecified"
	)

	return true, nextBalance, nil
end

function RollService.GetNextFreeRollAt(player: Player): number
	local profile = resolveProfile(player)
	if not profile then
		return 0
	end
	return profile.NextFreeRollAt
end

function RollService.GetRemainingCooldown(player: Player, nowOverride: number?): number
	local profile = resolveProfile(player)
	if not profile then
		return 0
	end
	local now = nowOverride or os.time()
	return math.max(0, profile.NextFreeRollAt - now)
end

-- Anti-spam & Request Deduplication

local function checkAndRecordRateLimit(userId: number, nowClock: number): boolean
	local list = requestTimestamps[userId]
	if not list then
		list = {}
		requestTimestamps[userId] = list
	end

	local cutoff = nowClock - RollConfig.RateLimitWindowSeconds
	local writeIdx = 1
	for readIdx = 1, #list do
		if list[readIdx] > cutoff then
			list[writeIdx] = list[readIdx]
			writeIdx += 1
		end
	end
	for i = writeIdx, #list do
		list[i] = nil
	end

	if #list >= RollConfig.MaxRequestsPerWindow then
		return false
	end

	table.insert(list, nowClock)
	return true
end

local function hasProcessedRequest(userId: number, requestId: string): boolean
	local seen = processedRequestIds[userId]
	return seen ~= nil and seen[requestId] == true
end

local function recordProcessedRequest(userId: number, requestId: string)
	local seen = processedRequestIds[userId]
	local order = processedRequestOrder[userId]
	if not seen or not order then
		seen = {}
		order = {}
		processedRequestIds[userId] = seen
		processedRequestOrder[userId] = order
	end

	seen[requestId] = true
	table.insert(order, requestId)

	while #order > RollConfig.ProcessedRequestCacheSize do
		local oldest = table.remove(order, 1)
		if oldest then
			seen[oldest] = nil
		end
	end
end

-- Main Roll Entry Point

function RollService.Roll(
	player: Player,
	rollMode: Types.RollMode,
	options: RollOptions?
): Types.RollResult
	if type(player) ~= "table" and typeof(player) ~= "Instance" then
		return makeFailure("INVALID_PLAYER", "Invalid player argument.", nil)
	end

	local profile = resolveProfile(player)
	if not profile then
		return makeFailure("SESSION_NOT_ACTIVE", "Player session is not active.", rollMode)
	end

	if rollMode ~= "Free" and rollMode ~= "Bonus" then
		return makeFailure("INVALID_ROLL_MODE", string.format("Unknown roll mode '%s'.", tostring(rollMode)), nil)
	end

	local userId = player.UserId
	if inFlightRequests[userId] then
		return makeFailure("DUPLICATE_REQUEST", "A roll request is already in progress.", rollMode)
	end

	local requestId = if options then options.RequestId else nil
	if requestId ~= nil then
		if type(requestId) ~= "string" or requestId == "" then
			return makeFailure("INVALID_REQUEST", "RequestId must be a non-empty string.", rollMode)
		end
		if hasProcessedRequest(userId, requestId) then
			return makeFailure("DUPLICATE_REQUEST", "Duplicate roll request rejected.", rollMode)
		end
	end

	if not checkAndRecordRateLimit(userId, os.clock()) then
		return makeFailure("RATE_LIMITED", "Too many roll requests. Please slow down.", rollMode)
	end

	local now = if options and options.NowOverride ~= nil then options.NowOverride else os.time()

	if rollMode == "Free" then
		if now < profile.NextFreeRollAt then
			local remaining = profile.NextFreeRollAt - now
			return makeFailure("COOLDOWN_ACTIVE", "Free roll cooldown is still active.", rollMode, {
				RemainingBonusRolls = profile.BonusRolls,
				NextFreeRollAt = profile.NextFreeRollAt,
				RemainingCooldownSeconds = remaining,
			})
		end
	else
		if profile.BonusRolls < 1 then
			return makeFailure("NO_BONUS_ROLLS", "No bonus rolls remaining.", rollMode, {
				RemainingBonusRolls = profile.BonusRolls,
				NextFreeRollAt = profile.NextFreeRollAt,
				RemainingCooldownSeconds = math.max(0, profile.NextFreeRollAt - now),
			})
		end
	end

	inFlightRequests[userId] = true

	local rarityOk, selectedRarity, rarityErr = RollService.SelectRarity(nil, nil)
	if not rarityOk or not selectedRarity then
		inFlightRequests[userId] = nil
		return makeFailure(rarityErr or "INVALID_ROLL_CONFIG", "Failed to select rarity.", rollMode)
	end

	local creatureOk, selectedDef, creatureErr = RollService.SelectCreatureForRarity(selectedRarity, nil)
	if not creatureOk or not selectedDef then
		inFlightRequests[userId] = nil
		return makeFailure(creatureErr or "EMPTY_RARITY_POOL", "Failed to select creature for rarity.", rollMode)
	end

	local addOk, createdInstance, addErr = CreatureCollectionService.AddCreature(player, selectedDef.Id)
	if not addOk or not createdInstance then
		inFlightRequests[userId] = nil
		return makeFailure(
			"CREATURE_CREATION_FAILED",
			string.format("Failed to add rolled creature: %s", tostring(addErr)),
			rollMode,
			{
				RemainingBonusRolls = profile.BonusRolls,
				NextFreeRollAt = profile.NextFreeRollAt,
				RemainingCooldownSeconds = math.max(0, profile.NextFreeRollAt - now),
			}
		)
	end

	-- Commit roll cost / cooldown ONLY after creature creation succeeds
	if rollMode == "Free" then
		profile.NextFreeRollAt = now + RollConfig.FreeRollCooldownSeconds
	else
		profile.BonusRolls -= 1
	end

	if requestId then
		recordProcessedRequest(userId, requestId)
	end

	markDirty(player)
	inFlightRequests[userId] = nil

	Logger.Info(
		SCOPE,
		"%s (%d) rolled [%s] -> %s (%s) [%s]",
		player.Name,
		userId,
		rollMode,
		selectedDef.Id,
		selectedDef.Rarity,
		createdInstance.UniqueId
	)

	return {
		Success = true,
		RollMode = rollMode,
		DefinitionId = selectedDef.Id,
		DisplayName = selectedDef.DisplayName,
		Rarity = selectedDef.Rarity,
		PrimaryType = selectedDef.PrimaryType,
		SecondaryType = selectedDef.SecondaryType,
		UniqueId = createdInstance.UniqueId,
		Level = createdInstance.Level,
		RemainingBonusRolls = profile.BonusRolls,
		NextFreeRollAt = profile.NextFreeRollAt,
		RemainingCooldownSeconds = math.max(0, profile.NextFreeRollAt - now),
	}
end

function RollService:Init()
	local validation = RollConfig.Validate()
	if not validation.Success then
		error(string.format("[RollService] RollConfig validation failed: %s", table.concat(validation.Errors, "; ")))
	end
	Logger.Info(SCOPE, "RollService initialized (Cooldown=%ds, MaxBonusRolls=%d).", RollConfig.FreeRollCooldownSeconds, RollConfig.MaxBonusRolls)
end

function RollService:Start()
	Players.PlayerRemoving:Connect(function(player)
		inFlightRequests[player.UserId] = nil
		requestTimestamps[player.UserId] = nil
		processedRequestIds[player.UserId] = nil
		processedRequestOrder[player.UserId] = nil
	end)
end

return RollService
