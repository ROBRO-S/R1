--!strict
-- Сессия мира World1: Seed, дельта RemovedNaturalIds/Buildings, автосейв.

local WorldSession = {}

local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

local WorldSaveService = require(ServerScriptService:WaitForChild("Shared"):WaitForChild("WorldSaveService"))

export type BuildingEntry = {
	ItemId: string,
	CFrame: { number },
	CustomData: { [string]: any }?,
}

export type SessionInfo = {
	hostUserId: number,
	slotId: number,
	biomeName: string,
	seed: number,
	worldName: string,
	fromTeleport: boolean,
}

local ATTR_NATURAL_ID = "NaturalId"
local FALLBACK_SEED = 12345
local FALLBACK_BIOME = "World1"

local active: SessionInfo? = nil
local removedSet: { [string]: boolean } = {}
local buildings: { BuildingEntry } = {}
local dirty = false
local saving = false
local boundClose = false

local function listFromSet(set: { [string]: boolean }): { string }
	local list: { string } = {}
	for id in pairs(set) do
		table.insert(list, id)
	end
	table.sort(list)
	return list
end

local function setFromList(list: { string }?): { [string]: boolean }
	local set: { [string]: boolean } = {}
	if type(list) ~= "table" then
		return set
	end
	for _, id in ipairs(list) do
		if type(id) == "string" and id ~= "" then
			set[id] = true
		end
	end
	return set
end

function WorldSession.NaturalIdAttr(): string
	return ATTR_NATURAL_ID
end

function WorldSession.MakeNaturalId(kind: string, x: number, z: number, cellSize: number): string
	local cell = if cellSize > 0 then cellSize else 4
	return string.format("%s:%d:%d", kind, math.floor(x / cell), math.floor(z / cell))
end

function WorldSession.Get(): SessionInfo?
	return active
end

function WorldSession.GetSeed(): number
	return if active then active.seed else FALLBACK_SEED
end

function WorldSession.GetRemovedList(): { string }
	return listFromSet(removedSet)
end

function WorldSession.GetRemovedSet(): { [string]: boolean }
	return removedSet
end

function WorldSession.GetBuildings(): { BuildingEntry }
	return buildings
end

function WorldSession.IsRemoved(naturalId: string): boolean
	return removedSet[naturalId] == true
end

function WorldSession.MarkRemoved(naturalId: string)
	if type(naturalId) ~= "string" or naturalId == "" then
		return
	end
	if removedSet[naturalId] then
		return
	end
	removedSet[naturalId] = true
	dirty = true
end

function WorldSession.ClearRemoved(naturalId: string)
	if type(naturalId) ~= "string" or naturalId == "" then
		return
	end
	if not removedSet[naturalId] then
		return
	end
	removedSet[naturalId] = nil
	dirty = true
end

function WorldSession.MarkRemovedFromInstance(inst: Instance?)
	if not inst then
		return
	end
	local id = inst:GetAttribute(ATTR_NATURAL_ID)
	if type(id) == "string" then
		WorldSession.MarkRemoved(id)
	end
end

function WorldSession.ApplyBuildings(list: { BuildingEntry }?)
	-- Stub: системы строительства ещё нет. Сохраняем список для сейва.
	buildings = {}
	if type(list) ~= "table" then
		return
	end
	for _, entry in ipairs(list) do
		if type(entry) == "table" and type(entry.ItemId) == "string" and type(entry.CFrame) == "table" then
			table.insert(buildings, entry)
		end
	end
	if #buildings > 0 then
		print(string.format("[WorldSession] ApplyBuildings stub: %d entries (no builder yet)", #buildings))
	end
end

function WorldSession.SaveDelta(reason: string?): boolean
	if not active then
		return false
	end
	if saving then
		return false
	end
	saving = true
	local ok = WorldSaveService.SaveWorldDelta(active.hostUserId, active.slotId, active.biomeName, {
		RemovedNaturalIds = listFromSet(removedSet),
		Buildings = buildings,
	})
	saving = false
	if ok then
		dirty = false
		print(string.format(
			"[WorldSession] saved delta (%s) host=%d slot=%d removed=%d",
			reason or "manual",
			active.hostUserId,
			active.slotId,
			#listFromSet(removedSet)
		))
	end
	return ok
end

local function beginSession(info: SessionInfo, removed: { string }?, buildingList: { BuildingEntry }?)
	active = info
	removedSet = setFromList(removed)
	WorldSession.ApplyBuildings(buildingList)
	dirty = false
	print(string.format(
		"[WorldSession] begin host=%d slot=%d biome=%s seed=%d teleport=%s removed=%d",
		info.hostUserId,
		info.slotId,
		info.biomeName,
		info.seed,
		tostring(info.fromTeleport),
		#listFromSet(removedSet)
	))
end

-- Ждём первого игрока (TeleportData) или Studio-фоллбэк.
function WorldSession.Bootstrap(timeoutSec: number?): SessionInfo
	local timeout = timeoutSec or 8
	local deadline = os.clock() + timeout
	local player: Player? = Players:GetPlayers()[1]
	while not player and os.clock() < deadline do
		task.wait(0.1)
		player = Players:GetPlayers()[1]
	end

	if player then
		local join = player:GetJoinData()
		local td = join and join.TeleportData
		if type(td) == "table"
			and type(td.HostUserId) == "number"
			and type(td.SlotId) == "number"
			and type(td.BiomeName) == "string"
		then
			local state, err = WorldSaveService.LoadWorldState(td.HostUserId, td.SlotId, td.BiomeName)
			if state then
				beginSession({
					hostUserId = td.HostUserId,
					slotId = td.SlotId,
					biomeName = td.BiomeName,
					seed = state.Seed,
					worldName = state.Name,
					fromTeleport = true,
				}, state.RemovedNaturalIds, state.Buildings)
				return active :: SessionInfo
			end
			warn("[WorldSession] LoadWorldState failed: " .. tostring(err) .. " — fallback seed")
		end
	end

	-- Прямой запуск в Studio / без TeleportData.
	local hostId = if player then player.UserId else 0
	beginSession({
		hostUserId = hostId,
		slotId = 1,
		biomeName = FALLBACK_BIOME,
		seed = FALLBACK_SEED,
		worldName = "Dev World",
		fromTeleport = false,
	}, {}, {})
	return active :: SessionInfo
end

function WorldSession.BindAutosave()
	if boundClose then
		return
	end
	boundClose = true

	game:BindToClose(function()
		if active then
			WorldSession.SaveDelta("BindToClose")
		end
	end)

	Players.PlayerRemoving:Connect(function()
		task.defer(function()
			if active and #Players:GetPlayers() == 0 and dirty then
				WorldSession.SaveDelta("lastPlayerLeaving")
			end
		end)
	end)
end

return WorldSession
