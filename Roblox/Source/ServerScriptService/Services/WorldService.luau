--!strict
--[[
	WorldService.luau
	Verifies core Workspace organization for shared world, player plots, and events.
	Ensures a minimal anchored floor platform and SpawnLocation exist so characters
	do not fall into the void on join or respawn.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Logger = require(Shared:WaitForChild("Utilities"):WaitForChild("Logger"))

local WorldService = {
	Name = "WorldService",
}

local SCOPE = "WorldService"
local REQUIRED_WORKSPACE_FOLDERS = {
	"World",
	"PlayerPlots",
	"EventLocations",
}

local function ensureFallbackFloor(worldFolder: Instance): BasePart
	local existingFloor = worldFolder:FindFirstChild("SpawnPlatform") or Workspace:FindFirstChild("Baseplate")
	if existingFloor and existingFloor:IsA("BasePart") then
		existingFloor.Anchored = true
		existingFloor.CanCollide = true
		return existingFloor
	end

	local platform = Instance.new("Part")
	platform.Name = "SpawnPlatform"
	platform.Size = Vector3.new(256, 4, 256)
	platform.CFrame = CFrame.new(0, -2, 0) -- Top surface sits at Y = 0
	platform.Anchored = true
	platform.CanCollide = true
	platform.Material = Enum.Material.SmoothPlastic
	platform.Color = Color3.fromRGB(115, 148, 102)
	platform.TopSurface = Enum.SurfaceType.Smooth
	platform.BottomSurface = Enum.SurfaceType.Smooth
	platform.Parent = worldFolder

	Logger.Info(SCOPE, "Created anchored fallback SpawnPlatform in Workspace.World (top at Y=0).")
	return platform
end

local activeSpawnLocation: SpawnLocation? = nil

local function ensureSpawnLocation(worldFolder: Instance, platform: BasePart): SpawnLocation
	local spawnSize = Vector3.new(12, 1, 12)
	local topY = platform.Position.Y + (platform.Size.Y * 0.5)
	local centeredCFrame = CFrame.new(platform.Position.X, topY + (spawnSize.Y * 0.5), platform.Position.Z)

	local existingSpawn = Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if existingSpawn then
		existingSpawn.Size = spawnSize
		existingSpawn.CFrame = centeredCFrame
		existingSpawn.Anchored = true
		existingSpawn.CanCollide = true
		existingSpawn.Neutral = true
		existingSpawn.Duration = 0
		return existingSpawn
	end

	local spawnLocation = Instance.new("SpawnLocation")
	spawnLocation.Name = "DefaultSpawnLocation"
	spawnLocation.Size = spawnSize
	spawnLocation.CFrame = centeredCFrame
	spawnLocation.Anchored = true
	spawnLocation.CanCollide = true
	spawnLocation.Neutral = true
	spawnLocation.Duration = 0
	spawnLocation.Material = Enum.Material.SmoothPlastic
	spawnLocation.Color = Color3.fromRGB(220, 220, 220)
	spawnLocation.TopSurface = Enum.SurfaceType.Smooth
	spawnLocation.Parent = worldFolder

	Logger.Info(
		SCOPE,
		"Created centered DefaultSpawnLocation (12x1x12) at (%.2f, %.2f, %.2f).",
		centeredCFrame.Position.X,
		centeredCFrame.Position.Y,
		centeredCFrame.Position.Z
	)
	return spawnLocation
end

local function centerCharacterOnSpawn(character: Model)
	local spawnLocation = activeSpawnLocation
	if not spawnLocation then
		return
	end

	local rootPart = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	if not rootPart then
		return
	end

	task.defer(function()
		if rootPart.Parent and spawnLocation.Parent then
			local pos = rootPart.Position
			rootPart.CFrame = CFrame.new(spawnLocation.Position.X, pos.Y, spawnLocation.Position.Z)
		end
	end)
end

function WorldService:Init()
	for _, folderName in ipairs(REQUIRED_WORKSPACE_FOLDERS) do
		local existing = Workspace:FindFirstChild(folderName)
		if not existing then
			local folder = Instance.new("Folder")
			folder.Name = folderName
			folder.Parent = Workspace
			Logger.Warn(SCOPE, "Created missing Workspace folder '%s'.", folderName)
		end
	end

	local worldFolder = Workspace:WaitForChild("World")
	local platform = ensureFallbackFloor(worldFolder)
	activeSpawnLocation = ensureSpawnLocation(worldFolder, platform)

	Logger.Info(SCOPE, "Workspace world containers and centered spawn verified.")
end

function WorldService:Start()
	local function hookPlayer(player: Player)
		player.CharacterAdded:Connect(centerCharacterOnSpawn)
		if player.Character then
			centerCharacterOnSpawn(player.Character)
		end
	end

	Players.PlayerAdded:Connect(hookPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		hookPlayer(player)
	end
end

return WorldService
