--!strict
-- ID плейсов одного Experience. Читается и в Lobby, и в World.

local PlacesConfig = {}

PlacesConfig.Lobby = 129466634376324
PlacesConfig.World1 = 105791878109375

-- Studio: сейв+пати без реального TeleportService.
PlacesConfig.DEBUG_MOCK_TELEPORT = true
PlacesConfig.PARTY_MAX = 4
PlacesConfig.PARTY_COUNTDOWN_SEC = 10
PlacesConfig.WORLD_SLOT_COUNT = 3

function PlacesConfig.IsLobby(placeId: number): boolean
	return placeId == PlacesConfig.Lobby
end

function PlacesConfig.IsWorld1(placeId: number): boolean
	return placeId == PlacesConfig.World1
end

function PlacesConfig.PlaceIdForBiome(biomeName: string): number?
	if biomeName == "World1" then
		return PlacesConfig.World1
	end
	return nil
end

return PlacesConfig
