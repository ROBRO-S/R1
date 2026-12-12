--!strict
-- UI лобби: выбор слота мира, имя, Start / countdown.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes", 30)
if not remotesFolder then
	warn("[LobbyParty] Remotes missing")
	return
end

local function waitRemote(name: string): RemoteEvent?
	local remote = remotesFolder:WaitForChild(name, 15)
	if remote and remote:IsA("RemoteEvent") then
		return remote
	end
	return nil
end

local PartyOpenUI = waitRemote("PartyOpenUI")
local PartySlotsUpdate = waitRemote("PartySlotsUpdate")
local PartySelectSlot = waitRemote("PartySelectSlot")
local PartySetName = waitRemote("PartySetName")
local PartyStart = waitRemote("PartyStart")
local PartyToast = waitRemote("PartyToast")

if not (PartyOpenUI and PartySlotsUpdate and PartySelectSlot and PartySetName and PartyStart and PartyToast) then
	warn("[LobbyParty] remotes incomplete")
	return
end

local gui = Instance.new("ScreenGui")
gui.Name = "LobbyPartyGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = playerGui

local toastLabel = Instance.new("TextLabel")
toastLabel.Name = "Toast"
toastLabel.AnchorPoint = Vector2.new(0.5, 0)
toastLabel.Position = UDim2.new(0.5, 0, 0.08, 0)
toastLabel.Size = UDim2.fromOffset(480, 36)
toastLabel.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
toastLabel.BackgroundTransparency = 0.2
toastLabel.Font = Enum.Font.GothamMedium
toastLabel.TextSize = 16
toastLabel.TextColor3 = Color3.new(1, 1, 1)
toastLabel.Text = ""
toastLabel.Visible = false
toastLabel.Parent = gui

local toastCorner = Instance.new("UICorner")
toastCorner.CornerRadius = UDim.new(0, 8)
toastCorner.Parent = toastLabel

local panel = Instance.new("Frame")
panel.Name = "PartyPanel"
panel.AnchorPoint = Vector2.new(0.5, 1)
panel.Position = UDim2.new(0.5, 0, 0.92, 0)
panel.Size = UDim2.fromOffset(360, 280)
panel.BackgroundColor3 = Color3.fromRGB(22, 26, 30)
panel.BackgroundTransparency = 0.1
panel.Visible = false
panel.Parent = gui

local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 10)
panelCorner.Parent = panel

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Position = UDim2.fromOffset(16, 12)
title.Size = UDim2.new(1, -32, 0, 28)
title.Font = Enum.Font.GothamBold
title.TextSize = 20
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = Color3.new(1, 1, 1)
title.Text = "Create World"
title.Parent = panel

local membersLabel = Instance.new("TextLabel")
membersLabel.BackgroundTransparency = 1
membersLabel.Position = UDim2.fromOffset(16, 44)
membersLabel.Size = UDim2.new(1, -32, 0, 20)
membersLabel.Font = Enum.Font.Gotham
membersLabel.TextSize = 14
membersLabel.TextXAlignment = Enum.TextXAlignment.Left
membersLabel.TextColor3 = Color3.fromRGB(180, 190, 200)
membersLabel.Text = "Party: 1/4"
membersLabel.Parent = panel

local nameBox = Instance.new("TextBox")
nameBox.Name = "WorldName"
nameBox.Position = UDim2.fromOffset(16, 72)
nameBox.Size = UDim2.new(1, -32, 0, 32)
nameBox.BackgroundColor3 = Color3.fromRGB(36, 42, 48)
nameBox.Font = Enum.Font.Gotham
nameBox.TextSize = 16
nameBox.TextColor3 = Color3.new(1, 1, 1)
nameBox.PlaceholderText = "World name"
nameBox.Text = "New World"
nameBox.ClearTextOnFocus = false
nameBox.Visible = false
nameBox.Parent = panel

local nameCorner = Instance.new("UICorner")
nameCorner.CornerRadius = UDim.new(0, 6)
nameCorner.Parent = nameBox

local slotsFrame = Instance.new("Frame")
slotsFrame.Name = "Slots"
slotsFrame.BackgroundTransparency = 1
slotsFrame.Position = UDim2.fromOffset(16, 112)
slotsFrame.Size = UDim2.new(1, -32, 0, 96)
slotsFrame.Parent = panel

local slotsLayout = Instance.new("UIListLayout")
slotsLayout.FillDirection = Enum.FillDirection.Horizontal
slotsLayout.Padding = UDim.new(0, 8)
slotsLayout.Parent = slotsFrame

local slotButtons: { TextButton } = {}
local selectedSlot: number? = nil
local currentMode: string? = nil
local isLeader = false

local function styleSlot(btn: TextButton, empty: boolean, selected: boolean)
	if selected then
		btn.BackgroundColor3 = Color3.fromRGB(70, 120, 80)
	elseif empty then
		btn.BackgroundColor3 = Color3.fromRGB(40, 44, 50)
	else
		btn.BackgroundColor3 = Color3.fromRGB(50, 60, 90)
	end
end

for i = 1, 3 do
	local btn = Instance.new("TextButton")
	btn.Name = "Slot" .. i
	btn.Size = UDim2.new(1 / 3, -6, 1, 0)
	btn.Font = Enum.Font.GothamMedium
	btn.TextSize = 13
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.TextWrapped = true
	btn.AutoButtonColor = true
	btn.Text = "Slot " .. i .. "\nEmpty"
	btn.Parent = slotsFrame

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = btn

	styleSlot(btn, true, false)
	btn.MouseButton1Click:Connect(function()
		if not isLeader then
			return
		end
		selectedSlot = i
		PartySelectSlot:FireServer(i)
	end)
	slotButtons[i] = btn
end

local countdownLabel = Instance.new("TextLabel")
countdownLabel.BackgroundTransparency = 1
countdownLabel.Position = UDim2.fromOffset(16, 216)
countdownLabel.Size = UDim2.new(1, -32, 0, 20)
countdownLabel.Font = Enum.Font.Gotham
countdownLabel.TextSize = 14
countdownLabel.TextColor3 = Color3.fromRGB(220, 200, 120)
countdownLabel.TextXAlignment = Enum.TextXAlignment.Left
countdownLabel.Text = ""
countdownLabel.Parent = panel

local startBtn = Instance.new("TextButton")
startBtn.Name = "Start"
startBtn.Position = UDim2.fromOffset(16, 240)
startBtn.Size = UDim2.new(1, -32, 0, 32)
startBtn.BackgroundColor3 = Color3.fromRGB(60, 140, 80)
startBtn.Font = Enum.Font.GothamBold
startBtn.TextSize = 18
startBtn.TextColor3 = Color3.new(1, 1, 1)
startBtn.Text = "Start"
startBtn.Parent = panel

local startCorner = Instance.new("UICorner")
startCorner.CornerRadius = UDim.new(0, 6)
startCorner.Parent = startBtn

startBtn.MouseButton1Click:Connect(function()
	if not isLeader then
		return
	end
	PartyStart:FireServer()
end)

nameBox.FocusLost:Connect(function()
	if not isLeader or currentMode ~= "create" then
		return
	end
	PartySetName:FireServer(nameBox.Text)
end)

local toastToken = 0
local function showToast(message: string)
	toastToken += 1
	local token = toastToken
	toastLabel.Text = message
	toastLabel.Visible = true
	task.delay(3.5, function()
		if toastToken == token then
			toastLabel.Visible = false
		end
	end)
end

PartyToast.OnClientEvent:Connect(function(message: any)
	if type(message) == "string" then
		showToast(message)
	end
end)

local function applySlots(slots: any, selected: number?)
	if type(slots) ~= "table" then
		return
	end
	selectedSlot = selected
	for i = 1, 3 do
		local info = slots[i]
		local btn = slotButtons[i]
		local empty = true
		local label = "Slot " .. i .. "\nEmpty"
		if type(info) == "table" then
			empty = info.Empty == true
			if not empty then
				label = string.format("Slot %d\n%s", i, tostring(info.Name or "World"))
			elseif currentMode == "create" then
				label = "Slot " .. i .. "\nNew"
			end
		end
		btn.Text = label
		styleSlot(btn, empty, selected == i)
	end
end

PartyOpenUI.OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" then
		return
	end
	if payload.closed == true then
		panel.Visible = false
		isLeader = false
		currentMode = nil
		return
	end

	currentMode = payload.mode
	isLeader = true
	panel.Visible = true
	title.Text = if payload.mode == "load" then "Load World" else "Create World"
	nameBox.Visible = payload.mode == "create"
	if type(payload.worldName) == "string" then
		nameBox.Text = payload.worldName
	end
	applySlots(payload.slots, payload.selectedSlot)
end)

PartySlotsUpdate.OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" then
		return
	end

	local memberCount = 0
	local names = {}
	if type(payload.members) == "table" then
		for i = 1, 4 do
			local m = payload.members[i]
			if type(m) == "table" then
				memberCount += 1
				table.insert(names, tostring(m.Name or "?"))
				if m.UserId == player.UserId then
					isLeader = m.IsLeader == true
				end
			end
		end
	end
	membersLabel.Text = string.format("Party: %d/4  %s", memberCount, table.concat(names, ", "))

	local onPad = false
	if type(payload.members) == "table" then
		for i = 1, 4 do
			local m = payload.members[i]
			if type(m) == "table" and m.UserId == player.UserId then
				onPad = true
				break
			end
		end
	end

	if not onPad then
		panel.Visible = false
		countdownLabel.Text = ""
		return
	end

	-- Гости видят компактную панель без кнопок управления.
	panel.Visible = true
	currentMode = payload.mode
	title.Text = if payload.mode == "load" then "Load World" else "Create World"
	nameBox.Visible = isLeader and payload.mode == "create"
	startBtn.Visible = isLeader
	startBtn.Active = isLeader and payload.starting ~= true
	for i = 1, 3 do
		slotButtons[i].Active = isLeader
		slotButtons[i].AutoButtonColor = isLeader
	end
	if type(payload.worldName) == "string" and isLeader then
		if not nameBox:IsFocused() then
			nameBox.Text = payload.worldName
		end
	end
	if type(payload.selectedSlot) == "number" then
		selectedSlot = payload.selectedSlot
		for i = 1, 3 do
			styleSlot(slotButtons[i], false, selectedSlot == i)
		end
	end

	if type(payload.countdownRemaining) == "number" then
		local left = math.max(0, math.floor(payload.countdownRemaining))
		countdownLabel.Text = if left > 0 then string.format("Starting in %ds…", left) else "Starting…"
	elseif payload.starting == true then
		countdownLabel.Text = "Starting…"
	else
		countdownLabel.Text = ""
	end
end)
