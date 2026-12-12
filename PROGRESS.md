# R1 — прогресс

Краткий трекер: что уже в игре, что ещё нет.  
Карта модулей и правила кода — в `.cursor/rules/project-context.mdc`.  
GDD / TD — дизайн и планы, не считать сделанным.

---

## Сделано

### Мир
- [x] Процедурный рельеф (`TerrainGenerator`, noise + пруды)
- [x] Пропы: MegaTree, BigTree, Stick, SmallRock, MediumRock
- [x] Реген мира по `ConfigStamp` (`WorldGenerated_v2`) + Seed в stamp
- [x] Спавн игрока после готовности карты + `TrainingDummy`
- [x] Детерминированная генерация по `Seed` (`WorldSession` / TeleportData или Studio fallback `12345`)
- [x] `NaturalId` на BigTree/MegaTree/MediumRock; дельта `RemovedNaturalIds` + автосейв

### Лобби
- [x] Квадратный воздушный остров (`LobbyIsland`): Terrain 500², MegaTree + камни, костёр, забор на краю + невидимый барьер
- [x] Тропинка к костру, спавн в лесу; ассеты в `src/lobby/assets` (+ деревья из `src/world/assets`)
- [x] Небо лобби в коде (исходный multi-root sky не в Rojo sync)
- [ ] Плиты пати Create/Load временно выключены; ориентация `lobby_zabor` ещё может крутиться (roll tip)
- [x] Пати до 4, UI слотов, `WorldSaveService`, телепорт / `DEBUG_MOCK_TELEPORT`
- [x] Sync: `lobby.project.json` — PlacesConfig + WorldSaveService + LobbyIsland + assets + party (без крафта/HP/инвентаря)

### Инвентарь и предметы
- [x] Хотбар 9 + рюкзак 20, стаки, экип/toggle, G/drag дроп
- [x] DataStore инвентаря вне Studio
- [x] Подбор лута (E) + hover-подсказка
- [x] Предметы: FistWeapon, Axe, Pickaxe, Stick, SmallRock, MetalPiece (заглушка)
- [x] Старт: FistWeapon / Axe / Pickaxe в слотах 1–3

### Крафт
- [x] Меню крафта (B): категория Weapons
- [x] Рецепты: Axe, Pickaxe, FistWeapon (нужен MetalPiece)
- [x] Серверная проверка + Consume → Add

### Бой и инструменты
- [x] FistWeapon: стойка, блок + Defence, комбо 3 удара
- [x] Axe: рубка MegaTree → вал → Stick **или** TreeGolem → респавн 90с
- [x] Pickaxe: добыча MediumRock → дроп SmallRock → респавн 60с
- [x] ToolHints: «Use an Axe!» / «Use a Pickaxe!»

### Сбор и респавн
- [x] BigTree: hold E → Stick x2–3 в инвентарь → респавн 60с
- [x] `ResourceRespawnManager`: очередь, 1 объект / 2с, выезд из земли

### Мобы
- [x] TrainingDummy у спавна
- [x] TreeGolem (miniboss): шанс после MegaTree, walk/death через Humanoid.Animator, chase по зазору до меша + client root-motion cancel, верхний HP-бар, цифры урона; удар пока заглушка

### UI здоровья
- [x] HP + Defence игрока над хотбаром
- [x] Бар моба с первого удара + цифры урона (`ShowMobHealthBar`)
- [x] Категории `MobTier`: ordinary над головой; miniboss/boss — бар сверху экрана

---

## Не сделано

- [ ] Live-телепорт без mock (`PlacesConfig.DEBUG_MOCK_TELEPORT = false`) + проверка reserved server в Experience
- [ ] ApplyBuildings (система построек — пока stub)
- [ ] UI лобби (меню, список друзей) сверх зон пати
- [ ] Кусты ягод (через `HoldGather`)
- [ ] Добыча / спавн `MetalPiece` в мире
- [ ] Другие категории крафта (не только Weapons)
- [ ] Голод, день/ночь, sanity
- [ ] Анимация удара TreeGolem + реальный урон
- [ ] Другие тиры оружия / инструментов
- [ ] Загрузочный экран
- [ ] Финальная моделька FistWeapon на земле
- [ ] Звуки (рубка, удары и т.п. — временно без)

---

## Заметки (не ломать без нужды)

- Числа генерации и HP пропов — только `biome_config.json` (+ fallback ConfigLoader, stamp в Main).
- Статы TreeGolem — `biome_config.mobs.tree_golem` (шанс/HP/скорость/урон/анимы); на stamp мира не влияют.
- TreeGolem chase: стоп по зазору до меша (не HRP); root-motion гасить на сервере **и** в `TreeGolemAnim.client` (Transform не реплицируется); не двигать Pivot к WorldCFrame Hips.
- Урон/кулдауны/хитбокс оружия — только `items_config.json`.
- Grip рук FistWeapon / Axe / Pickaxe и хит MegaTree по мешу (не Soil) — отшлифованы.
- Трава: `Terrain.Decoration` / GrassLength из скрипта часто не ставится — вручную в Studio.
- Спавн пола: ориентир `base_height+8`, не Y=0.
