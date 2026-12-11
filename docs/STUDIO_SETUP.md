# Getting BuddyCardBrawl into Roblox Studio

This guide assumes you are new to Roblox scripting. Pick **one** of the three ways below. Way 1 is the quickest; way 2 is best once you start editing code.

## Way 1: open a ready-made place file (quickest)

1. Install Rojo (see way 2, step 1), then in this folder run:
   ```
   rojo build default.project.json -o BuddyCardBrawl.rbxlx
   ```
2. In Studio, choose **File > Open from File** and pick `BuddyCardBrawl.rbxlx`.
3. Press **Play**. See "What you should see" below.

A copy built from this branch is already on your laptop at `Documents\GitHub\BuddyCardBrawl-test\BuddyCardBrawl-v3.rbxlx`. The `BuddyCardBrawl.rbxlx` and `BuddyCardBrawl-v2.rbxlx` files next to it are older test builds and can be deleted.

Changes you make in Studio stay in that file only. They do not go back into this repository.

## Way 2: live sync with Rojo (recommended)

1. Install the tools. Install [Rokit](https://github.com/rojo-rbx/rokit), then run `rokit install` in this folder. That installs the Rojo, Lune and selene versions pinned in `rokit.toml`.
2. In Studio, install the Rojo plugin: run `rojo plugin install`, or get "Rojo" from the Creator Store.
3. In this folder, run `rojo serve`.
4. In Studio, open a new Baseplate, then click **Plugins > Rojo > Connect**.
5. Press **Play**.

When you edit a `.luau` file in this folder, Studio updates straight away. **Edit the files here, not the scripts in Studio.** Rojo overwrites Studio edits to synced scripts.

## Way 3: create everything by hand

Only use this if you cannot use Rojo. Create each object below with the exact name and type, then paste in the file contents. The **File** column says which file to copy.

### Folders (Insert Object > Folder)

| Name | Inside |
|---|---|
| `Shared` | ReplicatedStorage |
| `Data` | ReplicatedStorage > Shared |
| `Cards` | ReplicatedStorage > Shared > Data |
| `Rules` | ReplicatedStorage > Shared |
| `Systems` | ServerScriptService > Server (create the `Server` Script first) |
| `Tests` | ServerStorage |

Do **not** create `ReplicatedStorage > Remotes`. The server creates it when the game starts.

### Scripts

| Name | Type | Location in Studio | File |
|---|---|---|---|
| `Server` | Script | ServerScriptService | `src/server/init.server.luau` |
| `Net` | ModuleScript | ServerScriptService > Server > Systems | `src/server/Systems/Net.luau` |
| `StudioChecks` | ModuleScript | ServerScriptService > Server > Systems | `src/server/Systems/StudioChecks.luau` |
| `Client` | LocalScript | StarterPlayer > StarterPlayerScripts | `src/client/init.client.luau` |
| `Config` | ModuleScript | ReplicatedStorage > Shared | `src/shared/Config.luau` |
| `Types` | ModuleScript | ReplicatedStorage > Shared | `src/shared/Types.luau` |
| `RemoteList` | ModuleScript | ReplicatedStorage > Shared | `src/shared/RemoteList.luau` |
| `CardDatabase` | ModuleScript | ReplicatedStorage > Shared > Data | `src/shared/Data/CardDatabase.luau` |
| `Banners` | ModuleScript | ReplicatedStorage > Shared > Data | `src/shared/Data/Banners.luau` |
| `StarterDecks` | ModuleScript | ReplicatedStorage > Shared > Data | `src/shared/Data/StarterDecks.luau` |
| `EmberWilds` | ModuleScript | ReplicatedStorage > Shared > Data > Cards | `src/shared/Data/Cards/EmberWilds.luau` |
| `IronCitadel` | ModuleScript | ReplicatedStorage > Shared > Data > Cards | `src/shared/Data/Cards/IronCitadel.luau` |
| `Generic` | ModuleScript | ReplicatedStorage > Shared > Data > Cards | `src/shared/Data/Cards/Generic.luau` |
| `Engine` | ModuleScript | ReplicatedStorage > Shared > Rules | `src/shared/Rules/Engine.luau` |
| `Board` | ModuleScript | ReplicatedStorage > Shared > Rules | `src/shared/Rules/Board.luau` |
| `Effects` | ModuleScript | ReplicatedStorage > Shared > Rules | `src/shared/Rules/Effects.luau` |
| `Legal` | ModuleScript | ReplicatedStorage > Shared > Rules | `src/shared/Rules/Legal.luau` |
| `Views` | ModuleScript | ReplicatedStorage > Shared > Rules | `src/shared/Rules/Views.luau` |
| `DeckRules` | ModuleScript | ReplicatedStorage > Shared > Rules | `src/shared/Rules/DeckRules.luau` |
| `Rng` | ModuleScript | ReplicatedStorage > Shared > Rules | `src/shared/Rules/Rng.luau` |
| `TestKit` | ModuleScript | ServerStorage > Tests | `tests/specs/TestKit.luau` |
| `Helpers` | ModuleScript | ServerStorage > Tests | `tests/specs/Helpers.luau` |
| `Setup.spec`, `Field.spec`, `Combat.spec`, `Reactions.spec`, `Finisher.spec`, `Effects.spec`, `Views.spec`, `Data.spec`, `DeckRules.spec`, `Rng.spec`, `Simulation.spec` | ModuleScript (one each) | ServerStorage > Tests | `tests/specs/<same name>.luau` |

A ModuleScript named `Setup.spec` has a dot in its name. That is on purpose: the test runner looks for names that end in `.spec`.

## What you should see

Press **Play** and open **View > Output**. Type `[BuddyCardBrawl]` in the Output filter box. You should see four lines:

```
[BuddyCardBrawl] Rules tests: 68 passed, 0 failed (about 3s)
[BuddyCardBrawl] Sample duel (seed ...): Clasher N reached 0 Life after N turns. Last moves:
[BuddyCardBrawl] Server started (2 systems: Net, StudioChecks)
[BuddyCardBrawl] Client ready: 60 cards loaded, 3 remotes found
```

The sample duel is two bots making random legal moves. It only shows that a whole duel can run from start to finish; it is not a balance test.

If a line says `FAIL` or anything appears in red, copy the full red line into the chat.

To stop the tests running on every Play, set `RunRulesTestsInStudio` and `RunSampleDuelInStudio` to `false` in `ReplicatedStorage > Shared > Config`. They never run in a live game.

## Trying the rules yourself in the Command Bar

While playing, switch to the **Server** view, then paste this into the Command Bar at the bottom of Studio:

```lua
local Shared = game.ReplicatedStorage.Shared
local Engine = require(Shared.Rules.Engine)
local Decks = require(Shared.Data.StarterDecks)
local s = Engine.newMatch({ decks = { Decks.EmberWildsStarter, Decks.IronCitadelStarter }, seed = 1, firstPlayer = 1 })
print(Engine.apply(s, 1, { type = "Mulligan", redraw = false }))
print(Engine.apply(s, 2, { type = "Mulligan", redraw = false }))
print(s.phase, "Life:", s.players[1].life, s.players[2].life, "Hand:", #s.players[1].hand)
print(Engine.apply(s, 2, { type = "NextPhase" })) -- false: not your turn
```
