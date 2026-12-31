--!strict
--[[
	SetupDewdropModel.server.luau
	Safe, idempotent Roblox Studio Server Command Bar script to configure the imported
	Workspace.Dewdrop model for future companion integration, ViewportFrame previews, and rigging.

	Notes on Physics Preparation:
	- No runtime companion movement system exists yet in Tasks 001-009.
	- RootPart uses a compact core footprint (1.0 x 0.6 x 1.0 studs) seated at the model's
	  ground-level base center rather than an oversized full-creature bounding box.
	- RootPart is prepared with Anchored = true and CanCollide = false so the model stays
	  stationary and never blocks players or snags terrain until a companion movement controller
	  explicitly takes ownership (e.g. setting Anchored = false, CollisionGroup, or raycast grounding).
]]

local Workspace = game:GetService("Workspace")

local CORE_ROOT_SIZE = Vector3.new(1.0, 0.6, 1.0)

local function findExistingWeld(rootPart: BasePart, meshPart: BasePart, searchScope: Instance): WeldConstraint?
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

local function computeMeshPartsExtents(meshParts: { BasePart }, orientationRef: CFrame): (CFrame, Vector3, number)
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

	local size = maxVec - minVec
	-- Seat the compact core RootPart at the horizontal center and base (minY + half root height)
	local rootLocalCenter = Vector3.new(
		(minVec.X + maxVec.X) * 0.5,
		minVec.Y + CORE_ROOT_SIZE.Y * 0.5,
		(minVec.Z + maxVec.Z) * 0.5
	)
	local rootWorldCF = orientationRef * CFrame.new(rootLocalCenter)
	return rootWorldCF, size, minVec.Y
end

local function runSetup(): boolean
	print("[SetupDewdropModel] Starting validation of Workspace.Dewdrop...")

	local dewdropInstance = Workspace:FindFirstChild("Dewdrop")
	if not dewdropInstance or not dewdropInstance:IsA("Model") then
		warn("[SetupDewdropModel] FAILED: Could not find Model 'Dewdrop' in Workspace.")
		return false
	end
	local dewdropModel = dewdropInstance :: Model

	local rootInstance = dewdropModel:FindFirstChild("Dewdrop_Root")
	if not rootInstance or not rootInstance:IsA("Model") then
		warn("[SetupDewdropModel] FAILED: Could not find Model 'Dewdrop_Root' inside Workspace.Dewdrop.")
		return false
	end
	local dewdropRoot = rootInstance :: Model

	-- Collect all BaseParts recursively inside Dewdrop_Root (excluding RootPart itself for weld targets)
	local meshParts: { BasePart } = {}
	for _, desc in ipairs(dewdropRoot:GetDescendants()) do
		if desc:IsA("BasePart") and desc.Name ~= "RootPart" then
			table.insert(meshParts, desc)
		end
	end

	if #meshParts == 0 then
		warn("[SetupDewdropModel] FAILED: No BaseParts found inside Dewdrop_Root.")
		return false
	end

	-- Validate existing RootPart (if re-running)
	local existingRootPart = dewdropRoot:FindFirstChild("RootPart")
	if existingRootPart and not existingRootPart:IsA("BasePart") then
		warn("[SetupDewdropModel] FAILED: 'RootPart' exists in Dewdrop_Root but is not a BasePart.")
		return false
	end

	-- Compute compact base-centered RootPart CFrame from MeshParts (preserving imported position & orientation)
	local orientationRef = dewdropRoot:GetPivot().Rotation
	local rootTargetCF, fullBoundsSize = computeMeshPartsExtents(meshParts, orientationRef)

	local rootPart: BasePart
	local rootPartCreated = false
	if existingRootPart and existingRootPart:IsA("BasePart") then
		rootPart = existingRootPart
	else
		local newRoot = Instance.new("Part")
		newRoot.Name = "RootPart"
		newRoot.CFrame = rootTargetCF
		newRoot.Parent = dewdropRoot
		rootPart = newRoot
		rootPartCreated = true
	end

	-- Apply compact core size and safe preparation physics (never oversized, never colliding with players)
	rootPart.Size = Vector3.new(
		math.min(CORE_ROOT_SIZE.X, math.max(0.5, fullBoundsSize.X * 0.65)),
		math.min(CORE_ROOT_SIZE.Y, math.max(0.4, fullBoundsSize.Y * 0.35)),
		math.min(CORE_ROOT_SIZE.Z, math.max(0.5, fullBoundsSize.Z * 0.65))
	)
	rootPart.Transparency = 1
	rootPart.CastShadow = false
	rootPart.Anchored = true
	rootPart.CanCollide = false
	rootPart.CanTouch = false
	rootPart.CanQuery = true
	rootPart.Massless = false
	rootPart.TopSurface = Enum.SurfaceType.Smooth
	rootPart.BottomSurface = Enum.SurfaceType.Smooth
	rootPart.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.3, 0.0, 1.0, 1.0)

	-- Set PrimaryPart on Dewdrop_Root (and Dewdrop if unset)
	dewdropRoot.PrimaryPart = rootPart
	if dewdropModel.PrimaryPart == nil then
		dewdropModel.PrimaryPart = rootPart
	end

	-- Configure all MeshParts/BaseParts and weld each to RootPart without duplicates
	local weldsCreated = 0
	local weldsReused = 0

	for _, meshPart in ipairs(meshParts) do
		meshPart.Anchored = false
		meshPart.CanCollide = false
		meshPart.CanTouch = false
		meshPart.Massless = true

		local existingWeld = findExistingWeld(rootPart, meshPart, dewdropRoot)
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
		"[SetupDewdropModel] SUCCESS: Parts=%d | RootPart=%s (Size=%.2f, %.2f, %.2f, Anchored=true, CanCollide=false) | WeldsCreated=%d | WeldsReused=%d | PrimaryPart=%s",
		#meshParts,
		if rootPartCreated then "Created" else "Reused",
		rootPart.Size.X,
		rootPart.Size.Y,
		rootPart.Size.Z,
		weldsCreated,
		weldsReused,
		if dewdropRoot.PrimaryPart then dewdropRoot.PrimaryPart:GetFullName() else "NONE"
	))

	return true
end

runSetup()
