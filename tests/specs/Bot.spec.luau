--!nonstrict
-- The practice bot: it only picks legal actions and its duels always finish.
return function(t: any, M: any)
	local Engine = M.Engine
	local Legal = M.Legal
	local Bot = M.Bot
	local Rng = M.Rng
	local Decks = M.StarterDecks
	local GAMES = math.max(5, math.floor((M.simulationGames or 50) / 10))

	local function sameAction(a, b): boolean
		if a.type ~= b.type or a.uid ~= b.uid or a.slot ~= b.slot or a.toSlot ~= b.toSlot or a.target ~= b.target then
			return false
		end
		if (a.redraw or false) ~= (b.redraw or false) then
			return false
		end
		for _, key in { "targets", "attackers" } do
			local x, y = a[key] or {}, b[key] or {}
			if #x ~= #y then
				return false
			end
			for i = 1, #x do
				if x[i] ~= y[i] then
					return false
				end
			end
		end
		return true
	end

	t.test("bot vs bot duels finish with a winner and only legal moves", function()
		local decided = 0
		for game = 1, GAMES do
			local state = Engine.newMatch({
				decks = { Decks.EmberWildsStarter, Decks.IronCitadelStarter },
				seed = 9000 + game,
			})
			local rngs = { Rng.seed(game), Rng.seed(game + 500) }
			local steps = 0
			while not state.result and steps < 3000 do
				steps += 1
				local index = Engine.waitingOn(state)
				local action
				action, rngs[index] = Bot.choose(state, index, rngs[index])
				t.ok(action ~= nil, "bot found no action")
				local isListed = false
				for _, legal in Legal.actions(state, index) do
					if sameAction(legal, action) then
						isListed = true
						break
					end
				end
				t.ok(isListed, "bot chose an action Legal.actions does not list: " .. tostring(action.type))
				local ok, reason = Engine.apply(state, index, action)
				t.ok(ok, "bot action refused: " .. tostring(reason))
			end
			t.ok(state.result ~= nil, "duel did not finish")
			if state.result and state.result.winner then
				decided += 1
			end
		end
		-- The bot really attacks, so most duels end with a winner rather than a deck-out draw.
		t.ok(decided >= GAMES / 2, `only {decided} of {GAMES} bot duels had a winner`)
	end)
end
