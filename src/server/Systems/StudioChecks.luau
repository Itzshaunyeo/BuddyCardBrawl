--!strict
--[[
	StudioChecks (ModuleScript)
	Studio location: ServerScriptService > Server > Systems > StudioChecks

	Only in Roblox Studio (never in a live game): when you press Play it
	  1. runs the rules unit tests from ServerStorage > Tests and prints the results
	  2. plays one sample duel between the two starter decks with random moves
	     and prints how it went
	Turn either off in ReplicatedStorage > Shared > Config > Debug.
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any

local StudioChecks = {}

local TAG = "[BuddyCardBrawl]"

-- The game modules the tests use, found by name inside ReplicatedStorage > Shared.
local function loadModules(): { [string]: any }
	local Rules = Shared:WaitForChild("Rules")
	local Data = Shared:WaitForChild("Data")
	return {
		Config = Config,
		CardDatabase = require(Data:WaitForChild("CardDatabase")) :: any,
		Banners = require(Data:WaitForChild("Banners")) :: any,
		StarterDecks = require(Data:WaitForChild("StarterDecks")) :: any,
		CardModels = require(Data:WaitForChild("CardModels")) :: any,
		Rng = require(Rules:WaitForChild("Rng")) :: any,
		Board = require(Rules:WaitForChild("Board")) :: any,
		Effects = require(Rules:WaitForChild("Effects")) :: any,
		DeckRules = require(Rules:WaitForChild("DeckRules")) :: any,
		Engine = require(Rules:WaitForChild("Engine")) :: any,
		Legal = require(Rules:WaitForChild("Legal")) :: any,
		Views = require(Rules:WaitForChild("Views")) :: any,
		Bot = require(Rules:WaitForChild("Bot")) :: any,
		simulationGames = 10, -- fewer than in Lune so Play starts quickly
	}
end

local function runTests(M: { [string]: any })
	local tests = ServerStorage:FindFirstChild("Tests")
	if not tests then
		warn(TAG, "ServerStorage > Tests is missing, so the rules tests were skipped")
		return
	end
	local TestKit = require(tests:WaitForChild("TestKit") :: ModuleScript) :: any
	local specs = {}
	for _, child in tests:GetChildren() do
		if child:IsA("ModuleScript") and string.sub(child.Name, -5) == ".spec" then
			table.insert(specs, { name = string.sub(child.Name, 1, -6), fn = require(child) :: any })
		end
	end
	table.sort(specs, function(a, b)
		return a.name < b.name
	end)
	local started = os.clock()
	local result = TestKit.run(specs, M)
	for _, line in result.lines do
		if string.sub(line, 1, 4) == "FAIL" then
			warn(TAG, line)
		end
	end
	local summary = string.format(
		"%s Rules tests: %d passed, %d failed (%.1fs)",
		TAG,
		result.passed,
		result.failed,
		os.clock() - started
	)
	if result.failed > 0 then
		warn(summary)
	else
		print(summary)
	end
end

local function runSampleDuel(M: { [string]: any })
	local Engine, Legal, Rng = M.Engine, M.Legal, M.Rng
	local seed = Random.new():NextInteger(1, 2 ^ 30)
	local state = Engine.newMatch({
		decks = { M.StarterDecks.EmberWildsStarter, M.StarterDecks.IronCitadelStarter },
		seed = seed,
	})
	local bot = Rng.seed(seed + 1)
	while not state.result do
		local index = Engine.waitingOn(state)
		local actions = Legal.actions(state, index)
		local pick
		bot, pick = Rng.int(bot, 1, #actions)
		Engine.apply(state, index, actions[pick])
	end
	print(`{TAG} Sample duel (seed {seed}): {state.result.reason} after {state.turn} turns. Last moves:`)
	for i = math.max(1, #state.log - 11), #state.log do
		print("   ", state.log[i])
	end
end

function StudioChecks.start()
	if not RunService:IsStudio() then
		return
	end
	local M = loadModules()
	if Config.Debug.RunRulesTestsInStudio then
		local ok, err = pcall(runTests, M)
		if not ok then
			warn(TAG, "Rules tests crashed:", err)
		end
	end
	if Config.Debug.RunSampleDuelInStudio then
		local ok, err = pcall(runSampleDuel, M)
		if not ok then
			warn(TAG, "Sample duel crashed:", err)
		end
	end
end

return StudioChecks
