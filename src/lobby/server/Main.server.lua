--!strict
-- Каркас Lobby: остров → спавн в лесу у тропинки → декор в фоне.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

Players.CharacterAutoLoads = false

local sharedFolder = ReplicatedStorage:WaitForChild("Shared", 30)
local PlacesConfig = nil
if sharedFolder then
	local mod = sharedFolder:FindFirstChild("PlacesConfig")
	if mod and mod:IsA("ModuleScript") then
		PlacesConfig = require(mod)
	end
end

local LobbyIsland = require(ServerScriptService:WaitForChild("LobbyIsland"))
LobbyIsland.PrepareSpawn()

for _, inst in workspace:GetDescendants() do
	if inst:IsA("SpawnLocation") then
		inst:Destroy()
	end
end

local spawnCf = LobbyIsland.GetSpawnCFrame()
local spawnLocation = Instance.new("SpawnLocation")
spawnLocation.Name = "LobbySpawn"
spawnLocation.Size = Vector3.new(8, 1, 8)
spawnLocation.Anchored = true
spawnLocation.CanCollide = false
spawnLocation.Transparency = 1
spawnLocation.Neutral = true
spawnLocation.Duration = 0
spawnLocation.CFrame = spawnCf
spawnLocation.Parent = workspace

Players.CharacterAutoLoads = true

local function placeCharacter(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		hrp.CFrame = LobbyIsland.GetSpawnCFrame()
	end
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function()
		task.defer(placeCharacter, player)
	end)
	player:LoadCharacter()
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

local LobbyPartyService = require(ServerScriptService:WaitForChild("LobbyPartyService"))
LobbyPartyService.Start()

task.spawn(function()
	LobbyIsland.GenerateWorld()
end)

local lobbyId = if PlacesConfig then PlacesConfig.Lobby else "?"
local world1Id = if PlacesConfig then PlacesConfig.World1 else "?"
local mock = if PlacesConfig then PlacesConfig.DEBUG_MOCK_TELEPORT else "?"
print(string.format(
	"[Lobby] placeId=%s | Lobby=%s World1=%s | mock=%s | spawn=(%.0f,%.0f)",
	tostring(game.PlaceId),
	tostring(lobbyId),
	tostring(world1Id),
	tostring(mock),
	LobbyIsland.SPAWN_X,
	LobbyIsland.SPAWN_Z
))
