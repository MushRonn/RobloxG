--!strict
--[[
	WorldService.luau
	Verifies core Workspace organization for shared world, player plots, and events.
	Does not implement plot claiming or world events yet (Milestone 001 foundation).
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

	Logger.Info(SCOPE, "Workspace world containers verified (%s).", table.concat(REQUIRED_WORKSPACE_FOLDERS, ", "))
end

return WorldService
