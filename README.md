# R1

Процедурный survival-crafting в духе Don't Starve на Roblox (Rojo 7.7, Luau, Aftman).

Код и ассеты только через Git + Rojo. **Не править скрипты в Studio.**

Карта модулей и жёсткие правила кода — [`.cursor/rules/project-context.mdc`](.cursor/rules/project-context.mdc).  
Трекер «сделано / не сделано» — [`PROGRESS.md`](PROGRESS.md).  
Дизайн и планы — `docs/`, `GDD.md` (геймплей оттуда не считать готовым).

## Требования

1. Roblox Studio  
2. VS Code / Cursor + [Luau Language Server](https://marketplace.visualstudio.com/items?itemName=JohnnyMorganz.luau-lsp)  
3. Git  
4. [Aftman](https://github.com/LPGhatguy/aftman) — ставит Rojo из `aftman.toml`

## Быстрый старт

```bash
git clone https://github.com/ROBRO-S/R1.git
cd R1
aftman install
rojo serve
```

В Studio: пустой Place → Plugins → Rojo → Connect к `localhost:34872`.

В Explorer должны появиться, среди прочего:

- `ServerScriptService.Main`, `TerrainGenerator`, `ObjectGenerator`, боевые/инвентарь-модули  
- `ReplicatedStorage.assets` (`BigTree`, `MegaTree`, `TreeGolem`, `Axe`, `Pickaxe`, …)  
- `ReplicatedStorage.biome_config` / `items_config` / `craft_config`  
- `StarterPlayer.StarterPlayerScripts` (Inventory, Craft, бой, HP UI, …)

## Что уже в игре

- Процедурный мир: рельеф, пруды, MegaTree / BigTree / Stick / SmallRock / MediumRock; реген по `WorldGenerated_v2` + `ConfigStamp`
- Инвентарь: хотбар + рюкзак, стаки, экип, дроп (G / drag), DataStore вне Studio
- Крафт (B): Weapons — Axe, Pickaxe, FistWeapon (нужен MetalPiece)
- FistWeapon: стойка, блок + Defence, комбо
- Axe: рубка MegaTree → Stick **или** TreeGolem → респавн 90с
- Pickaxe: MediumRock → SmallRock → респавн 60с
- BigTree: hold E → Stick в инвентарь → респавн 60с
- TreeGolem (miniboss): chase, walk/death анимы, верхний HP-бар; удар пока заглушка
- HP UI игрока и мобов (`MobTier`: ordinary / miniboss / boss)

Подробный чеклист — в `PROGRESS.md`.

## Структура (кратко)

```text
R1/
├── src/
│   ├── assets/              # .rbxm модели (деревья, инструменты, TreeGolem, …)
│   ├── server/              # генераторы + ServerScriptService-модули
│   │   └── scripts/         # Main, Inventory, бой, TreeGolem, крафт, …
│   ├── client/              # LocalScripts (UI, стойка, удары, TreeGolemAnim, …)
│   ├── shared/              # ReplicatedStorage.Shared (каталоги, HealthBar, BossHealthBar)
│   ├── biome_config.json    # мир + mobs.tree_golem
│   ├── items_config.json    # предметы / melee-статы
│   └── craft_config.json    # рецепты
├── item_icons/              # PNG иконок (не в Rojo sync → upload → icon в JSON)
├── ui_icons/                # PNG UI (BossHealthBar и т.п.)
├── docs/                    # дизайн
├── PROGRESS.md
├── default.project.json     # Rojo
└── aftman.toml
```

Баланс чисел: генерация/HP пропов — `biome_config.json`; урон оружия — `items_config.json`; статы TreeGolem — `biome_config.mobs.tree_golem`.

## Генерация мира

1. `Main` смотрит на `workspace.WorldGenerated_v2` и атрибут `ConfigStamp`.
2. Нет флага или штамп не совпал → чистка пропов + `Terrain:Clear()` → `TerrainGenerator` + `ObjectGenerator`.
3. После готовности — спавн игрока и `TrainingDummy`.
4. Сброс: удали `WorldGenerated_v2` (или смени stamp через конфиг) и перезапусти Play.

## Workflow

1. `git pull` / свежая ветка `feature/…` от актуальной базы  
2. Код в редакторе → `rojo serve` → Play в Studio  
3. Push ветки → Pull Request → review → merge в `main`

**Нельзя:** пушить напрямую в `main`; хранить рабочие `.rbxl` в Git; править геймплей-скрипты только в Studio без Git.
