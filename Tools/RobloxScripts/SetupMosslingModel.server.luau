--!strict
--[[
	SetupMosslingModel.server.luau
	Safe, idempotent Roblox Studio Server Command Bar script to configure the imported
	Workspace.Mossling model for companion movement, ViewportFrame previews, and rigging.

	Usage:
	1. Open RobloxG in Roblox Studio (with Workspace.Mossling imported from Mossling.fbx).
	2. Paste this script into the Server Command Bar (or execute it in Edit/Server mode).
	3. Inspect the Output window for validation and summary logs.
]]

local Workspace = game:GetService("Workspace")

local function findExistingWeld(rootPart: BasePart, meshPart: MeshPart, searchScope: Instance): WeldConstraint?
	for _, desc in ipairs(searchScope:GetDescendants()) do
		if desc:IsA("WeldConstraint") then
			local p0 = desc.Part0
			local p1 = desc.Part1
			if (p0 == rootPart and p1 == meshPart) or (p0 == meshPart and p1 == rootPart) then
				return desc
			end
		end
	end
	return nil
end

local function computeMeshPartsBoundingBox(meshParts: { MeshPart }, orientationRef: CFrame): (CFrame, Vector3)
	local minVec = Vector3.new(math.huge, math.huge, math.huge)
	local maxVec = Vector3.new(-math.huge, -math.huge, -math.huge)
	local invRef = orientationRef:Inverse()

	for _, part in ipairs(meshParts) do
		local localCF = invRef * part.CFrame
		local half = part.Size * 0.5
		for sx = -1, 1, 2 do
			for sy = -1, 1, 2 do
				for sz = -1, 1, 2 do
					local corner = localCF:PointToWorldSpace(Vector3.new(half.X * sx, half.Y * sy, half.Z * sz))
					minVec = Vector3.new(
						math.min(minVec.X, corner.X),
						math.min(minVec.Y, corner.Y),
						math.min(minVec.Z, corner.Z)
					)
					maxVec = Vector3.new(
						math.max(maxVec.X, corner.X),
						math.max(maxVec.Y, corner.Y),
						math.max(maxVec.Z, corner.Z)
					)
				end
			end
		end
	end

	local localCenter = (minVec + maxVec) * 0.5
	local size = maxVec - minVec
	local worldCenterCF = orientationRef * CFrame.new(localCenter)
	return worldCenterCF, size
end

local function runSetup(): boolean
	print("[SetupMosslingModel] Starting validation of Workspace.Mossling...")

	local mosslingInstance = Workspace:FindFirstChild("Mossling")
	if not mosslingInstance or not mosslingInstance:IsA("Model") then
		warn("[SetupMosslingModel] FAILED: Could not find Model 'Mossling' in Workspace.")
		return false
	end
	local mosslingModel = mosslingInstance :: Model

	local rootInstance = mosslingModel:FindFirstChild("Mossling_Root")
	if not rootInstance or not rootInstance:IsA("Model") then
		warn("[SetupMosslingModel] FAILED: Could not find Model 'Mossling_Root' inside Workspace.Mossling.")
		return false
	end
	local mosslingRoot = rootInstance :: Model

	-- Collect all MeshParts recursively inside Mossling_Root
	local meshParts: { MeshPart } = {}
	for _, desc in ipairs(mosslingRoot:GetDescendants()) do
		if desc:IsA("MeshPart") then
			table.insert(meshParts, desc)
		end
	end

	if #meshParts == 0 then
		warn("[SetupMosslingModel] FAILED: No MeshParts found inside Mossling_Root.")
		return false
	end

	-- Validate existing RootPart (if re-running)
	local existingRootPart = mosslingRoot:FindFirstChild("RootPart")
	if existingRootPart and not existingRootPart:IsA("BasePart") then
		warn("[SetupMosslingModel] FAILED: 'RootPart' exists in Mossling_Root but is not a BasePart.")
		return false
	end

	-- Compute bounding box from MeshParts (preserving imported position and orientation)
	local orientationRef = mosslingRoot:GetPivot().Rotation
	local boxCFrame, boxSize = computeMeshPartsBoundingBox(meshParts, orientationRef)

	local rootPart: BasePart
	local rootPartCreated = false
	if existingRootPart and existingRootPart:IsA("BasePart") then
		rootPart = existingRootPart
	else
		local newRoot = Instance.new("Part")
		newRoot.Name = "RootPart"
		newRoot.CFrame = boxCFrame
		newRoot.Size = Vector3.new(
			math.max(0.5, boxSize.X),
			math.max(0.5, boxSize.Y),
			math.max(0.5, boxSize.Z)
		)
		newRoot.Parent = mosslingRoot
		rootPart = newRoot
		rootPartCreated = true
	end

	-- Configure RootPart physical & visual properties
	rootPart.Transparency = 1
	rootPart.CastShadow = false
	rootPart.Anchored = false
	rootPart.CanCollide = true
	rootPart.CanTouch = false
	rootPart.CanQuery = true
	rootPart.Massless = false
	rootPart.TopSurface = Enum.SurfaceType.Smooth
	rootPart.BottomSurface = Enum.SurfaceType.Smooth
	rootPart.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.3, 0.0, 1.0, 1.0)

	-- Set PrimaryPart on Mossling_Root (and Mossling if unset)
	mosslingRoot.PrimaryPart = rootPart
	if mosslingModel.PrimaryPart == nil then
		mosslingModel.PrimaryPart = rootPart
	end

	-- Configure all MeshParts and weld each to RootPart without duplicates
	local weldsCreated = 0
	local weldsReused = 0

	for _, meshPart in ipairs(meshParts) do
		meshPart.Anchored = false
		meshPart.CanCollide = false
		meshPart.CanTouch = false
		meshPart.Massless = true

		local existingWeld = findExistingWeld(rootPart, meshPart, mosslingRoot)
		if existingWeld then
			weldsReused += 1
		else
			local weld = Instance.new("WeldConstraint")
			weld.Name = "Weld_" .. meshPart.Name
			weld.Part0 = rootPart
			weld.Part1 = meshPart
			weld.Parent = meshPart
			weldsCreated += 1
		end
	end

	print(string.format(
		"[SetupMosslingModel] SUCCESS: MeshParts=%d | RootPart=%s (Size=%.2f, %.2f, %.2f) | WeldsCreated=%d | WeldsReused=%d | PrimaryPart=%s",
		#meshParts,
		if rootPartCreated then "Created" else "Reused",
		rootPart.Size.X,
		rootPart.Size.Y,
		rootPart.Size.Z,
		weldsCreated,
		weldsReused,
		if mosslingRoot.PrimaryPart then mosslingRoot.PrimaryPart:GetFullName() else "NONE"
	))

	return true
end

runSetup()
