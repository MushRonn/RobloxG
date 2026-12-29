--!strict
--[[
	CompanionService.luau
	Server-authoritative companion spawning, lifecycle management, and smooth formation following.
	- Reads assigned slots exclusively from CreatureCollectionService.
	- Clones validated creature templates from ServerStorage/Assets/Creatures/<DefinitionId>.
	- Never creates placeholder geometry for creatures without models.
	- Drives all active companions from a single throttled Heartbeat update loop.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local CreatureData = Shared:WaitForChild("CreatureData")
local Utilities = Shared:WaitForChild("Utilities")

local CompanionConfig = require(Config:WaitForChild("CompanionConfig"))
local CreatureRegistry = require(CreatureData:WaitForChild("CreatureRegistry"))
local Logger = require(Utilities:WaitForChild("Logger"))

local ServicesFolder = ServerScriptService:WaitForChild("Services")
local PlayerSessionService = require(ServicesFolder:WaitForChild("PlayerSessionService"))
local CreatureCollectionService = require(ServicesFolder:WaitForChild("CreatureCollectionService"))

export type SpawnedCompanionRecord = {
	Slot: number,
	UniqueId: string,
	DefinitionId: string,
	Model: Model,
	RootPart: BasePart,
	RootHalfHeight: number,
}

type PlayerCompanionState = {
	Player: Player,
	Folder: Folder,
	Slots: { [number]: SpawnedCompanionRecord? },
	CharacterConn: RBXScriptConnection?,
}

local CompanionService = {
	Name = "CompanionService",
}

local SCOPE = "CompanionService"

local playerStates: { [number]: PlayerCompanionState } = {}
local serviceConnections: { RBXScriptConnection } = {}
local heartbeatConn: RBXScriptConnection? = nil
local heartbeatAccumulator = 0
local missingTemplateWarned: { [string]: boolean } = {}

local testWorldParent: Instance? = nil
local testTemplateResolver: ((string) -> Model?)? = nil

function CompanionService.SetTestWorldParent(parent: Instance?)
	testWorldParent = parent
end

function CompanionService.SetTestTemplateResolver(resolver: ((string) -> Model?)?)
	testTemplateResolver = resolver
end

local function getWorldRoot(): Folder
	if testWorldParent then
		local existing = testWorldParent:FindFirstChild(CompanionConfig.RuntimeWorkspaceFolderName)
		if existing and existing:IsA("Folder") then
			return existing
		end
		local folder = Instance.new("Folder")
		folder.Name = CompanionConfig.RuntimeWorkspaceFolderName
		folder.Parent = testWorldParent
		return folder
	end

	local existing = Workspace:FindFirstChild(CompanionConfig.RuntimeWorkspaceFolderName)
	if existing and existing:IsA("Folder") then
		return existing
	end

	local folder = Instance.new("Folder")
	folder.Name = CompanionConfig.RuntimeWorkspaceFolderName
	folder.Parent = Workspace
	return folder
end

local function resolveTemplate(definitionId: string): Model?
	if testTemplateResolver then
		return testTemplateResolver(definitionId)
	end

	local current: Instance = ServerStorage
	for _, folderName in ipairs(CompanionConfig.AssetFolderPath) do
		local nextFolder = current:FindFirstChild(folderName)
		if not nextFolder then
			return nil
		end
		current = nextFolder
	end

	local template = current:FindFirstChild(definitionId)
	if template and template:IsA("Model") then
		return template
	end
	return nil
end

local function resolveRootPart(model: Model): BasePart?
	if model.PrimaryPart and model.PrimaryPart:IsA("BasePart") then
		return model.PrimaryPart
	end
	local found = model:FindFirstChild("RootPart", true)
	if found and found:IsA("BasePart") then
		model.PrimaryPart = found
		return found
	end
	return nil
end

local function configureClonedAssembly(clone: Model, rootPart: BasePart)
	for _, desc in ipairs(clone:GetDescendants()) do
		if desc:IsA("BasePart") then
			if desc == rootPart then
				desc.Anchored = true
				desc.CanCollide = false
				desc.CanTouch = false
				desc.CanQuery = true
				desc.Massless = false
				desc.Transparency = 1
				desc.CastShadow = false
			else
				desc.Anchored = false
				desc.CanCollide = false
				desc.CanTouch = false
				desc.Massless = true
			end
		end
	end
end

local function getCharacterRootPart(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp
	end
	return character.PrimaryPart
end

local function computeFormationTargetCFrame(player: Player, slot: number, rootHalfHeight: number): (CFrame?, boolean)
	local hrp = getCharacterRootPart(player)
	if not hrp then
		return nil, false
	end

	local offset = CompanionConfig.GetSlotOffset(slot)
	local targetPos = hrp.CFrame:PointToWorldSpace(offset)
	local hasGroundHit = false

	-- Grounding raycast (only when running in Workspace)
	if not testWorldParent then
		local rayOrigin = Vector3.new(targetPos.X, hrp.Position.Y + CompanionConfig.GroundRaycastHeightOffset, targetPos.Z)
		local rayDir = Vector3.new(0, -CompanionConfig.GroundRaycastDistance, 0)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local filterList: { Instance } = { getWorldRoot() }
		if player.Character then
			table.insert(filterList, player.Character)
		end
		params.FilterDescendantsInstances = filterList

		local result = Workspace:Raycast(rayOrigin, rayDir, params)
		if result then
			targetPos = Vector3.new(targetPos.X, result.Position.Y + rootHalfHeight, targetPos.Z)
			hasGroundHit = true
		else
			targetPos = Vector3.new(targetPos.X, hrp.Position.Y - 2.0 + rootHalfHeight, targetPos.Z)
		end
	else
		-- In isolated test containers, follow character vertical baseline with rootHalfHeight
		targetPos = Vector3.new(targetPos.X, hrp.Position.Y - 2.0 + rootHalfHeight, targetPos.Z)
	end

	local lookDir = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z)
	if lookDir.Magnitude < 0.01 then
		lookDir = Vector3.new(0, 0, -1)
	else
		lookDir = lookDir.Unit
	end

	return CFrame.lookAt(targetPos, targetPos + lookDir), hasGroundHit
end

local function getOrCreatePlayerState(player: Player): PlayerCompanionState
	local userId = player.UserId
	local state = playerStates[userId]
	if state then
		return state
	end

	local worldRoot = getWorldRoot()
	local folderName = string.format("Player_%d", userId)
	local existingFolder = worldRoot:FindFirstChild(folderName)
	local folder: Folder
	if existingFolder and existingFolder:IsA("Folder") then
		folder = existingFolder
	else
		folder = Instance.new("Folder")
		folder.Name = folderName
		folder.Parent = worldRoot
	end

	local newState: PlayerCompanionState = {
		Player = player,
		Folder = folder,
		Slots = {},
		CharacterConn = nil,
	}
	playerStates[userId] = newState
	return newState
end

function CompanionService.DespawnSlot(player: Player, slot: number): boolean
	local state = playerStates[player.UserId]
	if not state then
		return false
	end

	local record = state.Slots[slot]
	if record then
		if record.Model.Parent then
			record.Model:Destroy()
		end
		state.Slots[slot] = nil
		return true
	end

	return false
end

function CompanionService.SpawnSlot(player: Player, slot: number): (boolean, Model?, string?)
	if type(slot) ~= "number" or slot < 1 or slot > CompanionConfig.MaxActiveCompanions or slot ~= math.floor(slot) then
		return false, nil, "INVALID_SLOT"
	end

	local activeSlots = CreatureCollectionService.GetActiveCompanionSlots(player)
	if not activeSlots then
		return false, nil, "SESSION_INACTIVE"
	end

	local uniqueId = activeSlots[slot]
	if type(uniqueId) ~= "string" then
		CompanionService.DespawnSlot(player, slot)
		return false, nil, "SLOT_EMPTY"
	end

	local instance = CreatureCollectionService.GetCreatureByUniqueId(player, uniqueId)
	if not instance then
		CompanionService.DespawnSlot(player, slot)
		return false, nil, "CREATURE_NOT_OWNED"
	end

	local def = CreatureRegistry.GetById(instance.DefinitionId)
	if not def then
		CompanionService.DespawnSlot(player, slot)
		return false, nil, "INVALID_DEFINITION"
	end

	local state = getOrCreatePlayerState(player)

	-- Prevent duplicate spawning if the exact same UniqueId is already active in this slot
	local existing = state.Slots[slot]
	if existing and existing.UniqueId == uniqueId and existing.Model.Parent == state.Folder then
		return true, existing.Model, nil
	end

	-- Ensure same UniqueId is not duplicated in another slot
	for otherSlot = 1, CompanionConfig.MaxActiveCompanions do
		if otherSlot ~= slot then
			local otherRecord = state.Slots[otherSlot]
			if otherRecord and otherRecord.UniqueId == uniqueId then
				CompanionService.DespawnSlot(player, otherSlot)
			end
		end
	end

	-- Clean up previous model in this slot (replacement)
	if existing then
		CompanionService.DespawnSlot(player, slot)
	end

	local template = resolveTemplate(def.Id)
	if not template then
		if not missingTemplateWarned[def.Id] then
			missingTemplateWarned[def.Id] = true
			Logger.Warn(SCOPE, "Missing model template for '%s'; skipping visual spawn (assignment preserved).", def.Id)
		end
		return false, nil, "MISSING_TEMPLATE"
	end

	local clone = template:Clone()
	clone.Name = string.format("Slot_%d_%s", slot, def.Id)

	local rootPart = resolveRootPart(clone)
	if not rootPart then
		clone:Destroy()
		Logger.Warn(SCOPE, "Template '%s' has no valid RootPart/PrimaryPart; cannot spawn.", def.Id)
		return false, nil, "INVALID_TEMPLATE"
	end

	configureClonedAssembly(clone, rootPart)
	local rootHalfHeight = rootPart.Size.Y * 0.5

	local initialCF = computeFormationTargetCFrame(player, slot, rootHalfHeight)
	if initialCF then
		clone:PivotTo(initialCF)
	end

	clone.Parent = state.Folder

	state.Slots[slot] = {
		Slot = slot,
		UniqueId = uniqueId,
		DefinitionId = def.Id,
		Model = clone,
		RootPart = rootPart,
		RootHalfHeight = rootHalfHeight,
	}

	Logger.Debug(SCOPE, "Spawned companion '%s' (UniqueId=%s) in Slot %d for %s (%d).", def.Id, uniqueId, slot, player.Name, player.UserId)
	return true, clone, nil
end

function CompanionService.RefreshSlot(player: Player, slot: number)
	local activeSlots = CreatureCollectionService.GetActiveCompanionSlots(player)
	if not activeSlots or activeSlots[slot] == nil then
		CompanionService.DespawnSlot(player, slot)
		return
	end
	CompanionService.SpawnSlot(player, slot)
end

function CompanionService.RestorePlayerCompanions(player: Player)
	local activeSlots = CreatureCollectionService.GetActiveCompanionSlots(player)
	if not activeSlots then
		return
	end

	for slot = 1, CompanionConfig.MaxActiveCompanions do
		if activeSlots[slot] ~= nil then
			CompanionService.SpawnSlot(player, slot)
		else
			CompanionService.DespawnSlot(player, slot)
		end
	end
end

function CompanionService.RepositionPlayerCompanions(player: Player)
	local state = playerStates[player.UserId]
	if not state then
		CompanionService.RestorePlayerCompanions(player)
		return
	end

	for slot = 1, CompanionConfig.MaxActiveCompanions do
		local record = state.Slots[slot]
		if record and record.Model.Parent then
			local targetCF = computeFormationTargetCFrame(player, slot, record.RootHalfHeight)
			if targetCF then
				record.Model:PivotTo(targetCF)
			end
		end
	end
end

function CompanionService.CleanupPlayer(player: Player)
	local state = playerStates[player.UserId]
	if not state then
		return
	end

	if state.CharacterConn then
		state.CharacterConn:Disconnect()
		state.CharacterConn = nil
	end

	for slot = 1, CompanionConfig.MaxActiveCompanions do
		CompanionService.DespawnSlot(player, slot)
	end

	if state.Folder.Parent then
		state.Folder:Destroy()
	end

	playerStates[player.UserId] = nil
	Logger.Debug(SCOPE, "Cleaned up companions for %s (%d).", player.Name, player.UserId)
end

function CompanionService.GetSpawnedCompanions(player: Player): { [number]: SpawnedCompanionRecord }
	local state = playerStates[player.UserId]
	if not state then
		return {}
	end
	local copy: { [number]: SpawnedCompanionRecord } = {}
	for slot, record in pairs(state.Slots) do
		if record and record.Model.Parent then
			copy[slot] = record
		end
	end
	return copy
end

function CompanionService.GetSpawnedCount(player: Player): number
	local count = 0
	for _ in pairs(CompanionService.GetSpawnedCompanions(player)) do
		count += 1
	end
	return count
end

function CompanionService.ResetTestState()
	for _, state in pairs(playerStates) do
		if state.CharacterConn then
			state.CharacterConn:Disconnect()
		end
		if state.Folder.Parent then
			state.Folder:Destroy()
		end
	end
	table.clear(playerStates)
	table.clear(missingTemplateWarned)
	testWorldParent = nil
	testTemplateResolver = nil
end

local function stepFollowLoop(dt: number)
	local posAlpha = 1 - math.exp(-CompanionConfig.FollowResponsiveness * dt)
	local vertFallbackAlpha = 1 - math.exp(-CompanionConfig.FallbackVerticalFollowRate * dt)
	local rotAlpha = 1 - math.exp(-CompanionConfig.TurnResponsiveness * dt)
	local maxStep = CompanionConfig.MovementSpeed * dt

	for _, state in pairs(playerStates) do
		local player = state.Player
		if player.Parent ~= nil then
			for slot = 1, CompanionConfig.MaxActiveCompanions do
				local record = state.Slots[slot]
				if record and record.Model.Parent then
					local targetCF, hasGroundHit = computeFormationTargetCFrame(player, slot, record.RootHalfHeight)
					if targetCF then
						local currentCF = record.Model:GetPivot()
						local delta = targetCF.Position - currentCF.Position
						local dist = delta.Magnitude

						if dist > CompanionConfig.TeleportThreshold then
							record.Model:PivotTo(targetCF)
						elseif dist > CompanionConfig.IdleStopThreshold then
							local nextX = currentCF.Position.X + (targetCF.Position.X - currentCF.Position.X) * posAlpha
							local nextZ = currentCF.Position.Z + (targetCF.Position.Z - currentCF.Position.Z) * posAlpha
							local yAlpha = if hasGroundHit then posAlpha else vertFallbackAlpha
							local nextY = currentCF.Position.Y + (targetCF.Position.Y - currentCF.Position.Y) * yAlpha

							local nextPos = Vector3.new(nextX, nextY, nextZ)
							local moveVec = nextPos - currentCF.Position
							local horizVec = Vector3.new(moveVec.X, 0, moveVec.Z)
							if horizVec.Magnitude > maxStep then
								local clampedHoriz = horizVec.Unit * maxStep
								nextPos = Vector3.new(
									currentCF.Position.X + clampedHoriz.X,
									nextPos.Y,
									currentCF.Position.Z + clampedHoriz.Z
								)
							end

							local nextRot = currentCF.Rotation:Lerp(targetCF.Rotation, rotAlpha)
							record.Model:PivotTo(CFrame.new(nextPos) * nextRot)
						end
					end
				end
			end
		end
	end
end

function CompanionService.StepFollowForTest(dt: number)
	stepFollowLoop(dt)
end

local function connectCharacterAdded(player: Player)
	local state = getOrCreatePlayerState(player)
	if not state.CharacterConn then
		state.CharacterConn = player.CharacterAdded:Connect(function()
			task.defer(function()
				if player.Parent ~= nil then
					CompanionService.RepositionPlayerCompanions(player)
				end
			end)
		end)
	end
end

function CompanionService.AttachCharacterLifecycleForTest(player: Player)
	connectCharacterAdded(player)
end

local function attachPlayerLifecycle(player: Player)
	connectCharacterAdded(player)

	task.spawn(function()
		local elapsed = 0
		while player.Parent ~= nil and not PlayerSessionService.IsSessionActive(player) do
			if elapsed >= CompanionConfig.SessionReadyMaxWaitSeconds then
				return
			end
			task.wait(CompanionConfig.SessionReadyPollInterval)
			elapsed += CompanionConfig.SessionReadyPollInterval
		end

		if player.Parent ~= nil and PlayerSessionService.IsSessionActive(player) then
			CompanionService.RestorePlayerCompanions(player)
		end
	end)
end

function CompanionService:Init()
	getWorldRoot()
	CreatureCollectionService.SetCompanionSlotChangedListener(function(player: Player, slot: number)
		CompanionService.RefreshSlot(player, slot)
	end)
	Logger.Info(SCOPE, "CompanionService initialized (maxSlots=%d).", CompanionConfig.MaxActiveCompanions)
end

function CompanionService:Start()
	table.insert(
		serviceConnections,
		Players.PlayerAdded:Connect(function(player: Player)
			attachPlayerLifecycle(player)
		end)
	)

	table.insert(
		serviceConnections,
		Players.PlayerRemoving:Connect(function(player: Player)
			CompanionService.CleanupPlayer(player)
		end)
	)

	for _, player in ipairs(Players:GetPlayers()) do
		attachPlayerLifecycle(player)
	end

	if not heartbeatConn then
		heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
			heartbeatAccumulator += dt
			if heartbeatAccumulator < CompanionConfig.UpdateIntervalSeconds then
				return
			end
			local stepDt = heartbeatAccumulator
			heartbeatAccumulator = 0
			stepFollowLoop(stepDt)
		end)
	end

	Logger.Info(SCOPE, "CompanionService started.")
end

return CompanionService
