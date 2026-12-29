--!strict
--[[
	CollectionNetworkService.luau
	Server-side networking bridge for creature collection queries and 3-slot companion management.
	Creates ReplicatedStorage.Remotes.{CollectionRequest, CollectionSync, CompanionActionRequest, CompanionActionResult} once.
	Validates all client payloads, enforces rate-limiting and duplicate-request protection,
	and delegates exclusively to CreatureCollectionService.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Network = Shared:WaitForChild("Network")
local Utilities = Shared:WaitForChild("Utilities")

local Types = require(Shared:WaitForChild("Types"))
local GameConfig = require(Config:WaitForChild("GameConfig"))
local RemoteNames = require(Network:WaitForChild("RemoteNames"))
local Logger = require(Utilities:WaitForChild("Logger"))

local ServicesFolder = ServerScriptService:WaitForChild("Services")
local CreatureCollectionService = require(ServicesFolder:WaitForChild("CreatureCollectionService"))

local CollectionNetworkService = {
	Name = "CollectionNetworkService",
}

local SCOPE = "CollectionNetworkService"

local MAX_REQUESTS_PER_WINDOW = 8
local RATE_LIMIT_WINDOW_SECONDS = 2
local PROCESSED_CACHE_SIZE = 32

local collectionRequestRemote: RemoteEvent? = nil
local collectionSyncRemote: RemoteEvent? = nil
local companionActionRequestRemote: RemoteEvent? = nil
local companionActionResultRemote: RemoteEvent? = nil

local connections: { RBXScriptConnection } = {}
local inFlightRequests: { [number]: boolean } = {}
local requestTimestamps: { [number]: { number } } = {}
local processedRequestIds: { [number]: { [string]: boolean } } = {}
local processedRequestOrder: { [number]: { string } } = {}

local FRIENDLY_ERROR_MESSAGES: { [string]: string } = {
	SESSION_INACTIVE = "Your profile session is still loading. Please try again.",
	INVALID_REQUEST = "Malformed companion request.",
	INVALID_ACTION = "Unsupported companion action.",
	INVALID_SLOT = "Invalid companion slot selected.",
	CREATURE_NOT_OWNED = "You do not own that creature.",
	CREATURE_ALREADY_ASSIGNED = "That creature is already assigned to another slot.",
	SLOT_OCCUPIED = "That companion slot is already occupied.",
	RATE_LIMITED = "Too many requests. Please wait a moment.",
	DUPLICATE_REQUEST = "Duplicate request ignored.",
	REQUEST_IN_FLIGHT = "A companion update is already in progress.",
}

local function getOrCreateRemoteEvent(parent: Instance, name: string): RemoteEvent
	local existing = parent:FindFirstChild(name)
	if existing then
		if existing:IsA("RemoteEvent") then
			return existing
		end
		existing:Destroy()
	end

	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = parent
	return remote
end

local function isValidPlayer(player: any): boolean
	return typeof(player) == "Instance" and player:IsA("Player") and player.Parent ~= nil
end

local function getUserId(player: any): number?
	if type(player) == "table" and type(player.UserId) == "number" then
		return player.UserId
	end
	if typeof(player) == "Instance" and player:IsA("Player") then
		return player.UserId
	end
	return nil
end

local function checkRateLimit(userId: number, now: number): boolean
	local list = requestTimestamps[userId]
	if not list then
		list = {}
		requestTimestamps[userId] = list
	end

	local cutoff = now - RATE_LIMIT_WINDOW_SECONDS
	local writeIndex = 1
	for readIndex = 1, #list do
		if list[readIndex] >= cutoff then
			list[writeIndex] = list[readIndex]
			writeIndex += 1
		end
	end
	for i = writeIndex, #list do
		list[i] = nil
	end

	if #list >= MAX_REQUESTS_PER_WINDOW then
		return false
	end

	table.insert(list, now)
	return true
end

local function isDuplicateRequestId(userId: number, requestId: string): boolean
	local seen = processedRequestIds[userId]
	return seen ~= nil and seen[requestId] == true
end

local function recordRequestId(userId: number, requestId: string)
	local seen = processedRequestIds[userId]
	if not seen then
		seen = {}
		processedRequestIds[userId] = seen
	end

	local order = processedRequestOrder[userId]
	if not order then
		order = {}
		processedRequestOrder[userId] = order
	end

	seen[requestId] = true
	table.insert(order, requestId)

	while #order > PROCESSED_CACHE_SIZE do
		local oldest = table.remove(order, 1)
		if oldest then
			seen[oldest] = nil
		end
	end
end

local function makeActionFailure(
	errorCode: string,
	action: string?,
	slot: number?,
	slotsSnapshot: { [number]: string? }?
): { [string]: any }
	return {
		Success = false,
		Action = action,
		Slot = slot,
		ActiveCompanionSlots = slotsSnapshot or {},
		ErrorCode = errorCode,
		ErrorMessage = FRIENDLY_ERROR_MESSAGES[errorCode] or "Companion update failed.",
		ServerTime = os.time(),
	}
end

function CollectionNetworkService.ResetTestRequestState(userId: number?)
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

function CollectionNetworkService.BuildCollectionSnapshot(player: Player): { [string]: any }
	local ownedMap = CreatureCollectionService.GetOwnedCreatures(player)
	local slots = CreatureCollectionService.GetActiveCompanionSlots(player)

	if not ownedMap or not slots then
		return {
			Success = false,
			Creatures = {},
			ActiveCompanionSlots = {},
			ErrorCode = "SESSION_INACTIVE",
			ErrorMessage = FRIENDLY_ERROR_MESSAGES.SESSION_INACTIVE,
			ServerTime = os.time(),
		}
	end

	local creatureList: { Types.CreatureInstance } = {}
	for _, instance in pairs(ownedMap) do
		table.insert(creatureList, instance)
	end

	return {
		Success = true,
		Creatures = creatureList,
		ActiveCompanionSlots = slots,
		ServerTime = os.time(),
	}
end

function CollectionNetworkService.HandleCollectionRequest(player: Player): { [string]: any }
	local userId = getUserId(player)
	if not userId then
		return {
			Success = false,
			Creatures = {},
			ActiveCompanionSlots = {},
			ErrorCode = "INVALID_REQUEST",
			ErrorMessage = FRIENDLY_ERROR_MESSAGES.INVALID_REQUEST,
			ServerTime = os.time(),
		}
	end

	if not checkRateLimit(userId, os.clock()) then
		return {
			Success = false,
			Creatures = {},
			ActiveCompanionSlots = {},
			ErrorCode = "RATE_LIMITED",
			ErrorMessage = FRIENDLY_ERROR_MESSAGES.RATE_LIMITED,
			ServerTime = os.time(),
		}
	end

	return CollectionNetworkService.BuildCollectionSnapshot(player)
end

function CollectionNetworkService.HandleCompanionAction(player: Player, payload: any): { [string]: any }
	local userId = getUserId(player)
	if not userId then
		return makeActionFailure("INVALID_REQUEST", nil, nil, nil)
	end

	if type(payload) ~= "table" then
		return makeActionFailure("INVALID_REQUEST", nil, nil, nil)
	end

	local action = payload.Action
	if action ~= "Assign" and action ~= "Unassign" then
		return makeActionFailure("INVALID_ACTION", nil, nil, nil)
	end

	local slot = payload.Slot
	if type(slot) ~= "number" or slot ~= math.floor(slot) or slot < 1 or slot > GameConfig.DefaultActiveCompanionSlots then
		return makeActionFailure("INVALID_SLOT", action, nil, nil)
	end

	local requestId = payload.RequestId
	if type(requestId) ~= "string" or #requestId == 0 or #requestId > 64 or string.match(requestId, "%S") == nil then
		return makeActionFailure("INVALID_REQUEST", action, slot, nil)
	end

	if inFlightRequests[userId] then
		return makeActionFailure("REQUEST_IN_FLIGHT", action, slot, nil)
	end

	if isDuplicateRequestId(userId, requestId) then
		return makeActionFailure("DUPLICATE_REQUEST", action, slot, nil)
	end

	if not checkRateLimit(userId, os.clock()) then
		return makeActionFailure("RATE_LIMITED", action, slot, nil)
	end

	inFlightRequests[userId] = true
	local ok, response = pcall(function(): { [string]: any }
		if action == "Assign" then
			local uniqueId = payload.UniqueId
			if type(uniqueId) ~= "string" or #uniqueId == 0 or #uniqueId > 64 or string.match(uniqueId, "%S") == nil then
				return makeActionFailure("INVALID_REQUEST", action, slot, CreatureCollectionService.GetActiveCompanionSlots(player))
			end

			local replaceOccupied = payload.ReplaceOccupied
			if replaceOccupied ~= nil and type(replaceOccupied) ~= "boolean" then
				return makeActionFailure("INVALID_REQUEST", action, slot, CreatureCollectionService.GetActiveCompanionSlots(player))
			end

			local success, errCode = CreatureCollectionService.AssignCompanion(player, uniqueId, slot, replaceOccupied == true)
			local slotsSnapshot = CreatureCollectionService.GetActiveCompanionSlots(player)
			if not success then
				return makeActionFailure(errCode or "INVALID_REQUEST", action, slot, slotsSnapshot)
			end

			recordRequestId(userId, requestId)
			return {
				Success = true,
				Action = action,
				Slot = slot,
				UniqueId = uniqueId,
				ActiveCompanionSlots = slotsSnapshot or {},
				ServerTime = os.time(),
			}
		else
			local success, errCode = CreatureCollectionService.UnassignCompanion(player, slot)
			local slotsSnapshot = CreatureCollectionService.GetActiveCompanionSlots(player)
			if not success then
				return makeActionFailure(errCode or "INVALID_REQUEST", action, slot, slotsSnapshot)
			end

			recordRequestId(userId, requestId)
			return {
				Success = true,
				Action = action,
				Slot = slot,
				ActiveCompanionSlots = slotsSnapshot or {},
				ServerTime = os.time(),
			}
		end
	end)
	inFlightRequests[userId] = nil

	if not ok then
		Logger.Error(SCOPE, "CompanionAction error for UserId %d: %s", userId, tostring(response))
		return makeActionFailure("INVALID_REQUEST", action, slot, nil)
	end

	return response
end

function CollectionNetworkService.PushSnapshotToPlayer(player: Player)
	if not collectionSyncRemote or not isValidPlayer(player) then
		return
	end
	local snapshot = CollectionNetworkService.BuildCollectionSnapshot(player)
	if snapshot.Success and isValidPlayer(player) then
		collectionSyncRemote:FireClient(player, snapshot)
	end
end

function CollectionNetworkService:Init()
	local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotesFolder then
		local folder = Instance.new("Folder")
		folder.Name = "Remotes"
		folder.Parent = ReplicatedStorage
		remotesFolder = folder
	end

	collectionRequestRemote = getOrCreateRemoteEvent(remotesFolder :: Instance, RemoteNames.CollectionRequest)
	collectionSyncRemote = getOrCreateRemoteEvent(remotesFolder :: Instance, RemoteNames.CollectionSync)
	companionActionRequestRemote = getOrCreateRemoteEvent(remotesFolder :: Instance, RemoteNames.CompanionActionRequest)
	companionActionResultRemote = getOrCreateRemoteEvent(remotesFolder :: Instance, RemoteNames.CompanionActionResult)

	Logger.Info(SCOPE, "CollectionNetworkService remotes initialized.")
end

function CollectionNetworkService:Start()
	if collectionRequestRemote and collectionSyncRemote then
		local syncRemote = collectionSyncRemote
		table.insert(
			connections,
			collectionRequestRemote.OnServerEvent:Connect(function(player: Player)
				if not isValidPlayer(player) then
					return
				end
				local snapshot = CollectionNetworkService.HandleCollectionRequest(player)
				if isValidPlayer(player) then
					syncRemote:FireClient(player, snapshot)
				end
			end)
		)
	end

	if companionActionRequestRemote and companionActionResultRemote then
		local resultRemote = companionActionResultRemote
		table.insert(
			connections,
			companionActionRequestRemote.OnServerEvent:Connect(function(player: Player, payload: any)
				if not isValidPlayer(player) then
					return
				end
				local response = CollectionNetworkService.HandleCompanionAction(player, payload)
				if isValidPlayer(player) then
					resultRemote:FireClient(player, response)
				end
			end)
		)
	end

	table.insert(
		connections,
		Players.PlayerRemoving:Connect(function(player: Player)
			CollectionNetworkService.ResetTestRequestState(player.UserId)
		end)
	)

	Logger.Info(SCOPE, "CollectionNetworkService listening for collection & companion requests.")
end

return CollectionNetworkService
