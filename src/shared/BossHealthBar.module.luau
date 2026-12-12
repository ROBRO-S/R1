--!strict
-- Верхний бар miniboss/boss в стиле gothic «FINAL BOSS» (название сверху на пластине).
-- Компактнее прежнего procedural; картинка опциональна через SetImage.

local TweenService = game:GetService("TweenService")

local BossHealthBar = {}

export type Handle = {
	Root: Frame,
	SetHealth: (current: number, maxHealth: number) -> (),
	SetTitle: (title: string) -> (),
	SetImage: (imageId: string) -> (),
	SetVisible: (visible: boolean) -> (),
	Destroy: () -> (),
}

local BAR_WIDTH = 380
local BAR_HEIGHT = 36
local CREST_SIZE = 44

local function stroke(parent: Instance, color: Color3, thickness: number, transparency: number?)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transparency or 0
	s.Parent = parent
	return s
end

local function corner(parent: Instance, px: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, px)
	c.Parent = parent
end

function BossHealthBar.Create(parent: Instance): Handle
	local root = Instance.new("Frame")
	root.Name = "BossHealthBar"
	root.AnchorPoint = Vector2.new(0.5, 0)
	root.Position = UDim2.new(0.5, 0, 0, 10)
	root.Size = UDim2.fromOffset(BAR_WIDTH + CREST_SIZE * 0.45, BAR_HEIGHT + 22)
	root.BackgroundTransparency = 1
	root.Visible = false
	root.ZIndex = 50
	root.Parent = parent

	-- Пластина с именем над баром (как «FINAL BOSS»).
	local titlePlate = Instance.new("Frame")
	titlePlate.Name = "TitlePlate"
	titlePlate.AnchorPoint = Vector2.new(0, 1)
	titlePlate.Position = UDim2.new(0, CREST_SIZE * 0.55, 0, 18)
	titlePlate.Size = UDim2.fromOffset(128, 18)
	titlePlate.BackgroundColor3 = Color3.fromRGB(90, 18, 22)
	titlePlate.BorderSizePixel = 0
	titlePlate.ZIndex = 55
	titlePlate.Parent = root
	corner(titlePlate, 2)
	stroke(titlePlate, Color3.fromRGB(180, 140, 70), 1.2, 0.15)

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Size = UDim2.fromScale(1, 1)
	title.Font = Enum.Font.Antique
	title.TextSize = 12
	title.TextColor3 = Color3.fromRGB(230, 190, 90)
	title.TextStrokeColor3 = Color3.fromRGB(40, 20, 10)
	title.TextStrokeTransparency = 0.35
	title.Text = "Tree Golem"
	title.ZIndex = 56
	title.Parent = titlePlate

	-- Герб слева (красные глаза).
	local crest = Instance.new("Frame")
	crest.Name = "Crest"
	crest.AnchorPoint = Vector2.new(0, 0.5)
	crest.Position = UDim2.new(0, 0, 0.55, 0)
	crest.Size = UDim2.fromOffset(CREST_SIZE, CREST_SIZE)
	crest.BackgroundColor3 = Color3.fromRGB(22, 20, 24)
	crest.BorderSizePixel = 0
	crest.ZIndex = 54
	crest.Parent = root
	corner(crest, 6)
	stroke(crest, Color3.fromRGB(120, 100, 60), 1.5, 0.1)

	local function makeEye(xScale: number): Frame
		local eye = Instance.new("Frame")
		eye.BackgroundColor3 = Color3.fromRGB(220, 40, 40)
		eye.Size = UDim2.fromOffset(7, 5)
		eye.AnchorPoint = Vector2.new(0.5, 0.5)
		eye.Position = UDim2.new(xScale, 0, 0.42, 0)
		eye.BorderSizePixel = 0
		eye.ZIndex = 55
		eye.Parent = crest
		corner(eye, 2)
		local glow = Instance.new("Frame")
		glow.BackgroundColor3 = Color3.fromRGB(255, 80, 60)
		glow.BackgroundTransparency = 0.45
		glow.Size = UDim2.fromOffset(11, 8)
		glow.AnchorPoint = Vector2.new(0.5, 0.5)
		glow.Position = UDim2.fromScale(0.5, 0.5)
		glow.BorderSizePixel = 0
		glow.ZIndex = 54
		glow.Parent = eye
		corner(glow, 3)
		return eye
	end
	makeEye(0.32)
	makeEye(0.68)

	-- Рамка бара.
	local frame = Instance.new("Frame")
	frame.Name = "Frame"
	frame.AnchorPoint = Vector2.new(0, 0.5)
	frame.Position = UDim2.new(0, CREST_SIZE * 0.55, 0.58, 0)
	frame.Size = UDim2.fromOffset(BAR_WIDTH, BAR_HEIGHT)
	frame.BackgroundColor3 = Color3.fromRGB(18, 16, 20)
	frame.BorderSizePixel = 0
	frame.ZIndex = 51
	frame.Parent = root
	corner(frame, 4)
	stroke(frame, Color3.fromRGB(140, 115, 55), 2, 0.05)

	local inner = Instance.new("Frame")
	inner.Name = "Inner"
	inner.BackgroundColor3 = Color3.fromRGB(10, 8, 10)
	inner.BorderSizePixel = 0
	inner.Position = UDim2.fromOffset(4, 5)
	inner.Size = UDim2.new(1, -8, 1, -10)
	inner.ZIndex = 52
	inner.Parent = frame
	corner(inner, 2)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = Color3.fromRGB(160, 28, 32)
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(1, 1)
	fill.ZIndex = 53
	fill.Parent = inner
	corner(fill, 2)
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(210, 55, 55)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(150, 25, 30)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(90, 12, 18)),
	})
	grad.Rotation = 90
	grad.Parent = fill

	-- Опциональная картинка поверх (если зальют rbxassetid).
	local art = Instance.new("ImageLabel")
	art.Name = "Art"
	art.BackgroundTransparency = 1
	art.Size = UDim2.fromScale(1, 1)
	art.ScaleType = Enum.ScaleType.Fit
	art.Visible = false
	art.ZIndex = 57
	art.Parent = root

	local hpLabel = Instance.new("TextLabel")
	hpLabel.Name = "HpLabel"
	hpLabel.BackgroundTransparency = 1
	hpLabel.AnchorPoint = Vector2.new(1, 0.5)
	hpLabel.Position = UDim2.new(1, -10, 0.58, 0)
	hpLabel.Size = UDim2.fromOffset(70, 16)
	hpLabel.Font = Enum.Font.GothamBold
	hpLabel.TextSize = 12
	hpLabel.TextXAlignment = Enum.TextXAlignment.Right
	hpLabel.TextColor3 = Color3.fromRGB(255, 230, 200)
	hpLabel.TextStrokeColor3 = Color3.fromRGB(20, 10, 10)
	hpLabel.TextStrokeTransparency = 0.4
	hpLabel.Text = "0/0"
	hpLabel.ZIndex = 58
	hpLabel.Parent = root

	local lastCur = 0
	local lastMax = 1
	local useArt = false

	local function applyFill(cur: number, maxHealth: number)
		local m = math.max(1, maxHealth)
		local c = math.clamp(cur, 0, m)
		lastCur = c
		lastMax = m
		local ratio = c / m
		hpLabel.Text = string.format("%d/%d", math.floor(c + 0.5), math.floor(m + 0.5))
		if not useArt then
			fill.Size = UDim2.new(ratio, 0, 1, 0)
		end
	end

	local handle: Handle = {
		Root = root,
		SetHealth = function(current: number, maxHealth: number)
			applyFill(current, maxHealth)
		end,
		SetTitle = function(text: string)
			title.Text = if text ~= "" then text else "Tree Golem"
			-- Подгонка ширины пластины под текст.
			local len = math.clamp(#title.Text * 8 + 16, 90, 180)
			titlePlate.Size = UDim2.fromOffset(len, 18)
		end,
		SetImage = function(imageId: string)
			if imageId ~= "" then
				art.Image = imageId
				art.Visible = true
				useArt = true
				frame.Visible = false
				crest.Visible = false
				titlePlate.Visible = true
			else
				art.Image = ""
				art.Visible = false
				useArt = false
				frame.Visible = true
				crest.Visible = true
			end
			applyFill(lastCur, lastMax)
		end,
		SetVisible = function(visible: boolean)
			root.Visible = visible
		end,
		Destroy = function()
			root:Destroy()
		end,
	}

	root:GetPropertyChangedSignal("Visible"):Connect(function()
		if not root.Visible then
			return
		end
		local w = BAR_WIDTH + CREST_SIZE * 0.45
		local h = BAR_HEIGHT + 22
		root.Size = UDim2.fromOffset(w * 0.92, h * 0.92)
		TweenService:Create(
			root,
			TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.fromOffset(w, h) }
		):Play()
	end)

	return handle
end

return BossHealthBar
