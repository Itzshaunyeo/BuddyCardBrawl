--!strict
--[[
	Config (ModuleScript)
	Studio location: ReplicatedStorage > Shared > Config

	Every tunable rule value for BuddyCardBrawl lives here, so you can rebalance
	the game without touching any other script. The table is frozen: if another
	script tries to change a value at runtime you get an error straight away
	instead of a silent bug.

	Clients can read this module (it is in ReplicatedStorage). That is fine: the
	server still checks every rule itself.
]]

local Config = {
	-- Deck building ---------------------------------------------------------
	DeckSize = 50, -- exact number of cards in a legal deck
	MaxCopies = 4, -- most copies of one card id allowed in a deck

	-- Starting values (a Banner may override Life and Charge) ----------------
	StartingLife = 10,
	StartingCharge = 2,
	OpeningHandSize = 6,
	MulligansAllowed = 1, -- how many times a Clasher may redraw their opening hand

	-- Turn structure --------------------------------------------------------
	FirstPlayerSkipsFirstDraw = true, -- the Clasher who goes first skips the turn-1 draw
	FirstPlayerTurnOneAttackLimit = 1, -- attacks allowed on the very first turn (set 0 for no limit)
	ChargeUpsPerTurn = 1, -- how many times a Clasher may Charge Up each turn
	ChargeUpDraws = 1, -- cards drawn after a Charge Up
	DrawPerTurn = 1,

	-- Field -----------------------------------------------------------------
	MaxFieldWeight = 3, -- total Weight of monsters a Clasher may have on the field
	ShiftsPerMonsterPerTurn = 1, -- how many times one monster with Shift may Shift each turn

	-- Partner ---------------------------------------------------------------
	BondGiftLife = 1, -- Life gained the first time each game you call your Partner

	-- Finishers -------------------------------------------------------------
	FinisherEndsTurn = true, -- casting a Finisher moves straight to the End phase

	-- Reaction windows ------------------------------------------------------
	-- Which moments open a timed window where the other Clasher may cast Reactions.
	ReactionWindows = table.freeze({
		AttackDeclared = true,
		BeforeDamage = true,
		EndOfTurn = true,
	}),
	ReactionWindowSeconds = 8,
	-- If true, a window is skipped when the responder has no Reaction they could cast.
	-- Faster, but it tells the attacker the defender has no Reaction, so it is off.
	AutoPassWhenNoReaction = false,

	-- Timers (used by the server match service in a later step) --------------
	TurnTimerSeconds = 90,
	ReserveBankSeconds = 60, -- extra time a Clasher can dip into once per match
	ReconnectGraceSeconds = 60,

	-- Safety limits ---------------------------------------------------------
	MaxEffectsPerAction = 100, -- stops endless trigger loops
	MaxActionsPerMatch = 5000, -- a match that runs longer than this ends in a draw

	-- Practice duels against the bot (the visible duel board) ----------------
	Practice = table.freeze({
		BotThinkSeconds = 0.9, -- pause before each bot move so you can follow it
		BotMaxActionsPerTurn = 40, -- safety: after this many moves in one turn the bot just moves on
		BotName = "Rival Bot",
	}),

	-- Debug -----------------------------------------------------------------
	Debug = table.freeze({
		-- In Studio only: run the rules unit tests when you press Play and print the results.
		RunRulesTestsInStudio = true,
		-- In Studio only: play one AI-free sample duel between the starter decks and print the log.
		RunSampleDuelInStudio = false,
	}),
}

return table.freeze(Config)
