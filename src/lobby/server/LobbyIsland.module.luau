--!strict
-- Воздушный остров лобби: квадратный Terrain, MegaTree, костёр, забор на краю, тропинка.

local LobbyIsland = {}

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

LobbyIsland.MAP_SIZE = 500
LobbyIsland.SURFACE_Y = 200
LobbyIsland.PLAZA_HALF = 22
LobbyIsland.VOXEL_RES = 4

-- Спавн в лесу; тропинка ведёт к костру (0,0).
LobbyIsland.SPAWN_X = 78
LobbyIsland.SPAWN_Z = 102

-- Шум как biome_config мира.
local SEED = 4242
local NOISE_SCALE_1 = 0.0035
local NOISE_SCALE_2 = 0.012
local NOISE_AMP_1 = 5
local NOISE_AMP_2 = 1.2
local ROCK_LEVEL_OFFSET = 12
local THICKNESS_CENTER = 40
local THICKNESS_EDGE = 28
local GRASS_COVERAGE = 0.7
local GRASS_NOISE_SCALE = 0.015
local MEGA_TREE_LIFT = -2
-- Забор почти на краю квадрата.
local FENCE_INSET = 6
local FENCE_BAND = 12
local BARRIER_HEIGHT = 52
local PATH_HALF_WIDTH = 5
-- Квадратное ядро при PrepareSpawn (half-extent).
local CORE_HALF = 72

local DECOR_COUNTS: { [string]: number } = {
	MegaTree = 55,
	SmallRock = 28,
	MediumRock = 16,
}

local spawnReady = false
local worldReady = false

local function assetsFolder(): Folder?
	local folder = ReplicatedStorage:FindFirstChild("assets")
	if folder and folder:IsA("Folder") then
		return folder
	end
	return nil
end

local function clearWorkspaceJunk()
	for _, name in {
		"Baseplate",
		"LobbyPlatform",
		"_GenFloor",
		"LobbySpawnPad",
		"LobbyIslandDecor",
		"LobbyCourtyard",
		"LobbySpawn",
		"CreateWorldZone",
		"LoadWorldZone",
	} do
		local inst = workspace:FindFirstChild(name)
		if inst then
			inst:Destroy()
		end
	end
	for _, inst in workspace:GetChildren() do
		if inst:IsA("BasePart") and (string.match(inst.Name, "^CreatePad") or string.match(inst.Name, "^LoadPad")) then
			inst:Destroy()
		end
	end
	for _, inst in workspace:GetDescendants() do
		if inst:IsA("SpawnLocation") then
			inst:Destroy()
		end
	end
end

local function islandHalf(): number
	return LobbyIsland.MAP_SIZE * 0.5
end

local function fenceHalf(): number
	return math.max(40, islandHalf() - FENCE_INSET)
end

-- Квадрат: внутри 1, снаружи 0 (без круглого края и дыр).
local function edgeFactor(x: number, z: number): number
	local h = islandHalf() - 0.01
	if math.abs(x) <= h and math.abs(z) <= h then
		return 1
	end
	return 0
end

local function surfaceHeight(x: number, z: number, edge: number): number
	local n1 = math.noise(x * NOISE_SCALE_1, SEED * 0.01, z * NOISE_SCALE_1) * NOISE_AMP_1
	local n2 = math.noise(x * NOISE_SCALE_2, 100 + (SEED % 997), z * NOISE_SCALE_2) * NOISE_AMP_2
	local height = LobbyIsland.SURFACE_Y + (n1 + n2) * edge

	local plaza = LobbyIsland.PLAZA_HALF + 8
	local ax = math.abs(x)
	local az = math.abs(z)
	if ax <= plaza and az <= plaza then
		local blend = math.max(ax, az) / plaza
		if blend < 1 then
			local w = blend * blend * blend
			height = LobbyIsland.SURFACE_Y * (1 - w) + height * w
		end
	end

	-- Плоский обод под забор по периметру квадрата.
	local half = fenceHalf()
	local band = FENCE_BAND
	local onN = az >= half - band and az <= half + 2 and ax <= half + 2
	local onS = az <= -(half - band) and az >= -(half + 2) and ax <= half + 2
	local onE = ax >= half - band and ax <= half + 2 and az <= half + 2
	local onW = ax <= -(half - band) and ax >= -(half + 2) and az <= half + 2
	if onN or onS or onE or onW then
		height = LobbyIsland.SURFACE_Y
	end

	return height
end

local function bottomHeight(x: number, z: number, edge: number, topY: number): number
	local thickness = THICKNESS_EDGE + (THICKNESS_CENTER - THICKNESS_EDGE) * edge
	local belly = math.noise(x * 0.008, 3.3, z * 0.008) * 3 * edge
	return topY - thickness - belly
end

local function groundMaterial(x: number, z: number, height: number): Enum.Material
	if height > LobbyIsland.SURFACE_Y + ROCK_LEVEL_OFFSET then
		return Enum.Material.Rock
	end
	local n = math.noise(x * GRASS_NOISE_SCALE, 17.3, z * GRASS_NOISE_SCALE)
	local t = (n + 1) * 0.5
	if t < GRASS_COVERAGE then
		return Enum.Material.Grass
	end
	return Enum.Material.Ground
end

local function applyLobbySky()
	for _, child in Lighting:GetChildren() do
		if child:IsA("Sky") or child:IsA("BloomEffect") or child:IsA("Atmosphere")
			or child:IsA("SunRaysEffect") or child:IsA("ColorCorrectionEffect")
		then
			child:Destroy()
		end
	end

	local sky = Instance.new("Sky")
	sky.Name = "LobbySky"
	sky.CelestialBodiesShown = true
	sky.MoonAngularSize = 11
	sky.StarCount = 3000
	sky.SunAngularSize = 21
	sky.MoonTextureId = "rbxasset://sky/moon.jpg"
	sky.SunTextureId = "rbxasset://sky/sun.jpg"
	sky.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Name = "LobbyBloom"
	bloom.Intensity = 0.4
	bloom.Size = 24
	bloom.Threshold = 0.95
	bloom.Parent = Lighting

	local rays = Instance.new("SunRaysEffect")
	rays.Name = "LobbySunRays"
	rays.Intensity = 0.12
	rays.Spread = 0.4
	rays.Parent = Lighting

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Name = "LobbyAtmosphere"
	atmosphere.Density = 0.35
	atmosphere.Offset = 0.2
	atmosphere.Color = Color3.fromRGB(178, 191, 217)
	atmosphere.Decay = Color3.fromRGB(217, 204, 178)
	atmosphere.Glare = 0.15
	atmosphere.Haze = 1.5
	atmosphere.Parent = Lighting

	Lighting.ClockTime = 14
	Lighting.Brightness = 2
	Lighting.Ambient = Color3.fromRGB(120, 130, 150)
	Lighting.OutdoorAmbient = Color3.fromRGB(140, 150, 170)
	print("[LobbyIsland] sky applied (code)")
end

local function fillColumn(x: number, z: number, y0: number, y1: number, material: Enum.Material)
	if y1 - y0 < 0.05 then
		return
	end
	local res = LobbyIsland.VOXEL_RES
	local region = Region3.new(
		Vector3.new(x, y0, z),
		Vector3.new(x + res, y1, z + res)
	):ExpandToGrid(res)
	workspace.Terrain:FillRegion(region, res, material)
end

-- Квадратная генерация. outerHalf/innerHalf — half-extent; inner пропускаем (уже есть ядро).
local function generateTerrainSquare(outerHalf: number, innerHalf: number?)
	local res = LobbyIsland.VOXEL_RES
	local maxH = outerHalf
	local minH = innerHalf or 0
	local minCoord = -maxH
	local maxCoord = maxH - res
	local columnIndex = 0
	local cells = 0
	local t0 = os.clock()

	for x = minCoord, maxCoord, res do
		for z = minCoord, maxCoord, res do
			local cx = x + res * 0.5
			local cz = z + res * 0.5
			local ax = math.abs(cx)
			local az = math.abs(cz)
			if ax <= maxH and az <= maxH and (ax > minH or az > minH) then
				local edge = edgeFactor(cx, cz)
				if edge > 0.02 then
					local topY = surfaceHeight(cx, cz, edge)
					local botY = bottomHeight(cx, cz, edge, topY)
					local topMat = groundMaterial(cx, cz, topY)
					local split = botY + (topY - botY) * 0.55
					fillColumn(x, z, botY, split, Enum.Material.Rock)
					fillColumn(x, z, split, topY, topMat)
					cells += 1
				end
			end
		end
		columnIndex += 1
		if columnIndex % 2 == 0 then
			task.wait()
		end
	end

	print(string.format(
		"[LobbyIsland] square terrain cells=%d outer=%.0f inner=%.0f in %.1fs",
		cells,
		maxH,
		minH,
		os.clock() - t0
	))
end

-- Плоский обод под забор по краю квадрата.
local function flattenFenceRim()
	local res = LobbyIsland.VOXEL_RES
	local half = fenceHalf()
	local band = FENCE_BAND
	local topY = LobbyIsland.SURFACE_Y
	local botY = topY - THICKNESS_EDGE

	local function fillFlat(x0: number, x1: number, z0: number, z1: number)
		local xa = math.min(x0, x1)
		local xb = math.max(x0, x1)
		local za = math.min(z0, z1)
		local zb = math.max(z0, z1)
		for x = xa, xb, res do
			for z = za, zb, res do
				fillColumn(x, z, botY, topY - 1.5, Enum.Material.Rock)
				fillColumn(x, z, topY - 1.5, topY, Enum.Material.Grass)
			end
		end
	end

	fillFlat(-half, half, half - band, half)
	fillFlat(-half, half, -half, -(half - band))
	fillFlat(half - band, half, -half, half)
	fillFlat(-half, -(half - band), -half, half)
	print("[LobbyIsland] fence rim flattened (square)")
end

-- Тропинка от спавна в лесу к костру.
local function carvePath()
	local res = LobbyIsland.VOXEL_RES
	local x0, z0 = LobbyIsland.SPAWN_X, LobbyIsland.SPAWN_Z
	local x1, z1 = 0, 0
	local dx = x1 - x0
	local dz = z1 - z0
	local len = math.sqrt(dx * dx + dz * dz)
	if len < 1 then
		return
	end
	local ux, uz = dx / len, dz / len
	local px, pz = -uz, ux -- перпендикуляр
	local steps = math.ceil(len / (res * 0.5))
	local halfW = PATH_HALF_WIDTH
	local topY = LobbyIsland.SURFACE_Y
	local botY = topY - 3

	for i = 0, steps do
		local t = i / steps
		local cx = x0 + dx * t
		local cz = z0 + dz * t
		for w = -halfW, halfW, res do
			local x = cx + px * w
			local z = cz + pz * w
			local gx = math.floor(x / res) * res
			local gz = math.floor(z / res) * res
			fillColumn(gx, gz, botY, topY, Enum.Material.Ground)
		end
		if i % 8 == 0 then
			task.wait()
		end
	end

	-- Площадка у спавна и у костра.
	local clear = 10
	for x = LobbyIsland.SPAWN_X - clear, LobbyIsland.SPAWN_X + clear, res do
		for z = LobbyIsland.SPAWN_Z - clear, LobbyIsland.SPAWN_Z + clear, res do
			fillColumn(x, z, botY, topY, Enum.Material.Ground)
		end
	end
	for x = -LobbyIsland.PLAZA_HALF, LobbyIsland.PLAZA_HALF, res do
		for z = -LobbyIsland.PLAZA_HALF, LobbyIsland.PLAZA_HALF, res do
			fillColumn(x, z, botY, topY, Enum.Material.Ground)
		end
	end
	print("[LobbyIsland] path carved")
end

function LobbyIsland.GetSpawnCFrame(): CFrame
	local look = Vector3.new(-LobbyIsland.SPAWN_X, 0, -LobbyIsland.SPAWN_Z)
	local pos = Vector3.new(LobbyIsland.SPAWN_X, LobbyIsland.SURFACE_Y + 4, LobbyIsland.SPAWN_Z)
	if look.Magnitude < 0.1 then
		return CFrame.new(pos)
	end
	return CFrame.lookAt(pos, pos + look.Unit)
end

function LobbyIsland.PrepareSpawn()
	if spawnReady then
		return
	end
	clearWorkspaceJunk()
	applyLobbySky()

	workspace.Terrain:Clear()
	task.wait()
	generateTerrainSquare(CORE_HALF, nil)

	pcall(function()
		workspace.Terrain.Decoration = true
	end)

	spawnReady = true
	print(string.format(
		"[LobbyIsland] spawn ready | square core=%.0f spawn=(%.0f,%.0f)",
		CORE_HALF,
		LobbyIsland.SPAWN_X,
		LobbyIsland.SPAWN_Z
	))
end

local function opaqueParts(root: Instance): { BasePart }
	local list: { BasePart } = {}
	local function consider(inst: Instance)
		if inst:IsA("BasePart") and inst.Transparency < 1 then
			table.insert(list, inst)
		end
	end
	consider(root)
	for _, child in root:GetDescendants() do
		consider(child)
	end
	return list
end

local function anchorAll(root: Instance)
	if root:IsA("BasePart") then
		root.Anchored = true
	end
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
		elseif d:IsA("ProximityPrompt") then
			d:Destroy()
		end
	end
end

local function ensurePrimary(model: Model)
	if model.PrimaryPart then
		return
	end
	local part = model:FindFirstChildWhichIsA("BasePart", true)
	if part then
		model.PrimaryPart = part
	end
end

local function asModel(template: Instance): Model?
	if template:IsA("Model") then
		local clone = template:Clone()
		ensurePrimary(clone)
		return clone
	end
	if template:IsA("BasePart") then
		local model = Instance.new("Model")
		model.Name = template.Name
		local part = template:Clone()
		part.Parent = model
		model.PrimaryPart = part
		return model
	end
	if template:IsA("Folder") then
		local model = Instance.new("Model")
		model.Name = template.Name
		for _, child in template:GetChildren() do
			child:Clone().Parent = model
		end
		ensurePrimary(model)
		if not model.PrimaryPart then
			model:Destroy()
			return nil
		end
		return model
	end
	return nil
end

local function seatOnGround(inst: Instance, x: number, z: number, rot: CFrame, groundY: number, lift: number)
	local placed = CFrame.new(x, groundY, z) * rot
	if inst:IsA("Model") then
		inst:PivotTo(placed)
		local parts = opaqueParts(inst)
		if #parts == 0 then
			return false
		end
		local minY = math.huge
		for _, part in parts do
			local hy = part.Size.Y * 0.5
			local hx = part.Size.X * 0.5
			local hz = part.Size.Z * 0.5
			local cf = part.CFrame
			for _, sx in { -hx, hx } do
				for _, sy in { -hy, hy } do
					for _, sz in { -hz, hz } do
						local point = cf:PointToWorldSpace(Vector3.new(sx, sy, sz))
						minY = math.min(minY, point.Y)
					end
				end
			end
		end
		inst:PivotTo(inst:GetPivot() + Vector3.new(0, groundY - minY + lift, 0))
		return true
	elseif inst:IsA("BasePart") then
		local halfY = inst.Size.Y * 0.5
		inst.CFrame = CFrame.new(x, groundY + halfY + lift, z) * rot
		return true
	end
	return false
end

local function groundHit(x: number, z: number): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	params.IgnoreWater = true
	return workspace:Raycast(
		Vector3.new(x, LobbyIsland.SURFACE_Y + 80, z),
		Vector3.new(0, -160, 0),
		params
	)
end

local function inPlaza(x: number, z: number, margin: number): boolean
	local half = LobbyIsland.PLAZA_HALF + margin
	return math.abs(x) <= half and math.abs(z) <= half
end

-- Коридор тропинки: не ставить деревья на путь.
local function onPath(x: number, z: number): boolean
	local x0, z0 = LobbyIsland.SPAWN_X, LobbyIsland.SPAWN_Z
	local dx, dz = -x0, -z0
	local len = math.sqrt(dx * dx + dz * dz)
	if len < 1 then
		return false
	end
	local ux, uz = dx / len, dz / len
	local wx, wz = x - x0, z - z0
	local along = wx * ux + wz * uz
	if along < -8 or along > len + 8 then
		return false
	end
	local px, pz = -uz, ux
	local side = math.abs(wx * px + wz * pz)
	return side <= PATH_HALF_WIDTH + 6
end

local function nearSpawn(x: number, z: number): boolean
	local dx = x - LobbyIsland.SPAWN_X
	local dz = z - LobbyIsland.SPAWN_Z
	return dx * dx + dz * dz <= 14 * 14
end

local function pickPoint(rng: Random, minCoord: number, maxCoord: number): (number?, number?)
	local fenceH = fenceHalf() - 16
	for _ = 1, 40 do
		local x = rng:NextNumber(-maxCoord, maxCoord)
		local z = rng:NextNumber(-maxCoord, maxCoord)
		local ax = math.abs(x)
		local az = math.abs(z)
		if ax >= minCoord or az >= minCoord then
			if ax <= fenceH and az <= fenceH
				and not inPlaza(x, z, 8)
				and not onPath(x, z)
				and not nearSpawn(x, z)
			then
				return x, z
			end
		end
	end
	return nil, nil
end

local function placeInstanceAt(
	folder: Folder,
	template: Instance,
	name: string,
	x: number,
	z: number,
	rot: CFrame,
	lift: number
): boolean
	local hit = groundHit(x, z)
	local groundY = if hit then hit.Position.Y else LobbyIsland.SURFACE_Y
	local model = asModel(template)
	if model then
		model.Name = name
		model.Parent = folder
		if seatOnGround(model, x, z, rot, groundY, lift) then
			anchorAll(model)
			return true
		end
		model:Destroy()
		return false
	end
	if template:IsA("BasePart") then
		local part = template:Clone()
		part.Name = name
		part.Parent = folder
		if seatOnGround(part, x, z, rot, groundY, lift) then
			anchorAll(part)
			return true
		end
		part:Destroy()
	end
	return false
end

local function placeCampfire(folder: Folder)
	local assets = assetsFolder()
	local template = if assets then assets:FindFirstChild("lobby_campfire") else nil
	if not template then
		warn("[LobbyIsland] lobby_campfire не найден")
		return
	end
	if placeInstanceAt(folder, template, "Campfire", 0, 0, CFrame.identity, 0) then
		print("[LobbyIsland] campfire placed")
	else
		warn("[LobbyIsland] не удалось посадить костёр")
	end
end

local function placeBarrier(folder: Folder)
	local half = fenceHalf()
	local y = LobbyIsland.SURFACE_Y + BARRIER_HEIGHT * 0.5
	local thick = 3
	local span = half * 2 + thick * 2
	local outer = half + thick * 0.5

	local function wall(name: string, size: Vector3, pos: Vector3)
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.CanCollide = true
		part.CanQuery = false
		part.CanTouch = false
		part.Transparency = 1
		part.Material = Enum.Material.SmoothPlastic
		part.Size = size
		part.Position = pos
		part.Parent = folder
	end

	wall("BarrierN", Vector3.new(span, BARRIER_HEIGHT, thick), Vector3.new(0, y, outer))
	wall("BarrierS", Vector3.new(span, BARRIER_HEIGHT, thick), Vector3.new(0, y, -outer))
	wall("BarrierE", Vector3.new(thick, BARRIER_HEIGHT, span), Vector3.new(outer, y, 0))
	wall("BarrierW", Vector3.new(thick, BARRIER_HEIGHT, span), Vector3.new(-outer, y, 0))
	print(string.format("[LobbyIsland] barrier half=%.0f h=%.0f", half, BARRIER_HEIGHT))
end

local function placeFence(folder: Folder)
	local assets = assetsFolder()
	local template = if assets then assets:FindFirstChild("lobby_zabor") else nil
	if not template then
		warn("[LobbyIsland] lobby_zabor не найден")
		return
	end

	local probe = asModel(template)
	if not probe then
		warn("[LobbyIsland] lobby_zabor: пустая модель")
		return
	end
	probe.Parent = workspace
	local _cf, size = probe:GetBoundingBox()
	probe:Destroy()

	-- Yaw вдоль стороны не трогаем. Pitch клал плашмя → переворот вокруг Z (roll).
	local tip = CFrame.Angles(0, 0, math.pi * 0.5)
	local half = fenceHalf()
	local segLen = math.max(size.X, size.Z)
	if segLen < 2 then
		segLen = 8
	end

	local function rotForSide(yaw: number): CFrame
		return CFrame.Angles(0, yaw, 0) * tip
	end

	local function alongSide(axis: string, sign: number, yaw: number)
		local span = half * 2
		local count = math.max(1, math.floor(span / segLen + 0.5))
		local step = span / count
		local start = -half + step * 0.5
		local rot = rotForSide(yaw)
		for i = 0, count - 1 do
			local t = start + i * step
			local x = if axis == "x" then sign * half else t
			local z = if axis == "x" then t else sign * half
			placeInstanceAt(folder, template, "Fence", x, z, rot, 0)
		end
	end

	alongSide("z", 1, 0)
	alongSide("z", -1, math.pi)
	alongSide("x", -1, math.pi * 0.5)
	alongSide("x", 1, -math.pi * 0.5)

	print(string.format(
		"[LobbyIsland] fence square half=%.0f seg=%.1f tip=roll90 size=%.1f,%.1f,%.1f",
		half,
		segLen,
		size.X,
		size.Y,
		size.Z
	))
end

local function placeDecor(folder: Folder)
	local assets = assetsFolder()
	if not assets then
		warn("[LobbyIsland] ReplicatedStorage.assets отсутствует")
		return
	end

	local templates = {
		MegaTree = assets:FindFirstChild("MegaTree"),
		SmallRock = assets:FindFirstChild("SmallRock"),
		MediumRock = assets:FindFirstChild("MediumRock"),
	}

	local rng = Random.new(SEED + 1)
	local maxCoord = fenceHalf() - 18
	local placed = 0
	local attempts = 0

	local function spawnOne(kind: string, template: Instance?, minCoord: number, lift: number)
		if not template then
			warn(string.format("[LobbyIsland] нет ассета %s", kind))
			return
		end
		local count = DECOR_COUNTS[kind] or 0
		for _ = 1, count do
			attempts += 1
			if attempts % 8 == 0 then
				task.wait()
			end
			local x, z = pickPoint(rng, minCoord, maxCoord)
			if x and z then
				local hit = groundHit(x, z)
				local skipTreeOnRock = hit ~= nil
					and hit.Material == Enum.Material.Rock
					and kind == "MegaTree"
				if hit and not skipTreeOnRock then
					local yaw = rng:NextNumber() * math.pi * 2
					if placeInstanceAt(folder, template, kind, x, z, CFrame.Angles(0, yaw, 0), lift) then
						placed += 1
					end
				end
			end
		end
	end

	spawnOne("MegaTree", templates.MegaTree, LobbyIsland.PLAZA_HALF + 20, MEGA_TREE_LIFT)
	spawnOne("SmallRock", templates.SmallRock, LobbyIsland.PLAZA_HALF + 12, 0)
	spawnOne("MediumRock", templates.MediumRock, LobbyIsland.PLAZA_HALF + 14, 0)

	print(string.format("[LobbyIsland] decor=%d", placed))
end

function LobbyIsland.GenerateWorld()
	if worldReady then
		return
	end
	if not spawnReady then
		LobbyIsland.PrepareSpawn()
	end
	local ok, err = pcall(function()
		generateTerrainSquare(islandHalf(), CORE_HALF - LobbyIsland.VOXEL_RES)
		flattenFenceRim()
		carvePath()
		local folder = Instance.new("Folder")
		folder.Name = "LobbyIslandDecor"
		folder.Parent = workspace
		placeCampfire(folder)
		placeFence(folder)
		placeBarrier(folder)
		placeDecor(folder)
	end)
	if not ok then
		warn("[LobbyIsland] GenerateWorld failed: " .. tostring(err))
		return
	end
	worldReady = true
	print(string.format(
		"[LobbyIsland] world ready | square=%d surfaceY=%.0f",
		LobbyIsland.MAP_SIZE,
		LobbyIsland.SURFACE_Y
	))
end

function LobbyIsland.Generate()
	LobbyIsland.PrepareSpawn()
	LobbyIsland.GenerateWorld()
end

return LobbyIsland
