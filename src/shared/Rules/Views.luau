--!strict
--[[
	Views (ModuleScript)
	Studio location: ReplicatedStorage > Shared > Rules > Views

	Turns the full match state into what one viewer is allowed to see. The
	server sends only this to clients:
	  - a Clasher sees their own hand; the opponent's hand and both decks are counts
	  - Charge is face down, so each Charge zone is a count
	  - spectators (viewer = nil) see no hands at all
	  - the random seed and the deck order are never sent
]]

local Types = require("../Types")
local Board = require("./Board")

type MatchState = Types.MatchState
type CardInstance = Types.CardInstance

local Views = {}

local function publicCard(card: CardInstance)
	return {
		uid = card.uid,
		cardId = card.cardId,
		rested = card.rested,
		essenceCount = #card.essence,
		power = Board.stat(card, "Power"),
		defense = Board.stat(card, "Defense"),
		critical = Board.stat(card, "Critical"),
	}
end

local function handCard(card: CardInstance)
	return { uid = card.uid, cardId = card.cardId }
end

-- viewer: 1 or 2 for a Clasher, nil for a spectator.
function Views.forViewer(state: MatchState, viewer: number?)
	local players = {}
	for index, player in state.players do
		local field = {}
		for _, slot in Board.SLOTS do
			local card = player.field[slot]
			field[slot] = if card then publicCard(card) else nil
		end
		local drop = {}
		for _, card in player.drop do
			table.insert(drop, handCard(card))
		end
		local view = {
			index = index,
			life = player.life,
			handCount = #player.hand,
			deckCount = #player.deck,
			chargeCount = #player.charge,
			drop = drop,
			field = field,
			gear = if player.gear then publicCard(player.gear) else nil,
			bannerId = player.bannerId,
			partnerCardId = player.partnerCardId,
			bondGiftUsed = player.bondGiftUsed,
			hand = nil :: { any }?,
		}
		if viewer == index then
			local hand = {}
			for _, card in player.hand do
				table.insert(hand, handCard(card))
			end
			view.hand = hand
		end
		players[index] = view
	end

	local attack = state.attack
	return {
		you = viewer,
		players = players,
		activePlayer = state.activePlayer,
		turn = state.turn,
		phase = state.phase,
		window = if state.window then { kind = state.window.kind, responder = state.window.responder } else nil,
		attack = if attack
			then {
				attacker = attack.attacker,
				attackerRefs = table.clone(attack.attackerRefs),
				target = attack.target,
			}
			else nil,
		result = if state.result then { winner = state.result.winner, reason = state.result.reason } else nil,
	}
end

return table.freeze(Views)
