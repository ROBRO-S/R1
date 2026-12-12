# Lobby assets

Как `src/world/assets`. В игре — `ReplicatedStorage.assets`.

| Файл | Назначение |
|---|---|
| `lobby_campfire.rbxm` | Костёр в центре острова |
| `lobby_zabor.rbxm` | Секция забора |
| `lobby_sky_multiroot.rbxm` | Исходный Sky+Bloom+SunRays (несколько корней). **Не** в `lobby.project.json` — Rojo падает. Сейчас небо собирается в `LobbyIsland` кодом. Чтобы вернуть кастомные skybox: в Studio сгруппировать в один Model → Save as `lobby_sky.rbxm` → добавить `$path` в project. |

Деревья/камни: `BigTree` / `MegaTree` / `SmallRock` / `MediumRock` из `src/world/assets` (те же ключи в `ReplicatedStorage.assets`).
