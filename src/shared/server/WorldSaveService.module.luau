--!strict
-- Сейвы миров игрока (слоты) + reserved-server коды по биому.

local WorldSaveService = {}

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local PlacesConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PlacesConfig"))

export type BuildingEntry = {
	ItemId: string,
	CFrame: { number },
	CustomData: { [string]: any }?,
}

export type WorldSlot = {
	Name: string,
	Seed: number,
	CurrentBiome: string,
	ServerCodes: { [string]: string },
	RemovedNaturalIds: { [string]: { string } },
	Buildings: { [string]: { BuildingEntry } },
	UpdatedAt: number,
}

export type PlayerWorlds = {
	Worlds: { [number]: WorldSlot? },
}

export type WorldState = {
	Name: string,
	Seed: number,
	CurrentBiome: string,
	RemovedNaturalIds: { string },
	Buildings: { BuildingEntry },
	SlotId: number,
	BiomeName: string,
}

export type WorldDelta = {
	RemovedNaturalIds: { string }?,
	Buildings: { BuildingEntry }?,
}

local STORE_NAME = "R1_Worlds_v1"
local SLOT_COUNT = PlacesConfig.WORLD_SLOT_COUNT
local DEFAULT_BIOME = "World1"

local store: DataStore? = nil
local memory: { [string]: PlayerWorlds } = {}

if not RunService:IsStudio() then
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	else
		warn("[WorldSaveService] DataStore недоступен: " .. tostring(result))
	end
end

local function keyFor(userId: number): string
	return "u_" .. tostring(userId)
end

local function emptyWorlds(): PlayerWorlds
	return {
		Worlds = {},
	}
end

local function cloneList(list: { any }?): { any }
	local out = {}
	if type(list) ~= "table" then
		return out
	end
	for i, v in ipairs(list) do
		out[i] = v
	end
	return out
end

local function cloneStringMap(map: { [string]: any }?): { [string]: any }
	local out: { [string]: any } = {}
	if type(map) ~= "table" then
		return out
	end
	for k, v in pairs(map) do
		if type(v) == "table" then
			out[k] = cloneList(v)
		else
			out[k] = v
		end
	end
	return out
end

local function sanitizeSlot(raw: any): WorldSlot?
	if type(raw) ~= "table" then
		return nil
	end
	local name = raw.Name
	local seed = raw.Seed
	if type(name) ~= "string" or name == "" then
		return nil
	end
	if type(seed) ~= "number" then
		return nil
	end
	local biome = raw.CurrentBiome
	if type(biome) ~= "string" or biome == "" then
		biome = DEFAULT_BIOME
	end
	local serverCodes: { [string]: string } = {}
	if type(raw.ServerCodes) == "table" then
		for k, v in pairs(raw.ServerCodes) do
			if type(k) == "string" and type(v) == "string" and v ~= "" then
				serverCodes[k] = v
			end
		end
	end
	local removed: { [string]: { string } } = {}
	if type(raw.RemovedNaturalIds) == "table" then
		for biomeName, list in pairs(raw.RemovedNaturalIds) do
			if type(biomeName) == "string" and type(list) == "table" then
				local ids: { string } = {}
				for _, id in ipairs(list) do
					if type(id) == "string" and id ~= "" then
						table.insert(ids, id)
					end
				end
				removed[biomeName] = ids
			end
		end
	end
	local buildings: { [string]: { BuildingEntry } } = {}
	if type(raw.Buildings) == "table" then
		for biomeName, list in pairs(raw.Buildings) do
			if type(biomeName) == "string" and type(list) == "table" then
				local entries: { BuildingEntry } = {}
				for _, entry in ipairs(list) do
					if type(entry) == "table" and type(entry.ItemId) == "string" and type(entry.CFrame) == "table" then
						table.insert(entries, {
							ItemId = entry.ItemId,
							CFrame = cloneList(entry.CFrame) :: { number },
							CustomData = if type(entry.CustomData) == "table" then entry.CustomData else {},
						})
					end
				end
				buildings[biomeName] = entries
			end
		end
	end
	local updatedAt = raw.UpdatedAt
	if type(updatedAt) ~= "number" then
		updatedAt = 0
	end
	return {
		Name = name,
		Seed = math.floor(seed),
		CurrentBiome = biome,
		ServerCodes = serverCodes,
		RemovedNaturalIds = removed,
		Buildings = buildings,
		UpdatedAt = updatedAt,
	}
end

local function sanitizeWorlds(raw: any): PlayerWorlds
	local out = emptyWorlds()
	if type(raw) ~= "table" or type(raw.Worlds) ~= "table" then
		return out
	end
	for slotId = 1, SLOT_COUNT do
		local slot = sanitizeSlot(raw.Worlds[slotId])
		if slot then
			out.Worlds[slotId] = slot
		end
	end
	return out
end

local function deepCopyWorlds(data: PlayerWorlds): PlayerWorlds
	local encoded = HttpService:JSONEncode(data)
	local decoded = HttpService:JSONDecode(encoded)
	return sanitizeWorlds(decoded)
end

local function loadRaw(userId: number): PlayerWorlds
	local key = keyFor(userId)
	if memory[key] then
		return deepCopyWorlds(memory[key])
	end
	if store then
		local ok, result = pcall(function()
			return store:GetAsync(key)
		end)
		if ok and result ~= nil then
			local parsed = sanitizeWorlds(result)
			memory[key] = deepCopyWorlds(parsed)
			return parsed
		end
		if not ok then
			warn("[WorldSaveService] GetAsync failed: " .. tostring(result))
		end
	end
	local empty = emptyWorlds()
	memory[key] = deepCopyWorlds(empty)
	return empty
end

local function saveRaw(userId: number, data: PlayerWorlds): boolean
	local key = keyFor(userId)
	local cleaned = sanitizeWorlds(data)
	memory[key] = deepCopyWorlds(cleaned)
	if not store then
		print(string.format(
			"[WorldSaveService] memory save userId=%d slots=%d",
			userId,
			(function()
				local n = 0
				for i = 1, SLOT_COUNT do
					if cleaned.Worlds[i] then
						n += 1
					end
				end
				return n
			end)()
		))
		return true
	end
	local ok, err = pcall(function()
		store:SetAsync(key, cleaned)
	end)
	if not ok then
		warn("[WorldSaveService] SetAsync failed: " .. tostring(err))
		return false
	end
	return true
end

local function clampSlot(slotId: number): number?
	local n = math.floor(slotId)
	if n < 1 or n > SLOT_COUNT then
		return nil
	end
	return n
end

function WorldSaveService.SlotCount(): number
	return SLOT_COUNT
end

function WorldSaveService.GetPlayerWorlds(userId: number): PlayerWorlds
	return loadRaw(userId)
end

function WorldSaveService.CreateWorld(hostPlayer: Player, slotId: number, worldName: string): (WorldSlot?, string?)
	local slot = clampSlot(slotId)
	if not slot then
		return nil, "Invalid slot"
	end
	local name = string.gsub(worldName or "", "^%s+", "")
	name = string.gsub(name, "%s+$", "")
	if name == "" then
		name = "World " .. tostring(slot)
	end
	if #name > 32 then
		name = string.sub(name, 1, 32)
	end

	local data = loadRaw(hostPlayer.UserId)
	if data.Worlds[slot] ~= nil then
		return nil, "Slot occupied"
	end

	local seed = Random.new():NextInteger(1, 2147483647)
	local created: WorldSlot = {
		Name = name,
		Seed = seed,
		CurrentBiome = DEFAULT_BIOME,
		ServerCodes = {},
		RemovedNaturalIds = {
			[DEFAULT_BIOME] = {},
		},
		Buildings = {
			[DEFAULT_BIOME] = {},
		},
		UpdatedAt = os.time(),
	}
	data.Worlds[slot] = created
	if not saveRaw(hostPlayer.UserId, data) then
		return nil, "Save failed"
	end
	print(string.format(
		"[WorldSaveService] CreateWorld user=%d slot=%d seed=%d name=%s",
		hostPlayer.UserId,
		slot,
		seed,
		name
	))
	return created, nil
end

function WorldSaveService.GetOrReserveServer(hostUserId: number, slotId: number, biomeName: string): (string?, string?)
	local slot = clampSlot(slotId)
	if not slot then
		return nil, "Invalid slot"
	end
	local biome = if type(biomeName) == "string" and biomeName ~= "" then biomeName else DEFAULT_BIOME
	local placeId = PlacesConfig.PlaceIdForBiome(biome)
	if not placeId then
		return nil, "Unknown biome"
	end

	local data = loadRaw(hostUserId)
	local world = data.Worlds[slot]
	if not world then
		return nil, "World missing"
	end

	local existing = world.ServerCodes[biome]
	if type(existing) == "string" and existing ~= "" then
		return existing, nil
	end

	if PlacesConfig.DEBUG_MOCK_TELEPORT or RunService:IsStudio() then
		local mockCode = string.format("MOCK_%d_%d_%s", hostUserId, slot, biome)
		world.ServerCodes[biome] = mockCode
		world.UpdatedAt = os.time()
		data.Worlds[slot] = world
		saveRaw(hostUserId, data)
		return mockCode, nil
	end

	local ok, codeOrErr = pcall(function()
		return TeleportService:ReserveServer(placeId)
	end)
	if not ok or type(codeOrErr) ~= "string" or codeOrErr == "" then
		return nil, "ReserveServer failed: " .. tostring(codeOrErr)
	end

	world.ServerCodes[biome] = codeOrErr
	world.CurrentBiome = biome
	world.UpdatedAt = os.time()
	data.Worlds[slot] = world
	if not saveRaw(hostUserId, data) then
		return nil, "Save failed"
	end
	return codeOrErr, nil
end

function WorldSaveService.LoadWorldState(hostUserId: number, slotId: number, biomeName: string): (WorldState?, string?)
	local slot = clampSlot(slotId)
	if not slot then
		return nil, "Invalid slot"
	end
	local biome = if type(biomeName) == "string" and biomeName ~= "" then biomeName else DEFAULT_BIOME
	local data = loadRaw(hostUserId)
	local world = data.Worlds[slot]
	if not world then
		return nil, "World missing"
	end
	local removed = world.RemovedNaturalIds[biome]
	local buildings = world.Buildings[biome]
	return {
		Name = world.Name,
		Seed = world.Seed,
		CurrentBiome = world.CurrentBiome,
		RemovedNaturalIds = cloneList(removed) :: { string },
		Buildings = cloneList(buildings) :: { BuildingEntry },
		SlotId = slot,
		BiomeName = biome,
	}, nil
end

function WorldSaveService.SaveWorldDelta(hostUserId: number, slotId: number, biomeName: string, deltaData: WorldDelta): boolean
	local slot = clampSlot(slotId)
	if not slot then
		return false
	end
	local biome = if type(biomeName) == "string" and biomeName ~= "" then biomeName else DEFAULT_BIOME
	local data = loadRaw(hostUserId)
	local world = data.Worlds[slot]
	if not world then
		warn("[WorldSaveService] SaveWorldDelta: world missing")
		return false
	end

	if type(deltaData.RemovedNaturalIds) == "table" then
		local ids: { string } = {}
		local seen: { [string]: boolean } = {}
		for _, id in ipairs(deltaData.RemovedNaturalIds) do
			if type(id) == "string" and id ~= "" and not seen[id] then
				seen[id] = true
				table.insert(ids, id)
			end
		end
		world.RemovedNaturalIds[biome] = ids
	end
	if type(deltaData.Buildings) == "table" then
		local entries: { BuildingEntry } = {}
		for _, entry in ipairs(deltaData.Buildings) do
			if type(entry) == "table" and type(entry.ItemId) == "string" and type(entry.CFrame) == "table" then
				table.insert(entries, {
					ItemId = entry.ItemId,
					CFrame = cloneList(entry.CFrame) :: { number },
					CustomData = if type(entry.CustomData) == "table" then entry.CustomData else {},
				})
			end
		end
		world.Buildings[biome] = entries
	end

	world.CurrentBiome = biome
	world.UpdatedAt = os.time()
	data.Worlds[slot] = world
	local ok = saveRaw(hostUserId, data)
	if ok then
		print(string.format(
			"[WorldSaveService] SaveWorldDelta user=%d slot=%d biome=%s removed=%d buildings=%d",
			hostUserId,
			slot,
			biome,
			#(world.RemovedNaturalIds[biome] or {}),
			#(world.Buildings[biome] or {})
		))
	end
	return ok
end

-- Хелпер для UI лобби: краткое описание слотов без тяжёлых массивов.
function WorldSaveService.GetSlotSummaries(userId: number): { [number]: { Name: string, Seed: number, CurrentBiome: string }? }
	local data = loadRaw(userId)
	local out: { [number]: { Name: string, Seed: number, CurrentBiome: string }? } = {}
	for i = 1, SLOT_COUNT do
		local w = data.Worlds[i]
		if w then
			out[i] = {
				Name = w.Name,
				Seed = w.Seed,
				CurrentBiome = w.CurrentBiome,
			}
		else
			out[i] = nil
		end
	end
	return out
end

function WorldSaveService.EnsurePlayer(player: Player)
	-- Прогрев кэша при входе в лобби.
	loadRaw(player.UserId)
end

return WorldSaveService
