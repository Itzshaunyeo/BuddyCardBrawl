--[[
	Runs the rules tests outside Roblox with Lune (https://lune-org.github.io/docs).
	From the project folder:   lune run tests/lune/run
	Exits with code 1 if any test fails.
]]

local process = require("@lune/process")

local shared = "../../src/shared"
local M = {
	Config = require("../../src/shared/Config"),
	CardDatabase = require("../../src/shared/Data/CardDatabase"),
	Banners = require("../../src/shared/Data/Banners"),
	StarterDecks = require("../../src/shared/Data/StarterDecks"),
	CardModels = require("../../src/shared/Data/CardModels"),
	Rng = require("../../src/shared/Rules/Rng"),
	Board = require("../../src/shared/Rules/Board"),
	Effects = require("../../src/shared/Rules/Effects"),
	DeckRules = require("../../src/shared/Rules/DeckRules"),
	Engine = require("../../src/shared/Rules/Engine"),
	Legal = require("../../src/shared/Rules/Legal"),
	Views = require("../../src/shared/Rules/Views"),
	Bot = require("../../src/shared/Rules/Bot"),
	simulationGames = tonumber(process.env.SIM_GAMES) or 200,
}
local _ = shared

local TestKit = require("../specs/TestKit")
local specs = {
	{ name = "Rng", fn = require("../specs/Rng.spec") },
	{ name = "Data", fn = require("../specs/Data.spec") },
	{ name = "DeckRules", fn = require("../specs/DeckRules.spec") },
	{ name = "Setup", fn = require("../specs/Setup.spec") },
	{ name = "Field", fn = require("../specs/Field.spec") },
	{ name = "Combat", fn = require("../specs/Combat.spec") },
	{ name = "Reactions", fn = require("../specs/Reactions.spec") },
	{ name = "Finisher", fn = require("../specs/Finisher.spec") },
	{ name = "Effects", fn = require("../specs/Effects.spec") },
	{ name = "Views", fn = require("../specs/Views.spec") },
	{ name = "Simulation", fn = require("../specs/Simulation.spec") },
	{ name = "Bot", fn = require("../specs/Bot.spec") },
	{ name = "CardModels", fn = require("../specs/CardModels.spec") },
}

local started = os.clock()
local result = TestKit.run(specs, M)
for _, line in result.lines do
	print(line)
end
print(string.format("\n%d passed, %d failed (%.1fs)", result.passed, result.failed, os.clock() - started))
process.exit(if result.failed > 0 then 1 else 0)
