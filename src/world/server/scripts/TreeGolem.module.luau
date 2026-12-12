--!strict
-- Деревянный голем (мини-босс): шанс вместо Stick при валке MegaTree.
-- Skinned MeshPart + Bones. Анимации через Humanoid.Animator.
-- Walk Mixamo: root-motion гасим на сервере и клиенте (Transform не реплицируется).
-- Стоп по зазору до меша, не по центру HRP — иначе гигант проходит сквозь игрока.

local TreeGolem = {}

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local ConfigLoader = require(ServerScriptService:WaitForChild("Shared"):WaitForChild("ConfigLoader"))
local CombatDefence = require(ServerScriptService:WaitForChild("CombatDefence"))

local MODEL_NAME = "TreeGolem"
local DEFAULT_SPAWN_CHANCE = 0.5
local DEFAULT_HP = 50
local DEFAULT_WALK_SPEED = 4
local DEFAULT_ANIM_WALK_SPEED = 0.28
local DEFAULT_DAMAGE = 0
local DEFAULT_AGGRO = 48
local DEFAULT_STOP_GAP = 2.5
local DEFAULT_ATTACK_CD = 2
local DEFAULT_WALK_ANIM = "rbxassetid://111884351243964"
local DEFAULT_DEATH_ANIM = "rbxassetid://87435119761937"
local DEFAULT_DISPLAY_NAME = "Tree Golem"
local PLAYER_FLAT_RADIUS = 1.25
-- После стопа снова идём только если игрок ушёл дальше (анти-проскок при стрейфе).
local RESUME_MARGIN = 1.75
local FADE_TIME = 1.6
local DEATH_FALLBACK = 2.2

type GolemCfg = {
	spawn_chance: number,
	hp: number,
	walk_speed: number,
	anim_walk_speed: number,
	damage: number,
	aggro_range: number,
	stop_gap: number,
	attack_cooldown: number,
	anim_walk: string,
	anim_death: string,
	display_name: string,
	boss_bar_image: string,
}

local nextAiId = 0

local function readCfg(): GolemCfg
	local cfg = ConfigLoader.Get()
	local mobs = cfg and cfg.mobs
	local raw = if type(mobs) == "table" then (mobs :: any).tree_golem else nil
	local t = if type(raw) == "table" then raw else {}
	local function num(key: string, fallback: number): number
		local v = (t :: any)[key]
		if typeof(v) == "number" then
			return v
		end
		return fallback
	end
	local function str(key: string, fallback: string): string
		local v = (t :: any)[key]
		if typeof(v) == "string" and v ~= "" then
			return v
		end
		return fallback
	end
	local stopGap = DEFAULT_STOP_GAP
	local gap = (t :: any).stop_gap
	if typeof(gap) == "number" then
		stopGap = gap
	else
		local legacy = (t :: any).attack_range
		if typeof(legacy) == "number" and legacy <= 4 then
			stopGap = legacy
		end
	end
	return {
		spawn_chance = math.clamp(num("spawn_chance", DEFAULT_SPAWN_CHANCE), 0, 1),
		hp = math.max(1, num("hp", DEFAULT_HP)),
		walk_speed = math.max(0, num("walk_speed", DEFAULT_WALK_SPEED)),
		anim_walk_speed = math.clamp(num("anim_walk_speed", DEFAULT_ANIM_WALK_SPEED), 0.05, 2),
		damage = math.max(0, num("damage", DEFAULT_DAMAGE)),
		aggro_range = math.max(1, num("aggro_range", DEFAULT_AGGRO)),
		stop_gap = math.max(0.5, stopGap),
		attack_cooldown = math.max(0.2, num("attack_cooldown", DEFAULT_ATTACK_CD)),
		anim_walk = str("anim_walk", DEFAULT_WALK_ANIM),
		anim_death = str("anim_death", DEFAULT_DEATH_ANIM),
		display_name = str("display_name", DEFAULT_DISPLAY_NAME),
		boss_bar_image = str("boss_bar_image", ""),
	}
end

local function flatDist(a: Vector3, b: Vector3): number
	local dx = a.X - b.X
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function groundY(x: number, z: number, fallback: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { Workspace.Terrain }
	params.IgnoreWater = true
	local hit = Workspace:Raycast(Vector3.new(x, 500, z), Vector3.new(0, -1000, 0), params)
	if hit then
		return hit.Position.Y
	end
	return fallback
end

local function nearestPlayerRoot(origin: Vector3): BasePart?
	local bestRoot: BasePart? = nil
	local bestDist = math.huge
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		if character then
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			local root = character:FindFirstChild("HumanoidRootPart")
			if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
				local d = flatDist(origin, root.Position)
				if d < bestDist then
					bestDist = d
					bestRoot = root
				end
			end
		end
	end
	return bestRoot
end

local function getHumanoidAnimator(humanoid: Humanoid): Animator
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end
	return animator
end

local function removeAnimationController(model: Model)
	local ac = model:FindFirstChildOfClass("AnimationController")
	if ac then
		ac:Destroy()
	end
end

local function ensureAnimFolder(model: Model): Folder
	local folder = model:FindFirstChild("GolemAnimations")
	if folder and folder:IsA("Folder") then
		return folder
	end
	local created = Instance.new("Folder")
	created.Name = "GolemAnimations"
	created.Parent = model
	return created
end

local function makeAnimation(folder: Folder, name: string, animId: string): Animation
	local existing = folder:FindFirstChild(name)
	if existing and existing:IsA("Animation") then
		existing.AnimationId = animId
		return existing
	end
	local anim = Instance.new("Animation")
	anim.Name = name
	anim.AnimationId = animId
	anim.Parent = folder
	return anim
end

local function loadTrack(animator: Animator, anim: Animation, priority: Enum.AnimationPriority, looped: boolean): AnimationTrack?
	local ok, trackOrErr = pcall(function()
		return animator:LoadAnimation(anim)
	end)
	if not ok or typeof(trackOrErr) ~= "Instance" then
		warn("TreeGolem: LoadAnimation failed", anim.AnimationId, trackOrErr)
		return nil
	end
	local track = trackOrErr :: AnimationTrack
	track.Priority = priority
	track.Looped = looped
	local t0 = os.clock()
	while track.Length <= 0 and os.clock() - t0 < 4 do
		task.wait(0.05)
	end
	if track.Length <= 0 then
		warn("TreeGolem: анимация без Length (rig/права?):", anim.AnimationId)
	else
		print(string.format("TreeGolem: track %s len=%.2f", anim.Name, track.Length))
	end
	return track
end

-- Mixamo root-motion: анимация двигает Hips по XZ. Гасим только Transform.XZ —
-- НЕ сдвигаем Pivot к WorldCFrame бёдер: в bind-pose Hips ≠ HRP, иначе модель
-- каждый кадр уезжает в одну сторону («летит за горизонт» в T-pose).
local function findRootBone(model: Model): Bone?
	local names = { "mixamorig:Hips", "Hips", "Root", "root", "Pelvis" }
	for _, name in ipairs(names) do
		local b = model:FindFirstChild(name, true)
		if b and b:IsA("Bone") then
			return b
		end
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Bone") then
			local lower = string.lower(d.Name)
			if string.find(lower, "hip", 1, true) or string.find(lower, "pelvis", 1, true) then
				return d
			end
		end
	end
	return nil
end

-- Transform = смещение от bind-pose. Режем весь translation (и Y): иначе Mixamo
-- root-motion «проталкивает» меш мимо HRP на каждом цикле walk.
local function cancelRootMotion(bone: Bone)
	local t = bone.Transform
	local pos = t.Position
	if math.abs(pos.X) < 1e-5 and math.abs(pos.Y) < 1e-5 and math.abs(pos.Z) < 1e-5 then
		return
	end
	local _, _, _, r00, r01, r02, r10, r11, r12, r20, r21, r22 = t:GetComponents()
	bone.Transform = CFrame.new(0, 0, 0, r00, r01, r02, r10, r11, r12, r20, r21, r22)
end

local function visualBounds(model: Model): (CFrame?, Vector3?)
	local minX, minY, minZ = math.huge, math.huge, math.huge
	local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge
	local any = false
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" and d.Transparency < 1 then
			any = true
			local cf = d.CFrame
			local half = d.Size * 0.5
			for _, sx in ipairs({ -1, 1 }) do
				for _, sy in ipairs({ -1, 1 }) do
					for _, sz in ipairs({ -1, 1 }) do
						local corner = cf:PointToWorldSpace(Vector3.new(half.X * sx, half.Y * sy, half.Z * sz))
						minX = math.min(minX, corner.X)
						minY = math.min(minY, corner.Y)
						minZ = math.min(minZ, corner.Z)
						maxX = math.max(maxX, corner.X)
						maxY = math.max(maxY, corner.Y)
						maxZ = math.max(maxZ, corner.Z)
					end
				end
			end
		end
	end
	if not any then
		return nil, nil
	end
	local center = Vector3.new((minX + maxX) * 0.5, (minY + maxY) * 0.5, (minZ + maxZ) * 0.5)
	local size = Vector3.new(maxX - minX, maxY - minY, maxZ - minZ)
	return CFrame.new(center), size
end

local function preparePhysics(model: Model): (BasePart?, number, number)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = true
			d.CanTouch = false
			d.Massless = true
		end
	end

	local oldHrp = model:FindFirstChild("HumanoidRootPart")
	if oldHrp and oldHrp:IsA("BasePart") then
		oldHrp:Destroy()
	end

	local boundsCf, boundsSize = visualBounds(model)
	if not boundsCf or not boundsSize then
		return nil, 2, 1
	end

	-- Половина реального XZ AABB (без потолка 7 — у TreeGolem корпус огромный).
	local flatRadius = math.clamp(math.max(boundsSize.X, boundsSize.Z) * 0.5, 3, 60)

	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Size = Vector3.new(2, 2, 1)
	hrp.Transparency = 1
	hrp.Anchored = true
	hrp.CanCollide = false
	hrp.CanQuery = true
	hrp.CanTouch = false
	hrp.Massless = true
	hrp.CFrame = boundsCf
	hrp.Parent = model
	model.PrimaryPart = hrp

	local footOffset = boundsCf.Position.Y - boundsSize.Y * 0.5 - hrp.Position.Y
	return hrp, flatRadius, footOffset
end

-- Зазор по XZ до ближайшей непрозрачной части (0 = игрок внутри footprint меша).
-- Стоп нельзя мерить от центра HRP: у гиганта ноги уже сквозь игрока, а центр ещё далеко.
local function contactFlatGap(model: Model, point: Vector3): number
	local best = math.huge
	local any = false
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" and d.Transparency < 1 then
			any = true
			local cf = d.CFrame
			local half = d.Size * 0.5
			local lp = cf:PointToObjectSpace(point)
			if math.abs(lp.X) <= half.X and math.abs(lp.Z) <= half.Z then
				return 0
			end
			local cx = math.clamp(lp.X, -half.X, half.X)
			local cy = math.clamp(lp.Y, -half.Y, half.Y)
			local cz = math.clamp(lp.Z, -half.Z, half.Z)
			local world = cf:PointToWorldSpace(Vector3.new(cx, cy, cz))
			local gap = flatDist(point, world)
			if gap < best then
				best = gap
			end
		end
	end
	if not any then
		return math.huge
	end
	return best
end

local function placeOnGround(model: Model, worldPos: Vector3, footOffset: number)
	local gy = groundY(worldPos.X, worldPos.Z, worldPos.Y)
	local pivot = model:GetPivot()
	local y = gy - footOffset
	model:PivotTo(CFrame.new(worldPos.X, y, worldPos.Z) * (pivot - pivot.Position))
end

local function faceFlatAt(model: Model, pos: Vector3, target: Vector3, y: number)
	local dir = Vector3.new(target.X - pos.X, 0, target.Z - pos.Z)
	if dir.Magnitude < 0.05 then
		model:PivotTo(CFrame.new(pos.X, y, pos.Z) * (model:GetPivot() - model:GetPivot().Position))
		return
	end
	dir = dir.Unit
	model:PivotTo(CFrame.new(Vector3.new(pos.X, y, pos.Z), Vector3.new(pos.X, y, pos.Z) + dir))
end

local function fadeAndDestroy(model: Model)
	local info = TweenInfo.new(FADE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			TweenService:Create(d, info, { Transparency = 1 }):Play()
		elseif d:IsA("Decal") or d:IsA("Texture") then
			TweenService:Create(d, info, { Transparency = 1 }):Play()
		end
	end
	task.wait(FADE_TIME + 0.05)
	if model.Parent then
		print("TreeGolem: Destroy модели с карты")
		model:Destroy()
	end
end

local function runAi(
	model: Model,
	humanoid: Humanoid,
	walkTrack: AnimationTrack?,
	cfg: GolemCfg,
	flatRadius: number,
	footOffset: number
)
	nextAiId += 1
	local token = nextAiId
	model:SetAttribute("TreeGolemAiId", token)

	local stopThreshold = cfg.stop_gap + PLAYER_FLAT_RADIUS
	local resumeThreshold = stopThreshold + RESUME_MARGIN
	model:SetAttribute("StopGap", stopThreshold)
	print(string.format(
		"TreeGolem: bodyRadius=%.1f stopGap=%.1f walk=%.1f animSpeed=%.2f",
		flatRadius,
		stopThreshold,
		cfg.walk_speed,
		cfg.anim_walk_speed
	))

	local hips = findRootBone(model)
	if hips then
		print("TreeGolem: root bone →", hips:GetFullName())
	else
		warn("TreeGolem: Hips bone не найден — root-motion может дёргать меш")
	end

	local lastAttack = 0
	local walking = false
	local holding = false -- уже в зоне стопа (гистерезис)
	local accum = 0

	local function stillAlive(): boolean
		return model.Parent ~= nil
			and humanoid.Parent ~= nil
			and model:GetAttribute("IsDead") ~= true
			and model:GetAttribute("TreeGolemAiId") == token
			and humanoid.Health > 0
	end

	local function suppressRootMotion()
		if hips and hips.Parent then
			cancelRootMotion(hips)
		end
	end

	-- После аниматора (PreAnimation → apply → PreSimulation): гасим root-motion на сервере.
	-- Клиент гасит сам (Bone.Transform не реплицируется) — см. TreeGolemAnim.client.
	local preConn: RBXScriptConnection? = nil
	preConn = RunService.PreSimulation:Connect(function()
		if not stillAlive() then
			if preConn then
				preConn:Disconnect()
			end
			return
		end
		suppressRootMotion()
	end)

	local postConn: RBXScriptConnection? = nil
	postConn = RunService.PostSimulation:Connect(function()
		if not stillAlive() then
			if postConn then
				postConn:Disconnect()
			end
			return
		end
		suppressRootMotion()
	end)

	local conn: RBXScriptConnection? = nil
	conn = RunService.Heartbeat:Connect(function(dt)
		if not stillAlive() then
			if conn then
				conn:Disconnect()
			end
			return
		end

		accum += dt
		if accum < 1 / 20 then
			return
		end
		local stepDt = math.min(accum, 0.1)
		accum = 0

		local root = model.PrimaryPart
		if not root then
			return
		end

		local target = nearestPlayerRoot(root.Position)
		local moved = false
		if target and flatDist(root.Position, target.Position) <= cfg.aggro_range then
			local pos = root.Position
			local gy = groundY(pos.X, pos.Z, pos.Y)
			local y = gy - footOffset
			-- Зазор до поверхности меша, не до центра HRP.
			local gap = contactFlatGap(model, target.Position)

			if holding then
				if gap > resumeThreshold then
					holding = false
				end
			elseif gap <= stopThreshold then
				holding = true
			end

			if not holding and gap > stopThreshold then
				local dir = Vector3.new(target.Position.X - pos.X, 0, target.Position.Z - pos.Z)
				if dir.Magnitude > 1e-3 and cfg.walk_speed > 0 then
					dir = dir.Unit
					local room = gap - stopThreshold
					local speedScale = 1
					if room < 6 then
						speedScale = math.clamp(room / 6, 0.15, 1)
					end
					local step = math.min(cfg.walk_speed * speedScale * stepDt, room)
					if step > 1e-3 then
						local nextX = pos.X + dir.X * step
						local nextZ = pos.Z + dir.Z * step
						local nextGy = groundY(nextX, nextZ, y)
						local nextY = nextGy - footOffset
						model:PivotTo(CFrame.new(Vector3.new(nextX, nextY, nextZ), Vector3.new(nextX, nextY, nextZ) + dir))
						suppressRootMotion()
						moved = true
					else
						holding = true
						faceFlatAt(model, pos, target.Position, y)
					end
				end
			else
				holding = true
				faceFlatAt(model, pos, target.Position, y)
				suppressRootMotion()
				local now = os.clock()
				if now - lastAttack >= cfg.attack_cooldown then
					lastAttack = now
					if cfg.damage > 0 then
						local victim = target.Parent
						if victim and victim:IsA("Model") then
							CombatDefence.ApplyDamage(victim, cfg.damage)
						end
					end
				end
			end
		else
			holding = false
		end

		if walkTrack then
			if moved and not walking then
				walking = true
				walkTrack:Play(0.12, 1, cfg.anim_walk_speed)
			elseif moved and walking then
				walkTrack:AdjustSpeed(cfg.anim_walk_speed)
			elseif not moved and walking then
				walking = false
				walkTrack:Stop(0.15)
			end
		end
	end)
end

local function bindDeath(model: Model, humanoid: Humanoid, deathTrack: AnimationTrack?, walkTrack: AnimationTrack?)
	-- Не ждём Humanoid.Died: он глушит треки. Ловим HP<=0 и играем death сами.
	local started = false
	local function beginDeath()
		if started or model:GetAttribute("IsDead") == true then
			return
		end
		started = true
		model:SetAttribute("IsDead", true)
		model:SetAttribute("TreeGolemAiId", -1)

		-- Держим «живым» для Animator, блокируем добивание.
		if humanoid.Health <= 0 then
			humanoid.Health = 1
		end
		humanoid.MaxHealth = math.max(humanoid.MaxHealth, 1)
		pcall(function()
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
		end)

		if walkTrack and walkTrack.IsPlaying then
			walkTrack:Stop(0.05)
		end

		local hold = DEATH_FALLBACK
		if deathTrack then
			deathTrack:Play(0.08, 1, 1)
			local len = deathTrack.Length
			if typeof(len) == "number" and len > 0.15 then
				hold = len
			end
			print(string.format("TreeGolem: death anim %.2fs", hold))
		else
			warn("TreeGolem: нет death track — только fade")
		end

		task.wait(hold * 0.85)
		fadeAndDestroy(model)
	end

	humanoid.HealthChanged:Connect(function(hp)
		if hp <= 0 then
			-- Не даём уйти в Died до анимации.
			humanoid.Health = 1
			task.defer(beginDeath)
		end
	end)
end

function TreeGolem.RollSpawnChance(): boolean
	local cfg = readCfg()
	if cfg.spawn_chance <= 0 then
		return false
	end
	if cfg.spawn_chance >= 1 then
		return true
	end
	return math.random() < cfg.spawn_chance
end

function TreeGolem.SpawnAt(worldPos: Vector3): Model?
	local assets = ReplicatedStorage:FindFirstChild("assets")
	local template = assets and assets:FindFirstChild(MODEL_NAME)
	if not (template and template:IsA("Model")) then
		warn("TreeGolem: нет assets.TreeGolem")
		return nil
	end

	local cfg = readCfg()
	local model = template:Clone()
	model.Name = MODEL_NAME
	model:SetAttribute("ShowMobHealthBar", true)
	model:SetAttribute("MobKind", "tree_golem")
	model:SetAttribute("MobTier", "miniboss")
	model:SetAttribute("MobDisplayName", cfg.display_name)
	model:SetAttribute("IsDead", false)
	if cfg.boss_bar_image ~= "" then
		model:SetAttribute("BossBarImage", cfg.boss_bar_image)
	end

	local root, flatRadius, footOffset = preparePhysics(model)
	if not root then
		warn("TreeGolem: в модели нет BasePart")
		model:Destroy()
		return nil
	end

	removeAnimationController(model)

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		humanoid = Instance.new("Humanoid")
		humanoid.Parent = model
	end
	humanoid.MaxHealth = cfg.hp
	humanoid.Health = cfg.hp
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.AutoRotate = false
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	humanoid.DisplayName = cfg.display_name
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.NameDisplayDistance = 0
	humanoid.HealthDisplayDistance = 0
	humanoid.PlatformStand = true
	pcall(function()
		(humanoid :: any).EvaluateStateMachine = false
	end)

	model.Parent = Workspace
	placeOnGround(model, worldPos, footOffset)

	local animFolder = ensureAnimFolder(model)
	local walkAnim = makeAnimation(animFolder, "Walk", cfg.anim_walk)
	local deathAnim = makeAnimation(animFolder, "Death", cfg.anim_death)
	pcall(function()
		ContentProvider:PreloadAsync({ walkAnim, deathAnim })
	end)

	local animator = getHumanoidAnimator(humanoid)
	local walkTrack = loadTrack(animator, walkAnim, Enum.AnimationPriority.Movement, true)
	local deathTrack = loadTrack(animator, deathAnim, Enum.AnimationPriority.Action4, false)

	bindDeath(model, humanoid, deathTrack, walkTrack)
	runAi(model, humanoid, walkTrack, cfg, flatRadius, footOffset)

	print(string.format(
		"TreeGolem: спавн HP=%.0f speed=%.1f @ (%.0f, %.0f)",
		cfg.hp,
		cfg.walk_speed,
		worldPos.X,
		worldPos.Z
	))
	return model
end

return TreeGolem
