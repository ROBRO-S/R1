--!strict
-- HP мобов:
--   MobTier=ordinary → шкала над головой (с первого удара)
--   MobTier=miniboss|boss → бар сверху экрана
-- Цифры урона и искры — для всех тиров.

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local HealthBar = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HealthBar"))
local BossHealthBar = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BossHealthBar"))

local BAR_WIDTH = 96
local BAR_HEIGHT = 12
local BILLBOARD_OFFSET = Vector3.new(0, 2.6, 0)
local DAMAGE_FADE = 0.7
local BOSS_HIDE_DELAY = 4.5

type Tier = "ordinary" | "miniboss" | "boss"

type MobEntry = {
	tier: Tier,
	humanoid: Humanoid,
	overheadBar: any?,
	billboard: BillboardGui?,
	healthConn: RBXScriptConnection?,
	maxConn: RBXScriptConnection?,
	ancestryConn: RBXScriptConnection?,
	lastHealth: number,
	revealed: boolean,
}

local tracked: { [Model]: MobEntry } = {}
local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

local bossGui = Instance.new("ScreenGui")
bossGui.Name = "BossHealthGui"
bossGui.ResetOnSpawn = false
bossGui.IgnoreGuiInset = true
bossGui.DisplayOrder = 40
bossGui.Parent = playerGui

local bossBar = BossHealthBar.Create(bossGui)
local activeBoss: Model? = nil
local bossHideToken = 0

local function readTier(model: Model): Tier
	local raw = model:GetAttribute("MobTier")
	if raw == "miniboss" or raw == "boss" or raw == "ordinary" then
		return raw
	end
	-- Совместимость со старым MobKind=normal.
	if model:GetAttribute("MobKind") == "normal" then
		return "ordinary"
	end
	return "ordinary"
end

local function isBossTier(tier: Tier): boolean
	return tier == "miniboss" or tier == "boss"
end

local function resolveAdornee(model: Model): BasePart?
	local head = model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return model.PrimaryPart
end

local function emitSparks(model: Model)
	local root = model:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		root = model.PrimaryPart
	end
	if not (root and root:IsA("BasePart")) then
		return
	end

	local att = root:FindFirstChild("DamageSparks")
	if not (att and att:IsA("Attachment")) then
		att = Instance.new("Attachment")
		att.Name = "DamageSparks"
		att.Parent = root

		local pe = Instance.new("ParticleEmitter")
		pe.Name = "Sparks"
		pe.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 230, 120)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 140, 40)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 60, 30)),
		})
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.22),
			NumberSequenceKeypoint.new(1, 0.02),
		})
		pe.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		})
		pe.Speed = NumberRange.new(6, 12)
		pe.Lifetime = NumberRange.new(0.25, 0.45)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Acceleration = Vector3.new(0, -20, 0)
		pe.LightEmission = 0.6
		pe.Rate = 0
		pe.Parent = att
	end

	local pe = (att :: Attachment):FindFirstChildOfClass("ParticleEmitter")
	if pe then
		pe:Emit(10)
	end
end

local function spawnDamageNumber(model: Model, amount: number)
	local adornee = resolveAdornee(model)
	if not adornee then
		return
	end

	local dealt = math.max(1, math.floor(amount + 0.5))
	local gui = Instance.new("BillboardGui")
	gui.Name = "DamageNumber"
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Size = UDim2.fromOffset(72, 28)
	gui.MaxDistance = 90
	gui.Adornee = adornee
	gui.StudsOffsetWorldSpace = Vector3.new(
		(math.random() - 0.5) * 1.6,
		1.1 + math.random() * 0.4,
		(math.random() - 0.5) * 0.6
	)
	gui.Parent = model

	local label = Instance.new("TextLabel")
	label.Name = "Value"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 18
	label.TextColor3 = Color3.fromRGB(255, 230, 200)
	label.TextStrokeColor3 = Color3.fromRGB(40, 20, 10)
	label.TextStrokeTransparency = 0.45
	label.TextTransparency = 0.28
	label.Text = tostring(dealt)
	label.Parent = gui

	local startOffset = gui.StudsOffsetWorldSpace
	local goalOffset = startOffset + Vector3.new((math.random() - 0.5) * 0.5, 1.6, 0)

	local move = TweenService:Create(
		gui,
		TweenInfo.new(DAMAGE_FADE, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ StudsOffsetWorldSpace = goalOffset }
	)
	local fade = TweenService:Create(
		label,
		TweenInfo.new(DAMAGE_FADE, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ TextTransparency = 1, TextStrokeTransparency = 1 }
	)
	move:Play()
	fade:Play()
	fade.Completed:Connect(function()
		gui:Destroy()
	end)
end

local function bossTitle(model: Model): string
	local name = model:GetAttribute("MobDisplayName")
	if typeof(name) == "string" and name ~= "" then
		return name
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.DisplayName ~= "" then
		return humanoid.DisplayName
	end
	return model.Name
end

local function bossImage(model: Model): string
	local img = model:GetAttribute("BossBarImage")
	if typeof(img) == "string" then
		return img
	end
	return ""
end

local function showBossBar(model: Model, humanoid: Humanoid)
	activeBoss = model
	bossHideToken += 1
	bossBar.SetTitle(bossTitle(model))
	bossBar.SetImage(bossImage(model))
	bossBar.SetHealth(humanoid.Health, humanoid.MaxHealth)
	bossBar.SetVisible(true)
end

local function scheduleHideBoss(model: Model)
	if activeBoss ~= model then
		return
	end
	bossHideToken += 1
	local token = bossHideToken
	task.delay(BOSS_HIDE_DELAY, function()
		if token ~= bossHideToken then
			return
		end
		if activeBoss == model then
			activeBoss = nil
			bossBar.SetVisible(false)
		end
	end)
end

local function untrack(model: Model)
	local entry = tracked[model]
	if not entry then
		return
	end
	tracked[model] = nil
	if entry.healthConn then
		entry.healthConn:Disconnect()
	end
	if entry.maxConn then
		entry.maxConn:Disconnect()
	end
	if entry.ancestryConn then
		entry.ancestryConn:Disconnect()
	end
	if entry.overheadBar then
		entry.overheadBar.Destroy()
	end
	if entry.billboard then
		entry.billboard:Destroy()
	end
	if activeBoss == model then
		activeBoss = nil
		bossBar.SetVisible(false)
	end
end

local function track(model: Model)
	if tracked[model] then
		return
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end

	local tier = readTier(model)
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.NameDisplayDistance = 0
	humanoid.HealthDisplayDistance = 0

	local overheadBar: any? = nil
	local billboard: BillboardGui? = nil

	if not isBossTier(tier) then
		local adornee = resolveAdornee(model)
		if not adornee then
			return
		end
		local bb = Instance.new("BillboardGui")
		bb.Name = "MobHealthBar"
		bb.AlwaysOnTop = true
		bb.LightInfluence = 0
		bb.Size = UDim2.fromOffset(BAR_WIDTH + 8, BAR_HEIGHT + 10)
		bb.StudsOffsetWorldSpace = BILLBOARD_OFFSET
		bb.MaxDistance = 80
		bb.Adornee = adornee
		bb.Enabled = false
		bb.Parent = model
		billboard = bb

		local bar = HealthBar.Create(bb, {
			Width = BAR_WIDTH,
			Height = BAR_HEIGHT,
			Icon = "heart",
			Palette = "health",
			ShowLabel = true,
			ZIndex = 5,
		})
		bar.Root.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Root.Position = UDim2.fromScale(0.5, 0.5)
		overheadBar = bar
		overheadBar.SetHealth(humanoid.Health, humanoid.MaxHealth)
	end

	local entry: MobEntry = {
		tier = tier,
		humanoid = humanoid,
		overheadBar = overheadBar,
		billboard = billboard,
		healthConn = nil,
		maxConn = nil,
		ancestryConn = nil,
		lastHealth = humanoid.Health,
		revealed = false,
	}
	tracked[model] = entry

	entry.healthConn = humanoid.HealthChanged:Connect(function(hp)
		local dealt = entry.lastHealth - hp
		if dealt > 0.05 then
			entry.revealed = true
			emitSparks(model)
			spawnDamageNumber(model, dealt)
			if isBossTier(entry.tier) then
				showBossBar(model, humanoid)
			elseif entry.billboard then
				entry.billboard.Enabled = true
			end
		elseif isBossTier(entry.tier) and entry.revealed and activeBoss == model then
			bossBar.SetHealth(hp, humanoid.MaxHealth)
		end

		entry.lastHealth = hp
		if entry.overheadBar then
			entry.overheadBar.SetHealth(hp, humanoid.MaxHealth)
		end
		if isBossTier(entry.tier) and activeBoss == model then
			bossBar.SetHealth(hp, humanoid.MaxHealth)
		end

		if hp <= 0 or model:GetAttribute("IsDead") == true then
			if entry.billboard then
				entry.billboard.Enabled = false
			end
			if isBossTier(entry.tier) then
				bossBar.SetHealth(0, humanoid.MaxHealth)
				scheduleHideBoss(model)
			end
		end
	end)

	entry.maxConn = humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(function()
		if entry.overheadBar then
			entry.overheadBar.SetHealth(humanoid.Health, humanoid.MaxHealth)
		end
		if activeBoss == model then
			bossBar.SetHealth(humanoid.Health, humanoid.MaxHealth)
		end
	end)

	model:GetAttributeChangedSignal("IsDead"):Connect(function()
		if model:GetAttribute("IsDead") == true then
			if isBossTier(entry.tier) then
				bossBar.SetHealth(0, humanoid.MaxHealth)
				scheduleHideBoss(model)
			end
			if entry.billboard then
				entry.billboard.Enabled = false
			end
		end
	end)

	entry.ancestryConn = model.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			untrack(model)
		end
	end)
end

local function consider(inst: Instance)
	if not inst:IsA("Model") then
		return
	end
	if inst:GetAttribute("ShowMobHealthBar") ~= true then
		return
	end
	if Players:GetPlayerFromCharacter(inst) then
		return
	end
	task.defer(track, inst)
end

for _, child in ipairs(Workspace:GetDescendants()) do
	consider(child)
end

Workspace.DescendantAdded:Connect(function(inst)
	consider(inst)
	if inst:IsA("Model") then
		inst:GetAttributeChangedSignal("ShowMobHealthBar"):Connect(function()
			if inst:GetAttribute("ShowMobHealthBar") == true then
				consider(inst)
			else
				untrack(inst)
			end
		end)
	end
end)
