--!strict
--[[
	WorldService.luau
	Verifies core Workspace organization for shared world, player plots, and events.
	Ensures a minimal anchored floor platform and SpawnLocation exist so characters
	do not fall into the void on join or respawn.
]]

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

local function ensureFallbackFloor(worldFolder: Instance)
	local existingFloor = worldFolder:FindFirstChild("SpawnPlatform") or Workspace:FindFirstChild("Baseplate")
	if existingFloor and existingFloor:IsA("BasePart") then
		existingFloor.Anchored = true
		existingFloor.CanCollide = true
		return
	end

	local platform = Instance.new("Part")
	platform.Name = "SpawnPlatform"
	platform.Size = Vector3.new(256, 4, 256)
	platform.Position = Vector3.new(0, -2, 0) -- Top surface sits at Y = 0
	platform.Anchored = true
	platform.CanCollide = true
	platform.Material = Enum.Material.SmoothPlastic
	platform.Color = Color3.fromRGB(115, 148, 102)
	platform.TopSurface = Enum.SurfaceType.Smooth
	platform.BottomSurface = Enum.SurfaceType.Smooth
	platform.Parent = worldFolder

	Logger.Info(SCOPE, "Created anchored fallback SpawnPlatform in Workspace.World (top at Y=0).")
end

local function ensureSpawnLocation(worldFolder: Instance)
	local existingSpawn = Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if existingSpawn then
		existingSpawn.Anchored = true
		existingSpawn.CanCollide = true
		existingSpawn.Neutral = true
		return
	end

	local spawnLocation = Instance.new("SpawnLocation")
	spawnLocation.Name = "DefaultSpawnLocation"
	spawnLocation.Size = Vector3.new(12, 1, 12)
	spawnLocation.Position = Vector3.new(0, 0.5, 0) -- Rests directly on top of Y = 0 platform
	spawnLocation.Anchored = true
	spawnLocation.CanCollide = true
	spawnLocation.Neutral = true
	spawnLocation.Duration = 0
	spawnLocation.Material = Enum.Material.SmoothPlastic
	spawnLocation.Color = Color3.fromRGB(220, 220, 220)
	spawnLocation.TopSurface = Enum.SurfaceType.Smooth
	spawnLocation.Parent = worldFolder

	Logger.Info(SCOPE, "Created anchored DefaultSpawnLocation in Workspace.World at (0, 0.5, 0).")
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
	ensureFallbackFloor(worldFolder)
	ensureSpawnLocation(worldFolder)

	Logger.Info(SCOPE, "Workspace world containers and spawn safety verified.")
end

return WorldService
