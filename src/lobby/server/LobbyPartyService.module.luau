--!strict
-- Зоны сбора пати в лобби: Create World / Load World, до 4 игроков, телепорт или mock.

local LobbyPartyService = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local TeleportService = game:GetService("TeleportService")

local PlacesConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PlacesConfig"))
local WorldSaveService = require(ServerScriptService:WaitForChild("Shared"):WaitForChild("WorldSaveService"))

export type ZoneMode = "create" | "load"

type PartyState = {
	mode: ZoneMode,
	pads: { BasePart },
	occupants: { [number]: Player? }, -- padIndex 1..PARTY_MAX
	leader: Player?,
	selectedSlot: number?,
	worldName: string,
	countdownEndsAt: number?,
	starting: boolean,
}

local PARTY_MAX = PlacesConfig.PARTY_MAX
local COUNTDOWN_SEC = PlacesConfig.PARTY_COUNTDOWN_SEC
local SLOT_COUNT = PlacesConfig.WORLD_SLOT_COUNT
local BIOME = "World1"
local PAD_CHECK_RADIUS = 3.5
local PAD_Y_TOLERANCE = 4

local parties: { [ZoneMode]: PartyState } = {}
local playerPad: { [Player]: { mode: ZoneMode, padIndex: number } } = {}
local remotesReady = false
local started = false

local function ensureRemotes(): Folder
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not (remotes and remotes:IsA("Folder")) then
		if remotes then
			remotes:Destroy()
		end
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	return remotes
end

local function ensureRemote(name: string): RemoteEvent
	local remotes = ensureRemotes()
	local remote = remotes:FindFirstChild(name)
	if remote and remote:IsA("RemoteEvent") then
		return remote
	end
	if remote then
		remote:Destroy()
	end
	local created = Instance.new("RemoteEvent")
	created.Name = name
	created.Parent = remotes
	return created
end

local function toast(player: Player, message: string)
	ensureRemote("PartyToast"):FireClient(player, message)
end

local function makePad(name: string, position: Vector3, color: Color3): BasePart
	local pad = Instance.new("Part")
	pad.Name = name
	pad.Size = Vector3.new(6, 1, 6)
	pad.Anchored = true
	pad.CanCollide = true
	pad.Material = Enum.Material.SmoothPlastic
	pad.Color = color
	pad.Position = position
	pad.Parent = workspace

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "PadLabel"
	billboard.Size = UDim2.fromOffset(120, 28)
	billboard.StudsOffset = Vector3.new(0, 3, 0)
	billboard.AlwaysOnTop = true
	billboard.Parent = pad

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 16
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.4
	label.Text = name
	label.Parent = billboard

	return pad
end

local function makeZonePlate(name: string, position: Vector3, color: Color3, size: Vector3?): BasePart
	local plate = Instance.new("Part")
	plate.Name = name
	plate.Size = size or Vector3.new(32, 1, 14)
	plate.Anchored = true
	plate.CanCollide = true
	plate.Material = Enum.Material.Slate
	plate.Color = color
	plate.Position = position
	plate.Parent = workspace

	local gui = Instance.new("BillboardGui")
	gui.Name = "ZoneTitle"
	gui.Size = UDim2.fromOffset(220, 36)
	gui.StudsOffset = Vector3.new(0, 6, 0)
	gui.AlwaysOnTop = true
	gui.Parent = plate

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.fromScale(1, 1)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 22
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextStrokeTransparency = 0.3
	title.Text = if name == "CreateWorldZone" then "Create World" else "Load World"
	title.Parent = gui

	return plate
end

local function buildZones()
	-- Временно без плит Create/Load — сначала ландшафт и пропы острова.
	parties.create = {
		mode = "create",
		pads = {},
		occupants = {},
		leader = nil,
		selectedSlot = nil,
		worldName = "New World",
		countdownEndsAt = nil,
		starting = false,
	}
	parties.load = {
		mode = "load",
		pads = {},
		occupants = {},
		leader = nil,
		selectedSlot = nil,
		worldName = "",
		countdownEndsAt = nil,
		starting = false,
	}
	print("[LobbyParty] zones skipped (landscape pass)")
end

local function partyPlayers(party: PartyState): { Player }
	local list: { Player } = {}
	for i = 1, PARTY_MAX do
		local p = party.occupants[i]
		if p and p.Parent then
			table.insert(list, p)
		end
	end
	return list
end

local function slotSummariesFor(player: Player): { [number]: any }
	local summaries = WorldSaveService.GetSlotSummaries(player.UserId)
	local payload: { [number]: any } = {}
	for i = 1, SLOT_COUNT do
		local s = summaries[i]
		if s then
			payload[i] = {
				Name = s.Name,
				Seed = s.Seed,
				CurrentBiome = s.CurrentBiome,
				Empty = false,
			}
		else
			payload[i] = {
				Name = "",
				Seed = 0,
				CurrentBiome = "",
				Empty = true,
			}
		end
	end
	return payload
end

local function fireOpenUI(player: Player, party: PartyState)
	ensureRemote("PartyOpenUI"):FireClient(player, {
		mode = party.mode,
		selectedSlot = party.selectedSlot,
		worldName = party.worldName,
		slots = slotSummariesFor(player),
		countdownRemaining = if party.countdownEndsAt
			then math.max(0, math.ceil(party.countdownEndsAt - os.clock()))
			else nil,
		partyMax = PARTY_MAX,
		slotCount = SLOT_COUNT,
	})
end

local function fireSlotsUpdate(party: PartyState)
	local members = {}
	for i = 1, PARTY_MAX do
		local p = party.occupants[i]
		members[i] = if p then {
			UserId = p.UserId,
			Name = p.DisplayName,
			PadIndex = i,
			IsLeader = party.leader == p,
		} else nil
	end
	local remaining: number? = nil
	if party.countdownEndsAt then
		remaining = math.max(0, math.ceil(party.countdownEndsAt - os.clock()))
	end
	local payload = {
		mode = party.mode,
		members = members,
		leaderUserId = if party.leader then party.leader.UserId else nil,
		selectedSlot = party.selectedSlot,
		worldName = party.worldName,
		countdownRemaining = remaining,
		starting = party.starting,
	}
	for _, p in partyPlayers(party) do
		ensureRemote("PartySlotsUpdate"):FireClient(p, payload)
	end
	if party.leader then
		fireOpenUI(party.leader, party)
	end
end

local function clearPad(party: PartyState, padIndex: number)
	local occupant = party.occupants[padIndex]
	if occupant then
		playerPad[occupant] = nil
		party.occupants[padIndex] = nil
	end
end

local function leaveParty(player: Player)
	local info = playerPad[player]
	if not info then
		return
	end
	local party = parties[info.mode]
	if not party then
		playerPad[player] = nil
		return
	end
	local wasLeader = party.leader == player
	clearPad(party, info.padIndex)
	if wasLeader then
		party.leader = nil
		party.selectedSlot = nil
		party.countdownEndsAt = nil
		party.starting = false
		-- Лидер ушёл — освобождаем всю зону.
		for i = 1, PARTY_MAX do
			local other = party.occupants[i]
			if other then
				playerPad[other] = nil
				party.occupants[i] = nil
				toast(other, "Party leader left.")
				ensureRemote("PartyOpenUI"):FireClient(other, { mode = party.mode, closed = true })
			end
		end
	else
		-- Новый лидер не назначаем: pad 1 всегда лидер.
	end
	fireSlotsUpdate(party)
end

local function tryAssignPad(player: Player, mode: ZoneMode, padIndex: number): boolean
	local party = parties[mode]
	if not party or party.starting then
		return false
	end
	if playerPad[player] then
		if playerPad[player].mode == mode and playerPad[player].padIndex == padIndex then
			return true
		end
		leaveParty(player)
	end

	local existing = party.occupants[padIndex]
	if existing and existing ~= player then
		return false
	end

	if padIndex == 1 then
		if party.leader and party.leader ~= player then
			return false
		end
		party.leader = player
		party.occupants[1] = player
		playerPad[player] = { mode = mode, padIndex = 1 }
		if party.selectedSlot == nil then
			-- Автовыбор: create → первый пустой; load → первый занятый.
			local summaries = WorldSaveService.GetSlotSummaries(player.UserId)
			if mode == "create" then
				for i = 1, SLOT_COUNT do
					if summaries[i] == nil then
						party.selectedSlot = i
						break
					end
				end
			else
				for i = 1, SLOT_COUNT do
					if summaries[i] ~= nil then
						party.selectedSlot = i
						break
					end
				end
			end
		end
		fireSlotsUpdate(party)
		return true
	end

	-- Гости только если есть лидер.
	if not party.leader then
		toast(player, "Wait for the party leader on pad 1.")
		return false
	end
	party.occupants[padIndex] = player
	playerPad[player] = { mode = mode, padIndex = padIndex }
	fireSlotsUpdate(party)
	return true
end

local function playerOnPad(player: Player, pad: BasePart): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return false
	end
	local delta = root.Position - pad.Position
	local flat = Vector3.new(delta.X, 0, delta.Z).Magnitude
	return flat <= PAD_CHECK_RADIUS and math.abs(delta.Y) <= PAD_Y_TOLERANCE
end

local function scanPads()
	for _, party in pairs(parties) do
		-- Сначала снимаем тех, кто ушёл с pad.
		for i = 1, PARTY_MAX do
			local p = party.occupants[i]
			local pad = party.pads[i]
			if p and pad then
				if not p.Parent or not playerOnPad(p, pad) then
					if party.leader == p then
						leaveParty(p)
					else
						clearPad(party, i)
						fireSlotsUpdate(party)
					end
				end
			end
		end
	end

	for _, player in Players:GetPlayers() do
		if not playerPad[player] then
			for mode, party in pairs(parties) do
				if not party.starting then
					local assigned = false
					for i = 1, PARTY_MAX do
						local pad = party.pads[i]
						if pad and party.occupants[i] == nil and playerOnPad(player, pad) then
							tryAssignPad(player, mode, i)
							assigned = true
							break
						end
					end
					if assigned then
						break
					end
				end
			end
		end
	end
end

local function validateStart(party: PartyState, leader: Player): string?
	if party.leader ~= leader then
		return "Only the party leader can start."
	end
	if party.occupants[1] ~= leader then
		return "Stand on the leader pad."
	end
	local slot = party.selectedSlot
	if type(slot) ~= "number" then
		return "Select a world slot."
	end
	local summaries = WorldSaveService.GetSlotSummaries(leader.UserId)
	local occupied = summaries[slot] ~= nil
	if party.mode == "create" then
		if occupied then
			return "That slot already has a world."
		end
	else
		if not occupied then
			return "That slot is empty."
		end
	end
	return nil
end

local function beginCountdown(party: PartyState)
	if party.countdownEndsAt ~= nil or party.starting then
		return
	end
	party.countdownEndsAt = os.clock() + COUNTDOWN_SEC
	fireSlotsUpdate(party)
end

local function doStart(party: PartyState)
	local leader = party.leader
	if not leader or party.starting then
		return
	end
	local err = validateStart(party, leader)
	if err then
		toast(leader, err)
		party.countdownEndsAt = nil
		fireSlotsUpdate(party)
		return
	end

	party.starting = true
	party.countdownEndsAt = nil
	fireSlotsUpdate(party)

	local slotId = party.selectedSlot :: number
	local members = partyPlayers(party)

	if party.mode == "create" then
		local created, createErr = WorldSaveService.CreateWorld(leader, slotId, party.worldName)
		if not created then
			toast(leader, createErr or "Create failed.")
			party.starting = false
			fireSlotsUpdate(party)
			return
		end
	end

	local code, reserveErr = WorldSaveService.GetOrReserveServer(leader.UserId, slotId, BIOME)
	if not code then
		toast(leader, reserveErr or "Reserve failed.")
		party.starting = false
		fireSlotsUpdate(party)
		return
	end

	local teleportData = {
		HostUserId = leader.UserId,
		SlotId = slotId,
		BiomeName = BIOME,
	}

	print(string.format(
		"[LobbyParty] Start mode=%s host=%d slot=%d party=%d code=%s mock=%s",
		party.mode,
		leader.UserId,
		slotId,
		#members,
		code,
		tostring(PlacesConfig.DEBUG_MOCK_TELEPORT)
	))

	if PlacesConfig.DEBUG_MOCK_TELEPORT then
		for _, p in members do
			toast(p, string.format(
				"Mock teleport — would go to World1 (Host=%d Slot=%d).",
				leader.UserId,
				slotId
			))
		end
		party.starting = false
		fireSlotsUpdate(party)
		return
	end

	local placeId = PlacesConfig.World1
	local ok, teleportErr = pcall(function()
		TeleportService:TeleportToPrivateServer(placeId, code, members, nil, teleportData)
	end)
	if not ok then
		warn("[LobbyParty] Teleport failed: " .. tostring(teleportErr))
		for _, p in members do
			toast(p, "Teleport failed.")
		end
		party.starting = false
		fireSlotsUpdate(party)
	end
end

local function wireRemotes()
	if remotesReady then
		return
	end
	remotesReady = true

	ensureRemote("PartySelectSlot").OnServerEvent:Connect(function(player: Player, slotId: any)
		local info = playerPad[player]
		if not info then
			return
		end
		local party = parties[info.mode]
		if not party or party.leader ~= player or party.starting then
			return
		end
		if type(slotId) ~= "number" then
			return
		end
		local slot = math.floor(slotId)
		if slot < 1 or slot > SLOT_COUNT then
			return
		end
		party.selectedSlot = slot
		party.countdownEndsAt = nil
		fireSlotsUpdate(party)
	end)

	ensureRemote("PartySetName").OnServerEvent:Connect(function(player: Player, name: any)
		local info = playerPad[player]
		if not info or info.mode ~= "create" then
			return
		end
		local party = parties[info.mode]
		if not party or party.leader ~= player or party.starting then
			return
		end
		if type(name) ~= "string" then
			return
		end
		local cleaned = string.gsub(name, "^%s+", "")
		cleaned = string.gsub(cleaned, "%s+$", "")
		if cleaned == "" then
			cleaned = "New World"
		end
		if #cleaned > 32 then
			cleaned = string.sub(cleaned, 1, 32)
		end
		party.worldName = cleaned
		fireSlotsUpdate(party)
	end)

	ensureRemote("PartyStart").OnServerEvent:Connect(function(player: Player)
		local info = playerPad[player]
		if not info then
			return
		end
		local party = parties[info.mode]
		if not party or party.leader ~= player then
			toast(player, "Only the party leader can start.")
			return
		end
		local err = validateStart(party, player)
		if err then
			toast(player, err)
			return
		end
		-- Немедленный старт по кнопке (таймер — запасной путь).
		doStart(party)
	end)
end

function LobbyPartyService.Start()
	if started then
		return
	end
	started = true

	buildZones()
	wireRemotes()

	for _, player in Players:GetPlayers() do
		WorldSaveService.EnsurePlayer(player)
	end
	Players.PlayerAdded:Connect(function(player)
		WorldSaveService.EnsurePlayer(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		leaveParty(player)
	end)

	local lastCountdownPush = 0
	RunService.Heartbeat:Connect(function()
		scanPads()
		local now = os.clock()
		local pushCountdown = (now - lastCountdownPush) >= 0.5
		if pushCountdown then
			lastCountdownPush = now
		end
		for _, party in pairs(parties) do
			if party.countdownEndsAt and not party.starting and party.leader then
				if now >= party.countdownEndsAt then
					doStart(party)
				elseif pushCountdown then
					fireSlotsUpdate(party)
				end
			elseif party.leader and party.selectedSlot and not party.countdownEndsAt and not party.starting then
				-- Авто-таймер после выбора слота лидером.
				beginCountdown(party)
			end
		end
	end)

	print(string.format(
		"[LobbyParty] ready | mockTeleport=%s partyMax=%d countdown=%ds",
		tostring(PlacesConfig.DEBUG_MOCK_TELEPORT),
		PARTY_MAX,
		COUNTDOWN_SEC
	))
end

return LobbyPartyService
