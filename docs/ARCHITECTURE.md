# BuddyCardBrawl architecture

A short map of how the game is put together. It covers the whole plan, and says which parts exist today (steps 1 and 2) and which come later.

## The big idea

The server owns everything that matters: every duel, every shuffle, every coin and card. Clients only show state and send requests. The duel rules are plain Luau modules with no Roblox UI or services in them, so they can be tested outside Roblox and replayed from a seed.

```
 Client (LocalScript + controllers)          Server (Script + systems)
 ─────────────────────────────────           ─────────────────────────────────────
 shows the board, sends requests  ──Remotes──▶ Net: rate limit, type checks
                                  ◀─────────── MatchService (later): one match state
                                               per duel, calls Rules > Engine.apply,
                                               sends each viewer Rules > Views.forViewer
                       ReplicatedStorage > Shared (both sides can read)
                       ───────────────────────────────────────────────
                       Config, Types, RemoteList
                       Data:  CardDatabase, Cards/*, Banners, StarterDecks
                       Rules: Engine, Board, Effects, Legal, Views, DeckRules, Rng
```

## Where code lives

| Studio location | What is there | Built in |
|---|---|---|
| `ReplicatedStorage > Shared > Config` | Every tunable value (Life, Charge, opening hand, first-turn limits, timers, max copies) | Step 1 |
| `ReplicatedStorage > Shared > Types` | Shared type definitions | Step 1 |
| `ReplicatedStorage > Shared > RemoteList` | The one list of RemoteEvents | Step 1 |
| `ReplicatedStorage > Shared > Data` | Card database, realm card files, Banners, starter decks | Step 2 |
| `ReplicatedStorage > Shared > Rules` | The pure rules engine | Step 2 |
| `ReplicatedStorage > Remotes` | RemoteEvents, created by the server at startup | Step 1 |
| `ServerScriptService > Server` | The one server Script; loads `Systems` | Step 1 |
| `ServerScriptService > Server > Systems` | One ModuleScript per server feature (Net, StudioChecks; later MatchService, PlayerData, Shop, Matchmaking...) | Step 1, grows later |
| `ReplicatedStorage > Shared > Rules > Bot` | The practice opponent: picks from `Legal.actions` with a few simple habits | Step 3 |
| `ServerScriptService > Server > Systems > MatchService` | Runs practice duels (player vs bot), checks every action, sends each update | Step 3 |
| `StarterPlayer > StarterPlayerScripts > Client > DuelBoard` | The on-screen duel board, built by code | Step 3 |
| `ServerScriptService > Server > Systems > ArenaService` | The 3D arena: builds one arena per duel, stands both Clashers on their podiums, spawns, moves and removes monster and Gear models to match the duel | Step 4 |
| `ServerScriptService > Server > Arena > ArenaBuilder` | Builds the arena from parts (floor over water, podiums, pads, Gear stands, torches, camera and spot markers) | Step 4 |
| `ServerScriptService > Server > Arena > ModelFactory` | Builds the placeholder monster, Gear and Rival Bot models from parts | Step 4 |
| `ReplicatedStorage > Shared > Data > CardModels` | Which model shape each Monster and Gear card uses | Step 4 |
| `StarterPlayer > StarterPlayerScripts > Client > ArenaView` | Arena camera, clicking 3D models, gold and hover outlines | Step 4 |
| `ServerStorage > Tests` | Rules unit tests, run automatically in Studio | Step 2 |
| `StarterPlayer > StarterPlayerScripts > Client` | The one client LocalScript; later holds UI controllers | Step 1, grows later |
| `StarterGui` | ScreenGuis for HUD, duel board, shop, collection, deck builder | Later steps |

The design document put the rules engine in `ServerScriptService > Match`. It lives in `ReplicatedStorage > Shared > Rules` instead, for two reasons. The tests can reach it the same way in Studio and in Lune. And the duel UI can reuse `Legal.actions` to highlight valid slots and targets. This is still safe: the rules hold no secrets, the match state itself only exists on the server, and the server checks every action again.

## The rules engine (step 2)

- **One match state table** per duel: both Clashers (Life, deck, hand, Charge, drop zone, field slots, Gear, Essence stacks), the turn, the phase, the current attack, any open Reaction window, the result and the random seed state.
- **One entry point:** `Engine.apply(state, clasher, action)` returns `true` or `false, "reason"`. Each action is fully checked before anything changes, so a refused action never leaves the match half-changed (the tests check this thousands of times).
- **Phases:** Stand, Draw, Charge Up, Main, Attack, Finale, End. Stand and Draw run on their own; the Clasher moves on with `NextPhase`.
- **Reaction windows** open when an attack is declared, before damage and at the end of the turn. The engine just records who may respond; the server's countdown (8 seconds by default) sends `Pass` when time runs out.
- **Effects are data.** Each card lists effects like `{ trigger = "OnCall", op = "Draw", amount = 1 }`. `Rules > Effects` has 11 reusable operations (Draw, GainCharge, GainLife, DealDamage, Destroy, DestroyGear, Buff, ReturnToHand, AddEssence, NegateAttack, Stand). Triggers are OnCall, OnCast, OnAttack, OnDestroy, StartOfTurn and EndOfTurn. Queued effects resolve first in, first out, with a cap of 100 per action so loops cannot run forever.
- **Keywords** are implemented once each: Essence, Essence Ward, Pierce, Twin Strike, Trinity Strike, Shift and Bloodbond N.
- **Randomness** comes from a seeded generator kept in the match state, so a seed plus the list of actions replays the same duel.
- **Visibility:** `Views.forViewer(state, clasher)` gives a Clasher their own hand and only counts for the opponent's hand, both decks and Charge. Spectators (`nil`) see no hands. The seed and deck order are never sent.

## Rule details decided in this step

These were open in the design document. Each one can be changed later.

- Starting Charge comes from the top of the deck, then each Clasher draws 6.
- A mulligan shuffles the whole hand back and draws the same number.
- To call a monster into a taken slot, `Dismiss` the monster there first (it goes to the drop zone and does not count as destroyed).
- Combo Strike damage to a Clasher is the sum of the attackers' Critical. Pierce damage is the Critical of the attackers that have Pierce.
- Twin and Trinity Strike: the monster stands again after an attack while it has attacks left this turn.
- A Combo Strike counts as one attack for the first Clasher's turn-1 limit.
- Shift works once per monster per turn, in your own Main phase.
- Reactions resolve straight away (no Reaction chains yet). A Clasher may also cast a Reaction as a normal spell in their own Main phase.
- Gear cannot be attacked, but some effects destroy it.
- Power, Defense and Critical use small numbers (for example Power 5, Defense 3, Critical 2).
- `AutoPassWhenNoReaction` is off. Skipping empty windows would be faster, but it would tell the attacker that the defender holds no Reaction.

## How later steps plug in

- **Practice duel and board (step 3, done):** `MatchService` holds one match per player against `Bot`. The client sends `DuelRequest { deckId }` to start, then `MatchAction` for each move. After every change the server sends `MatchUpdate` with `Views.forViewer` for the player, the list of legal actions (only when it is the player's move), the last log lines and the Reaction countdown. `DuelBoard` draws that and only ever sends back an action from the legal list, so the UI never decides a rule. The server also runs the Reaction timer (auto Pass when it runs out) and the bot's moves.
- **3D arena (step 4, done):** after each change `MatchService` also calls `ArenaService.update`, inside a pcall so a 3D problem never stops a duel. `ArenaService` reads only `Views.forViewer(state, nil)` (the spectator view), so the 3D scene never shows a hidden card. Each card on the field becomes a model tagged with `Clasher`, `FieldRef`, `CardId` and `Uid` attributes; the client reads those when you click a model. Arenas sit 600 studs apart starting at X = 1000, and a lobby spawn is built at the world centre if the place has no SpawnLocation. Swap a placeholder for a real model by changing `ModelFactory` (keep a `Root` part at the model's feet).
- **Later polish:** card art, animations, turn timer, Partner highlight, a proper menu instead of the start screen.
- **Saving, shop, matchmaking:** each is a new module in `Server > Systems`, plus remotes added to `RemoteList` and types added to `Types`.

## Testing

- `lune run tests/lune/run` runs every test outside Roblox (about 45 seconds, including 200 random duels). `SIM_GAMES=20` makes it quicker.
- Pressing Play in Studio runs the same tests (with 10 random duels) and prints a summary line in Output. Turn this off in `Config.Debug`.
- GitHub Actions runs the Lune tests on every push and pull request.
