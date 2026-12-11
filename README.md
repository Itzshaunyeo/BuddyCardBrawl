# BuddyCardBrawl

A multiplayer 1v1 trading card game on Roblox. In the city of Neo Arcadia, Clashers duel alongside a monster Partner, collect cards from pack series and build their own decks.

## Status

| Step | What | State |
|---|---|---|
| 1 | Project setup: Rojo layout, config module, remotes, bootstrap scripts | Done |
| 2 | Rules engine, effect system, starter cards (Ember Wilds, Iron Citadel, Generic), 2 starter decks | Done |
| 3 | Visible duel board: play a practice duel against the Rival Bot | Done |
| 4+ | Card art and animation, saving, collection, shop, multiplayer, progression | Not started |

## Start here

- [docs/STUDIO_SETUP.md](docs/STUDIO_SETUP.md): get the game into Roblox Studio, with every script's name, type and location.
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): how the game is put together and the rule details decided so far.

## Folders

```
src/shared   -> ReplicatedStorage > Shared       config, types, card data, rules engine
src/server   -> ServerScriptService > Server     the server Script and its systems
src/client   -> StarterPlayerScripts > Client    the client LocalScript
tests/specs  -> ServerStorage > Tests            rules tests (run in Studio and in Lune)
tests/lune   -> (not in Studio)                  runs the tests outside Roblox
```

## Run the tests

```
rokit install            # installs rojo, lune and selene from rokit.toml
lune run tests/lune/run  # all rules tests, including 200 random duels
```

Pressing Play in Studio also runs the tests and prints a summary in Output.
