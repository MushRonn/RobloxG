--!strict
--[[
	DiagnoseCompanionRuntime.server.luau
	Temporary Studio Server Command Bar diagnostic for Task 012 follow-up.
	Records real-time HumanoidRootPart, Dewdrop/Mossling RootPart, Body part,
	target offset, distance, parenting, and visibility over 10 seconds while
	walking and running in Play Solo.

	Usage:
	1. Start Play Solo in Roblox Studio with Mossling and Dewdrop equipped.
	2. Paste this script into the Server Command Bar and press Enter.
	3. Walk and run forward for 10 seconds while watching Output.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CompanionConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("CompanionConfig"))

local player = Players:GetPlayers()[1]
if not player then
	warn("[Diag] No player found in Players.")
	return
end

local activeCompanions = Workspace:FindFirstChild(CompanionConfig.RuntimeWorkspaceFolderName)
local playerFolder = if activeCompanions then activeCompanions:FindFirstChild("Player_" .. player.UserId) else nil

if not playerFolder then
	warn("[Diag] No ActiveCompanions folder found for player:", player.Name)
	return
end

print("[Diag] Starting 10s runtime trace (walk/run forward now)...")

local DURATION = 10.0
local INTERVAL = 0.25
local elapsed = 0.0
local prevHrpPos: Vector3? = nil

while elapsed < DURATION and player.Parent ~= nil do
	local char = player.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil

	if hrp then
		local moveDir = Vector3.zero
		if prevHrpPos then
			local delta = hrp.Position - prevHrpPos
			if delta.Magnitude > 0.01 then
				moveDir = delta.Unit
			end
		end
		prevHrpPos = hrp.Position

		for _, model in ipairs(playerFolder:GetChildren()) do
			if model:IsA("Model") then
				local slotStr = string.match(model.Name, "^Slot_(%d+)_")
				local slotNum = tonumber(slotStr) or 1
				local rootPart = model.PrimaryPart or model:FindFirstChild("RootPart", true) :: BasePart?
				local bodyPart = model:FindFirstChild(
					if string.find(model.Name, "Dewdrop", 1, true) then "Dewdrop_Body"
					elseif string.find(model.Name, "Mossling", 1, true) then "Mossling_Body"
					else "Cindervix_Body",
					true
				) :: BasePart?

				local desiredTarget = hrp.CFrame:PointToWorldSpace(CompanionConfig.GetSlotOffset(slotNum))
				if rootPart and rootPart:IsA("BasePart") then
					local actualPos = rootPart.Position
					local distToPlayer = (actualPos - hrp.Position).Magnitude
					local distToDesired = (actualPos - desiredTarget).Magnitude
					local bodyOffset = if bodyPart then (bodyPart.Position - actualPos).Magnitude else -1
					local bodyVisible = if bodyPart then (bodyPart.Transparency < 1 and bodyPart:IsDescendantOf(Workspace)) else false

					print(string.format(
						"[Diag t=%.2f] %s | HRP=(%.1f,%.1f,%.1f) MoveDir=(%.2f,%.2f,%.2f) | Root=(%.1f,%.1f,%.1f) Desired=(%.1f,%.1f,%.1f) | DistPlayer=%.2f DistDesired=%.2f | BodyDelta=%.2f Parented=%s Visible=%s",
						elapsed,
						model.Name,
						hrp.Position.X, hrp.Position.Y, hrp.Position.Z,
						moveDir.X, moveDir.Y, moveDir.Z,
						actualPos.X, actualPos.Y, actualPos.Z,
						desiredTarget.X, desiredTarget.Y, desiredTarget.Z,
						distToPlayer,
						distToDesired,
						bodyOffset,
						tostring(model.Parent == playerFolder),
						tostring(bodyVisible)
					))
				else
					warn(string.format("[Diag t=%.2f] %s has NO RootPart!", elapsed, model.Name))
				end
			end
		end
	end

	task.wait(INTERVAL)
	elapsed += INTERVAL
end

print("[Diag] Trace complete.")
