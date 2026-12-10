--!nonstrict
-- Plays many random duels between the starter decks and checks the rules never break:
-- every card stays in exactly one place, Weight never goes over the limit, refused
-- actions never change anything, and the same seed always replays the same duel.
return function(t: any, M: any)
	local Engine = M.Engine
	local Legal = M.Legal
	local Board = M.Board
	local Rng = M.Rng
	local Config = M.Config
	local Decks = M.StarterDecks
	local GAMES = M.simulationGames or 50

	local function snapshot(value: any): string
		if type(value) ~= "table" then
			return tostring(value)
		end
		local keys = {}
		for k in value do
			table.insert(keys, k)
		end
		table.sort(keys, function(a, b)
			return tostring(a) < tostring(b)
		end)
		local parts = {}
		for _, k in keys do
			if k == "log" then
				-- The log only grows; its length is enough to see a change and keeps this fast.
				table.insert(parts, "log#" .. #value[k])
			else
				table.insert(parts, tostring(k) .. "=" .. snapshot(value[k]))
			end
		end
		return "{" .. table.concat(parts, ",") .. "}"
	end

	-- True when two tables hold the same values (the log is compared by length only).
	local function same(a: any, b: any): boolean
		if type(a) ~= "table" or type(b) ~= "table" then
			return a == b
		end
		for k, v in a do
			if k == "log" then
				if #v ~= #b[k] then
					return false
				end
			elseif not same(v, b[k]) then
				return false
			end
		end
		for k in b do
			if a[k] == nil then
				return false
			end
		end
		return true
	end

	local function checkInvariants(state)
		local seen: { [string]: boolean } = {}
		local function visit(card)
			assert(not seen[card.uid], "card in two places: " .. card.uid)
			seen[card.uid] = true
			for _, under in card.essence do
				visit(under)
			end
		end
		for _, player in state.players do
			for _, zone in { player.deck, player.hand, player.charge, player.drop } do
				for _, card in zone do
					visit(card)
				end
			end
			for _, slot in Board.SLOTS do
				if player.field[slot] then
					visit(player.field[slot])
				end
			end
			if player.gear then
				visit(player.gear)
			end
			assert(Board.fieldWeight(player) <= Config.MaxFieldWeight, "Weight over the limit")
		end
		for index = 1, 2 do
			assert(Board.countOwned(state, index) == Config.DeckSize, "a card went missing or was duplicated")
		end
	end

	-- A junk action built from real uids and slots, to poke at the engine.
	local function fuzzAction(state, index: number, roll: number)
		local player = state.players[index]
		local types = { "CallMonster", "CastSpell", "EquipGear", "ChargeUp", "CastFinisher", "Shift", "Dismiss", "DeclareAttack" }
		local slots = { "Left", "Center", "Right", "Player", "Gear" }
		local card = player.hand[(roll % math.max(1, #player.hand)) + 1]
		return {
			type = types[(roll % #types) + 1],
			uid = card and card.uid or "P1-999",
			slot = slots[(roll % 3) + 1],
			toSlot = slots[((roll // 3) % 3) + 1],
			targets = { slots[((roll // 7) % 3) + 1] },
			attackers = { slots[((roll // 5) % 5) + 1] },
			target = slots[((roll // 11) % 4) + 1],
		}
	end

	local function playOne(seed: number, deckOrder: number)
		local decks = if deckOrder == 1
			then { Decks.EmberWildsStarter, Decks.IronCitadelStarter }
			else { Decks.IronCitadelStarter, Decks.EmberWildsStarter }
		local state = Engine.newMatch({ decks = decks, seed = seed })
		local bot = Rng.seed(seed * 7 + 1)
		local steps = 0
		while not state.result do
			steps += 1
			assert(steps < Config.MaxActionsPerMatch + 10, "duel never ended")
			local index = Engine.waitingOn(state) :: number

			-- The other Clasher may not act out of turn, and a refused action changes nothing.
			local roll
			bot, roll = Rng.int(bot, 0, 100000)
			local junk = fuzzAction(state, index, roll)
			local log = state.log
			state.log = {}
			local before = Engine.copy(state)
			state.log = log
			before.log = table.create(#log, "") -- same length; `same` compares the log by length
			local ok = Engine.apply(state, Board.other(index), junk)
			if ok then
				-- Only Concede-like moves are ever legal for the waiting Clasher; none are in the fuzz list.
				error("out-of-turn action was accepted: " .. junk.type)
			end
			assert(same(before, state), "a refused out-of-turn action changed the state")
			local fuzzOk = Engine.apply(state, index, junk)
			if not fuzzOk then
				assert(same(before, state), "a refused " .. junk.type .. " changed the state")
			else
				checkInvariants(state)
				continue
			end

			local actions = Legal.actions(state, index)
			assert(#actions > 0, "no legal action")
			-- Lean toward playing cards so duels end by damage, not only by running out of cards.
			local pick
			bot, pick = Rng.int(bot, 1, #actions)
			if #actions > 1 and actions[pick].type == "NextPhase" then
				bot, pick = Rng.int(bot, 1, #actions)
			end
			local done, err = Engine.apply(state, index, actions[pick])
			assert(done, "legal action refused: " .. tostring(err))
			checkInvariants(state)
		end
		return state
	end

	t.test(`{GAMES} random duels keep every rule invariant`, function()
		local wins = { 0, 0, 0 }
		local realmWins: { [string]: number } = {}
		local firstWins = 0
		local reasons: { [string]: number } = {}
		for game = 1, GAMES do
			local state = playOne(game, (game % 2) + 1)
			local winner = state.result.winner
			wins[if winner then winner else 3] += 1
			if winner then
				local bannerId = state.players[winner].bannerId
				realmWins[bannerId] = (realmWins[bannerId] or 0) + 1
				if winner == state.firstPlayer then
					firstWins += 1
				end
			end
			local reason = string.gsub(state.result.reason, "%d", "N")
			reasons[reason] = (reasons[reason] or 0) + 1
		end
		local parts = {}
		for reason, n in reasons do
			table.insert(parts, `{reason}: {n}`)
		end
		table.sort(parts)
		print(
			`  simulation ({GAMES} random-bot duels): Ember Wilds won {realmWins.EmberWildsBanner or 0}, `
				.. `Iron Citadel won {realmWins.IronCitadelBanner or 0}, draws {wins[3]}, `
				.. `first Clasher won {firstWins}; endings: {table.concat(parts, "; ")}`
		)
	end)

	t.test("same seed and same choices replay the same duel", function()
		local a = playOne(77, 1)
		local b = playOne(77, 1)
		t.eq(table.concat(a.log, "\n"), table.concat(b.log, "\n"))
		t.eq(snapshot(a), snapshot(b))
		t.eq(snapshot(a.result), snapshot(b.result))
	end)
end
