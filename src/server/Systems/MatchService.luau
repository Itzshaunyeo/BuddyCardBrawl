--!strict
--[[
	MatchService (ModuleScript)
	Studio location: ServerScriptService > Server > Systems > MatchService

	Runs practice duels: one player against the Rival Bot. The server owns the
	whole match; the client only shows what it is sent and asks to act.

	  DuelRequest  (client -> server) { deckId }      start a new duel
	  MatchAction  (client -> server) an Action      call, attack, pass, ...
	  MatchUpdate  (server -> client) a snapshot     what this player may see

	Every action is checked again by the rules engine, so a client that sends
	something odd just gets an error message back.

	Clasher 1 is always the player and Clasher 2 is the bot. Who goes first is
	still random.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rules = Shared:WaitForChild("Rules")
local Data = Shared:WaitForChild("Data")

local Config = require(Shared:WaitForChild("Config")) :: any
local StarterDecks = require(Data:WaitForChild("StarterDecks")) :: any
local Engine = require(Rules:WaitForChild("Engine")) :: any
local Legal = require(Rules:WaitForChild("Legal")) :: any
local Views = require(Rules:WaitForChild("Views")) :: any
local Bot = require(Rules:WaitForChild("Bot")) :: any
local Rng = require(Rules:WaitForChild("Rng")) :: any

local Net = require(script.Parent:WaitForChild("Net")) :: any
local ArenaService = require(script.Parent:WaitForChild("ArenaService")) :: any

local MatchService = {}

local HUMAN = 1
local BOT = 2
local LOG_LINES = 14

type Match = {
	player: Player,
	state: any,
	botRng: number,
	version: number, -- goes up on every change, so old timers know to stop
	windowDeadline: number?, -- os.clock() time when the player's Reaction window closes
	botTurn: number,
	botActionsThisTurn: number,
}

local matches: { [Player]: Match } = {}

-- Action fields the server accepts, with their expected type. Anything else is dropped.
local ACTION_TYPES = {
	Mulligan = true,
	ChargeUp = true,
	NextPhase = true,
	CallMonster = true,
	Dismiss = true,
	EquipGear = true,
	CastSpell = true,
	CastFinisher = true,
	Shift = true,
	DeclareAttack = true,
	Pass = true,
	Concede = true,
}

local function shortString(value: unknown): string?
	if type(value) == "string" and #value <= 32 then
		return value
	end
	return nil
end

local function stringList(value: unknown): { string }?
	if type(value) ~= "table" then
		return nil
	end
	local list = {}
	for i = 1, 4 do
		local item = shortString((value :: any)[i])
		if item == nil then
			break
		end
		list[i] = item
	end
	return list
end

-- Builds a clean Action from whatever the client sent, or nil if it is not one.
local function sanitize(payload: unknown): any
	if type(payload) ~= "table" then
		return nil
	end
	local raw = payload :: any
	local kind = shortString(raw.type)
	if not kind or not ACTION_TYPES[kind] then
		return nil
	end
	return {
		type = kind,
		uid = shortString(raw.uid),
		slot = shortString(raw.slot),
		toSlot = shortString(raw.toSlot),
		target = shortString(raw.target),
		targets = stringList(raw.targets),
		attackers = stringList(raw.attackers),
		redraw = if type(raw.redraw) == "boolean" then raw.redraw else nil,
	}
end

local function send(match: Match, message: string?)
	local state = match.state
	local waiting = Engine.waitingOn(state)
	local log = {}
	for i = math.max(1, #state.log - LOG_LINES + 1), #state.log do
		table.insert(log, state.log[i])
	end
	local secondsLeft = nil
	if match.windowDeadline then
		secondsLeft = math.max(0, match.windowDeadline - os.clock())
	end
	Net.fire("MatchUpdate", match.player, {
		view = Views.forViewer(state, HUMAN),
		legal = if waiting == HUMAN then Legal.actions(state, HUMAN) else {},
		waitingOn = waiting,
		log = log,
		message = message,
		windowSecondsLeft = secondsLeft,
		opponentName = Config.Practice.BotName,
	})
end

local afterChange: (Match, string?) -> ()

local function botStep(match: Match, version: number)
	if matches[match.player] ~= match or match.version ~= version then
		return -- something changed while waiting; a newer timer is in charge
	end
	local state = match.state
	if state.result or Engine.waitingOn(state) ~= BOT then
		return
	end
	if state.turn ~= match.botTurn then
		match.botTurn = state.turn
		match.botActionsThisTurn = 0
	end
	match.botActionsThisTurn += 1

	local action
	if match.botActionsThisTurn > Config.Practice.BotMaxActionsPerTurn then
		action = if state.window then { type = "Pass" } else { type = "NextPhase" }
	else
		action, match.botRng = Bot.choose(state, BOT, match.botRng)
	end
	local ok = action ~= nil and Engine.apply(state, BOT, action)
	if not ok then
		-- Should never happen, but never leave the duel stuck.
		local fallback = if state.window then { type = "Pass" } else { type = "NextPhase" }
		if not Engine.apply(state, BOT, fallback) then
			Engine.apply(state, BOT, { type = "Concede" })
		end
	end
	afterChange(match)
end

local function autoPass(match: Match, version: number)
	if matches[match.player] ~= match or match.version ~= version then
		return
	end
	local state = match.state
	if state.window and state.window.responder == HUMAN then
		Engine.apply(state, HUMAN, { type = "Pass" })
		afterChange(match, "Time ran out, so you passed.")
	end
end

-- Call after every change to the match: sends the update and starts any timer.
function afterChange(match: Match, message: string?)
	match.version += 1
	local version = match.version
	local state = match.state

	match.windowDeadline = nil
	if not state.result and state.window and state.window.responder == HUMAN then
		local seconds = Config.ReactionWindowSeconds
		match.windowDeadline = os.clock() + seconds
		task.delay(seconds, autoPass, match, version)
	end

	send(match, message)
	-- The 3D arena follows along. pcall: a 3D problem must never stop the duel.
	local ok, err = pcall(ArenaService.update, match.player, state)
	if not ok then
		warn(`[BuddyCardBrawl] Arena update failed: {err}`)
	end

	if not state.result and Engine.waitingOn(state) == BOT then
		task.delay(Config.Practice.BotThinkSeconds, botStep, match, version)
	end
end

local function startDuel(player: Player, deckId: string)
	local deck = StarterDecks[deckId]
	if not deck then
		return
	end
	local botDeckId = if deckId == "EmberWildsStarter" then "IronCitadelStarter" else "EmberWildsStarter"
	local seed = Random.new():NextInteger(1, 2 ^ 30)
	local state = Engine.newMatch({
		decks = { deck, StarterDecks[botDeckId] },
		seed = seed,
		userIds = { player.UserId },
	})
	local match: Match = {
		player = player,
		state = state,
		botRng = Rng.seed(seed + 7),
		version = 0,
		windowDeadline = nil,
		botTurn = 0,
		botActionsThisTurn = 0,
	}
	matches[player] = match
	local ok, err = pcall(ArenaService.startDuel, player, state, Config.Practice.BotName)
	if not ok then
		warn(`[BuddyCardBrawl] Could not build the 3D arena: {err}`)
	end
	print(`[BuddyCardBrawl] {player.Name} started a practice duel ({deckId} vs {botDeckId}, seed {seed})`)
	afterChange(match, "Duel started! Keep your hand or redraw it once.")
end

function MatchService.init()
	Players.PlayerRemoving:Connect(function(player)
		matches[player] = nil
	end)
end

function MatchService.start()
	Net.on("DuelRequest", function(player, payload)
		if type(payload) ~= "table" then
			return
		end
		local deckId = shortString((payload :: any).deckId)
		if deckId and StarterDecks[deckId] then
			startDuel(player, deckId)
		end
	end)

	Net.on("MatchAction", function(player, payload)
		local match = matches[player]
		if not match then
			return
		end
		local action = sanitize(payload)
		if not action then
			return
		end
		local ok, reason = Engine.apply(match.state, HUMAN, action)
		if ok then
			afterChange(match)
		else
			send(match, reason or "You cannot do that right now.")
		end
	end)
end

return MatchService
