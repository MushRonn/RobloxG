--!strict
--[[
	CompanionAnimationController.luau
	Client-side visual companion animator.
	Watches Workspace.ActiveCompanions, converts local WeldConstraints to Motor6Ds
	via CompanionRigUtil, and drives Idle/Walk/Run procedural animations on RenderStepped.
	Zero server Heartbeat overhead, zero unpublished animation IDs, visual-only.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Utilities = Shared:WaitForChild("Utilities")

local CompanionConfig = require(Config:WaitForChild("CompanionConfig"))
local CompanionAnimationConfig = require(Config:WaitForChild("CompanionAnimationConfig"))
local CompanionRigUtil = require(Utilities:WaitForChild("CompanionRigUtil"))

local CompanionAnimationController = {}

local activeRigs: { [Model]: CompanionRigUtil.CompanionRigState } = {}
local connections: { RBXScriptConnection } = {}
local folderConnections: { [Instance]: { RBXScriptConnection } } = {}
local renderConn: RBXScriptConnection? = nil
local isRunning = false

local function disconnectFolder(folder: Instance)
	local conns = folderConnections[folder]
	if conns then
		for _, conn in ipairs(conns) do
			conn:Disconnect()
		end
		folderConnections[folder] = nil
	end
end

local function unregisterModel(model: Model)
	local rig = activeRigs[model]
	if rig then
		CompanionRigUtil.ResetRigPose(rig)
		activeRigs[model] = nil
	end
	disconnectFolder(model)
end

local function registerCompanionModel(model: Instance)
	if not model:IsA("Model") then
		return
	end
	if activeRigs[model] then
		return
	end

	-- Wait briefly for replicated children if RootPart hasn't arrived yet
	if not model.PrimaryPart and not model:FindFirstChild("RootPart", true) then
		task.defer(function()
			if not isRunning or model.Parent == nil or activeRigs[model] then
				return
			end
			local rig = CompanionRigUtil.SetupRig(model)
			if rig then
				activeRigs[model] = rig
			end
		end)
	else
		local rig = CompanionRigUtil.SetupRig(model)
		if rig then
			activeRigs[model] = rig
		end
	end

	local ancestryConn = model.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			unregisterModel(model)
		end
	end)
	folderConnections[model] = { ancestryConn }
end

local function watchPlayerFolder(playerFolder: Instance)
	if not playerFolder:IsA("Folder") or folderConnections[playerFolder] then
		return
	end

	for _, child in ipairs(playerFolder:GetChildren()) do
		registerCompanionModel(child)
	end

	local conns: { RBXScriptConnection } = {}
	table.insert(
		conns,
		playerFolder.ChildAdded:Connect(function(child)
			registerCompanionModel(child)
		end)
	)
	table.insert(
		conns,
		playerFolder.ChildRemoved:Connect(function(child)
			if child:IsA("Model") then
				unregisterModel(child)
			end
		end)
	)
	table.insert(
		conns,
		playerFolder.AncestryChanged:Connect(function(_, parent)
			if parent == nil then
				for _, child in ipairs(playerFolder:GetChildren()) do
					if child:IsA("Model") then
						unregisterModel(child)
					end
				end
				disconnectFolder(playerFolder)
			end
		end)
	)
	folderConnections[playerFolder] = conns
end

local function watchActiveCompanionsRoot(rootFolder: Instance)
	for _, child in ipairs(rootFolder:GetChildren()) do
		watchPlayerFolder(child)
	end

	table.insert(
		connections,
		rootFolder.ChildAdded:Connect(function(child)
			watchPlayerFolder(child)
		end)
	)
end

local function getCameraOrPlayerPosition(): Vector3?
	local cam = Workspace.CurrentCamera
	if cam then
		return cam.CFrame.Position
	end
	local localPlayer = Players.LocalPlayer
	local char = if localPlayer then localPlayer.Character else nil
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if hrp and hrp:IsA("BasePart") then
		return hrp.Position
	end
	return nil
end

function CompanionAnimationController.GetActiveRigCount(): number
	local count = 0
	for _ in pairs(activeRigs) do
		count += 1
	end
	return count
end

function CompanionAnimationController.Start()
	if isRunning then
		return
	end
	isRunning = true

	local existingRoot = Workspace:FindFirstChild(CompanionConfig.RuntimeWorkspaceFolderName)
	if existingRoot then
		watchActiveCompanionsRoot(existingRoot)
	else
		table.insert(
			connections,
			Workspace.ChildAdded:Connect(function(child)
				if child.Name == CompanionConfig.RuntimeWorkspaceFolderName then
					watchActiveCompanionsRoot(child)
				end
			end)
		)
	end

	renderConn = RunService.RenderStepped:Connect(function(dt: number)
		local viewerPos = getCameraOrPlayerPosition()
		local maxDist = CompanionAnimationConfig.MaxAnimationDistance

		for model, rig in pairs(activeRigs) do
			if model.Parent == nil or rig.RootPart.Parent == nil then
				unregisterModel(model)
				continue
			end

			if viewerPos and (rig.RootPart.Position - viewerPos).Magnitude > maxDist then
				continue
			end

			CompanionRigUtil.UpdateRig(rig, dt)
		end
	end)
end

function CompanionAnimationController.Stop()
	isRunning = false
	if renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end
	for _, conn in ipairs(connections) do
		conn:Disconnect()
	end
	table.clear(connections)

	for inst in pairs(folderConnections) do
		disconnectFolder(inst)
	end
	table.clear(folderConnections)

	for model, rig in pairs(activeRigs) do
		CompanionRigUtil.ResetRigPose(rig)
		activeRigs[model] = nil
	end
	table.clear(activeRigs)
end

return CompanionAnimationController
