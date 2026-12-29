--!strict
--[[
	CollectionNetworkClient.luau
	Client-side network wrapper for creature collection retrieval and companion management.
	Validates incoming server payloads before forwarding to CollectionController.
]]

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Network = Shared:WaitForChild("Network")

local Types = require(Shared:WaitForChild("Types"))
local RemoteNames = require(Network:WaitForChild("RemoteNames"))

export type CollectionSyncPayload = {
	Success: boolean,
	Creatures: { Types.CreatureInstance },
	ActiveCompanionSlots: { [number]: string? },
	ServerTime: number,
	ErrorCode: string?,
	ErrorMessage: string?,
}

export type CompanionActionPayload = {
	Success: boolean,
	Action: string?,
	Slot: number?,
	UniqueId: string?,
	ActiveCompanionSlots: { [number]: string? },
	ServerTime: number,
	ErrorCode: string?,
	ErrorMessage: string?,
}

local CollectionNetworkClient = {}

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local collectionRequestRemote = remotesFolder:WaitForChild(RemoteNames.CollectionRequest) :: RemoteEvent
local collectionSyncRemote = remotesFolder:WaitForChild(RemoteNames.CollectionSync) :: RemoteEvent
local companionActionRequestRemote = remotesFolder:WaitForChild(RemoteNames.CompanionActionRequest) :: RemoteEvent
local companionActionResultRemote = remotesFolder:WaitForChild(RemoteNames.CompanionActionResult) :: RemoteEvent

local connections: { RBXScriptConnection } = {}

local function isValidCreatureInstance(item: any): boolean
	return type(item) == "table"
		and type(item.UniqueId) == "string"
		and type(item.DefinitionId) == "string"
		and type(item.Level) == "number"
		and type(item.Experience) == "number"
		and type(item.CreatedAt) == "number"
end

local function isValidCollectionSyncPayload(data: any): boolean
	if type(data) ~= "table" or type(data.Success) ~= "boolean" then
		return false
	end
	if data.Success then
		if type(data.Creatures) ~= "table" or type(data.ActiveCompanionSlots) ~= "table" then
			return false
		end
		for _, item in ipairs(data.Creatures) do
			if not isValidCreatureInstance(item) then
				return false
			end
		end
	end
	return true
end

local function isValidCompanionActionPayload(data: any): boolean
	return type(data) == "table"
		and type(data.Success) == "boolean"
		and type(data.ActiveCompanionSlots) == "table"
end

function CollectionNetworkClient.RequestCollection()
	collectionRequestRemote:FireServer()
end

function CollectionNetworkClient.SendAssignCompanion(uniqueId: string, slot: number, replaceOccupied: boolean?): string
	local requestId = HttpService:GenerateGUID(false)
	companionActionRequestRemote:FireServer({
		Action = "Assign",
		UniqueId = uniqueId,
		Slot = slot,
		ReplaceOccupied = replaceOccupied == true,
		RequestId = requestId,
	})
	return requestId
end

function CollectionNetworkClient.SendUnassignCompanion(slot: number): string
	local requestId = HttpService:GenerateGUID(false)
	companionActionRequestRemote:FireServer({
		Action = "Unassign",
		Slot = slot,
		RequestId = requestId,
	})
	return requestId
end

function CollectionNetworkClient.Connect(
	onCollectionSync: (CollectionSyncPayload) -> (),
	onCompanionResult: (CompanionActionPayload) -> ()
)
	CollectionNetworkClient.Disconnect()

	table.insert(
		connections,
		collectionSyncRemote.OnClientEvent:Connect(function(payload: any)
			if isValidCollectionSyncPayload(payload) then
				onCollectionSync(payload :: CollectionSyncPayload)
			else
				onCollectionSync({
					Success = false,
					Creatures = {},
					ActiveCompanionSlots = {},
					ServerTime = os.time(),
					ErrorCode = "UNEXPECTED_RESPONSE",
					ErrorMessage = "Received an unexpected collection response from the server.",
				})
			end
		end)
	)

	table.insert(
		connections,
		companionActionResultRemote.OnClientEvent:Connect(function(payload: any)
			if isValidCompanionActionPayload(payload) then
				onCompanionResult(payload :: CompanionActionPayload)
			else
				onCompanionResult({
					Success = false,
					ActiveCompanionSlots = {},
					ServerTime = os.time(),
					ErrorCode = "UNEXPECTED_RESPONSE",
					ErrorMessage = "Received an unexpected companion response from the server.",
				})
			end
		end)
	)
end

function CollectionNetworkClient.Disconnect()
	for _, conn in ipairs(connections) do
		conn:Disconnect()
	end
	table.clear(connections)
end

return CollectionNetworkClient
