--!strict
--[[
	CompanionRigUtil.luau
	Reusable Motor6D rigging and procedural animation evaluator for companion models.
	Converts static WeldConstraints into Motor6D joints locally without modifying
	ServerStorage templates or fighting server PivotTo movement.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local CompanionAnimationConfig = require(Config:WaitForChild("CompanionAnimationConfig"))

export type AnimationState = "Idle" | "Walk" | "Run"

export type PartRole =
	"Body"
	| "Head"
	| "LimbLeft"
	| "LimbRight"
	| "DecorLeft"
	| "DecorRight"
	| "Tail"
	| "Eye"
	| "Decor"

export type JointEntry = {
	Part: BasePart,
	Motor: Motor6D,
	Role: PartRole,
	BaseC0: CFrame,
}

export type CompanionRigState = {
	Model: Model,
	RootPart: BasePart,
	DefinitionId: string,
	Profile: CompanionAnimationConfig.CreatureAnimationProfile,
	Joints: { JointEntry },
	State: AnimationState,
	Phase: number,
	SmoothedSpeed: number,
	WalkWeight: number,
	RunWeight: number,
	LastRootPos: Vector3,
	BlinkTimer: number,
	NextBlinkAt: number,
	IsBlinking: boolean,
}

local CompanionRigUtil = {}

function CompanionRigUtil.ResolveDefinitionId(model: Model): string
	local attr = model:GetAttribute("DefinitionId")
	if type(attr) == "string" and attr ~= "" then
		return attr
	end
	local matched = string.match(model.Name, "^Slot_%d+_(.+)$")
	if matched and matched ~= "" then
		return matched
	end
	return model.Name
end

function CompanionRigUtil.ClassifyPartRole(partName: string): PartRole
	local lower = string.lower(partName)

	if string.find(lower, "eyehighlight", 1, true) or string.find(lower, "_eye_", 1, true) or string.find(lower, "eye_", 1, true) then
		return "Eye"
	end
	if string.find(lower, "tail", 1, true) then
		return "Tail"
	end
	if string.find(lower, "head", 1, true) or string.find(lower, "mosscap", 1, true) or string.find(lower, "crest", 1, true) then
		return "Head"
	end

	local isLeft = string.sub(partName, -2) == "_L"
	local isRight = string.sub(partName, -2) == "_R"

	if string.find(lower, "foot", 1, true)
		or string.find(lower, "leg", 1, true)
		or string.find(lower, "arm", 1, true)
		or string.find(lower, "fin", 1, true)
	then
		if isLeft then
			return "LimbLeft"
		elseif isRight then
			return "LimbRight"
		end
	end

	if string.find(lower, "leaf", 1, true)
		or string.find(lower, "ear", 1, true)
		or string.find(lower, "flametuft", 1, true)
	then
		if isLeft then
			return "DecorLeft"
		elseif isRight then
			return "DecorRight"
		end
		return "Decor"
	end

	if string.find(lower, "dewdrop", 1, true)
		or string.find(lower, "waterorb", 1, true)
		or string.find(lower, "stem", 1, true)
		or string.find(lower, "tuft", 1, true)
	then
		return "Decor"
	end

	return "Body"
end

local function findRootPart(model: Model): BasePart?
	if model.PrimaryPart and model.PrimaryPart:IsA("BasePart") then
		return model.PrimaryPart
	end
	local found = model:FindFirstChild("RootPart", true)
	if found and found:IsA("BasePart") then
		return found
	end
	return nil
end

function CompanionRigUtil.SetupRig(model: Model, definitionIdOverride: string?): CompanionRigState?
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return nil
	end

	local rootPart = findRootPart(model)
	if not rootPart then
		return nil
	end

	local definitionId = definitionIdOverride or CompanionRigUtil.ResolveDefinitionId(model)
	local profile = CompanionAnimationConfig.GetProfile(definitionId)
	local joints: { JointEntry } = {}

	-- Remove existing WeldConstraints and reuse or create Motor6D per visual BasePart
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("WeldConstraint") then
			desc:Destroy()
		end
	end

	local rootInv = rootPart.CFrame:Inverse()
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") and desc ~= rootPart then
			local motorName = "Joint_" .. desc.Name
			local existingMotor = desc:FindFirstChild(motorName)
			local motor: Motor6D
			if existingMotor and existingMotor:IsA("Motor6D") then
				motor = existingMotor
			else
				motor = Instance.new("Motor6D")
				motor.Name = motorName
				motor.Part0 = rootPart
				motor.Part1 = desc
				motor.C0 = rootInv * desc.CFrame
				motor.C1 = CFrame.new()
				motor.Parent = desc
			end

			motor.Transform = CFrame.new()
			table.insert(joints, {
				Part = desc,
				Motor = motor,
				Role = CompanionRigUtil.ClassifyPartRole(desc.Name),
				BaseC0 = motor.C0,
			})
		end
	end

	if #joints == 0 then
		return nil
	end

	return {
		Model = model,
		RootPart = rootPart,
		DefinitionId = definitionId,
		Profile = profile,
		Joints = joints,
		State = "Idle",
		Phase = 0,
		SmoothedSpeed = 0,
		WalkWeight = 0,
		RunWeight = 0,
		LastRootPos = rootPart.Position,
		BlinkTimer = 0,
		NextBlinkAt = (profile.BlinkIntervalMin + profile.BlinkIntervalMax) * 0.5,
		IsBlinking = false,
	}
end

local function lerpNumber(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function blendMotionParams(
	idle: CompanionAnimationConfig.StateMotionParams,
	walk: CompanionAnimationConfig.StateMotionParams,
	run: CompanionAnimationConfig.StateMotionParams,
	walkW: number,
	runW: number
): CompanionAnimationConfig.StateMotionParams
	local idleW = math.max(0, 1 - walkW - runW)
	return {
		Frequency = idle.Frequency * idleW + walk.Frequency * walkW + run.Frequency * runW,
		BobAmplitude = idle.BobAmplitude * idleW + walk.BobAmplitude * walkW + run.BobAmplitude * runW,
		SwayAngleDeg = idle.SwayAngleDeg * idleW + walk.SwayAngleDeg * walkW + run.SwayAngleDeg * runW,
		LeanAngleDeg = idle.LeanAngleDeg * idleW + walk.LeanAngleDeg * walkW + run.LeanAngleDeg * runW,
		LimbSwingDeg = idle.LimbSwingDeg * idleW + walk.LimbSwingDeg * walkW + run.LimbSwingDeg * runW,
		DecorSwingDeg = idle.DecorSwingDeg * idleW + walk.DecorSwingDeg * walkW + run.DecorSwingDeg * runW,
		SquashAmount = idle.SquashAmount * idleW + walk.SquashAmount * walkW + run.SquashAmount * runW,
	}
end

function CompanionRigUtil.DetermineTargetState(speed: number): AnimationState
	if speed >= CompanionAnimationConfig.RunSpeedThreshold then
		return "Run"
	elseif speed >= CompanionAnimationConfig.WalkSpeedThreshold then
		return "Walk"
	end
	return "Idle"
end

function CompanionRigUtil.UpdateRig(rig: CompanionRigState, dt: number, speedOverride: number?)
	if rig.Model.Parent == nil or rig.RootPart.Parent == nil then
		return
	end
	if dt <= 0 then
		return
	end

	local clampedDt = math.min(dt, 0.1)
	local currentPos = rig.RootPart.Position
	local rawSpeed = if speedOverride ~= nil
		then speedOverride
		else (currentPos - rig.LastRootPos).Magnitude / clampedDt
	rig.LastRootPos = currentPos

	rawSpeed = math.clamp(rawSpeed, 0, CompanionAnimationConfig.MaxTrackedSpeed)
	local speedAlpha = 1 - math.exp(-CompanionAnimationConfig.SpeedSmoothingRate * clampedDt)
	rig.SmoothedSpeed = lerpNumber(rig.SmoothedSpeed, rawSpeed, speedAlpha)

	local targetState = CompanionRigUtil.DetermineTargetState(rig.SmoothedSpeed)
	rig.State = targetState

	local targetWalkW = if targetState == "Walk" then 1 else 0
	local targetRunW = if targetState == "Run" then 1 else 0
	local blendAlpha = 1 - math.exp(-CompanionAnimationConfig.StateBlendRate * clampedDt)
	rig.WalkWeight = lerpNumber(rig.WalkWeight, targetWalkW, blendAlpha)
	rig.RunWeight = lerpNumber(rig.RunWeight, targetRunW, blendAlpha)

	local profile = rig.Profile
	local motion = blendMotionParams(profile.Idle, profile.Walk, profile.Run, rig.WalkWeight, rig.RunWeight)

	rig.Phase += clampedDt * motion.Frequency
	local s = math.sin(rig.Phase)
	local c = math.cos(rig.Phase)
	local doubleBob = math.abs(math.sin(rig.Phase))

	-- Blink timer
	rig.BlinkTimer += clampedDt
	if not rig.IsBlinking and rig.BlinkTimer >= rig.NextBlinkAt then
		rig.IsBlinking = true
		rig.BlinkTimer = 0
	elseif rig.IsBlinking and rig.BlinkTimer >= profile.BlinkDuration then
		rig.IsBlinking = false
		rig.BlinkTimer = 0
		rig.NextBlinkAt = lerpNumber(profile.BlinkIntervalMin, profile.BlinkIntervalMax, (math.sin(rig.Phase * 1.7) + 1) * 0.5)
	end

	local bobY = doubleBob * motion.BobAmplitude
	local swayRad = math.rad(motion.SwayAngleDeg) * s
	local leanRad = math.rad(-motion.LeanAngleDeg)
	local limbRad = math.rad(motion.LimbSwingDeg) * s
	local decorRad = math.rad(motion.DecorSwingDeg) * c
	local blinkOffsetY = if rig.IsBlinking then -0.025 else 0

	for _, entry in ipairs(rig.Joints) do
		if entry.Motor.Parent == nil or entry.Part.Parent == nil then
			continue
		end

		local role = entry.Role
		if role == "Body" then
			entry.Motor.Transform = CFrame.new(0, bobY, 0) * CFrame.Angles(leanRad, 0, swayRad)
		elseif role == "Head" then
			entry.Motor.Transform = CFrame.new(0, bobY * 1.12, 0) * CFrame.Angles(leanRad * 0.7 + s * 0.03, 0, swayRad * 1.15)
		elseif role == "Eye" then
			local blinkPitch = if rig.IsBlinking then math.rad(25) else 0
			entry.Motor.Transform = CFrame.new(0, bobY * 1.05 + blinkOffsetY, 0) * CFrame.Angles(leanRad * 0.8 + blinkPitch, 0, swayRad)
		elseif role == "LimbLeft" then
			entry.Motor.Transform = CFrame.new(0, bobY * 0.45, 0) * CFrame.Angles(limbRad, 0, swayRad * 0.5)
		elseif role == "LimbRight" then
			entry.Motor.Transform = CFrame.new(0, bobY * 0.45, 0) * CFrame.Angles(-limbRad, 0, swayRad * 0.5)
		elseif role == "DecorLeft" then
			entry.Motor.Transform = CFrame.new(0, bobY * 1.15, 0) * CFrame.Angles(leanRad * 0.5 + decorRad * 0.5, 0, swayRad + decorRad)
		elseif role == "DecorRight" then
			entry.Motor.Transform = CFrame.new(0, bobY * 1.15, 0) * CFrame.Angles(leanRad * 0.5 - decorRad * 0.5, 0, swayRad - decorRad)
		elseif role == "Tail" then
			entry.Motor.Transform = CFrame.new(0, bobY * 0.9, 0) * CFrame.Angles(leanRad * 0.4, decorRad * 1.25, swayRad * 0.8)
		else
			entry.Motor.Transform = CFrame.new(0, bobY * 1.08, 0) * CFrame.Angles(leanRad * 0.6, 0, swayRad + decorRad * 0.4)
		end
	end
end

function CompanionRigUtil.ResetRigPose(rig: CompanionRigState)
	for _, entry in ipairs(rig.Joints) do
		if entry.Motor.Parent ~= nil then
			entry.Motor.Transform = CFrame.new()
		end
	end
end

return CompanionRigUtil
