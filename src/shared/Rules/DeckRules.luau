--!strict
--[[
	DeckRules (ModuleScript)
	Studio location: ReplicatedStorage > Shared > Rules > DeckRules

	Checks whether a deck is legal. The deck builder on the client can use it for
	live validation, and the server runs it again when a deck is saved and when a
	match starts (never trust the client's own check).
]]

local Config = require("../Config")
local Types = require("../Types")
local CardDatabase = require("../Data/CardDatabase")
local Banners = require("../Data/Banners")

local DeckRules = {}

-- Returns (true, {}) for a legal deck, or (false, list of problems).
-- `owned` is optional: card id -> how many the Clasher owns. When given, the deck
-- may not use more copies than the Clasher owns.
function DeckRules.validate(deck: Types.DeckList, owned: { [string]: number }?): (boolean, { string })
	local problems: { string } = {}

	if type(deck) ~= "table" or type(deck.cards) ~= "table" then
		return false, { "Deck data is missing." }
	end

	local banner = Banners[deck.banner]
	if not banner then
		table.insert(problems, "Choose a Banner.")
	end

	local total = 0
	-- Sort ids so the problem list comes out in the same order every time.
	local ids: { string } = {}
	for id in deck.cards do
		table.insert(ids, id)
	end
	table.sort(ids)

	for _, id in ids do
		local count = deck.cards[id]
		local card = CardDatabase.get(id)
		if type(count) ~= "number" or count ~= math.floor(count) or count < 1 then
			table.insert(problems, `Bad count for card {id}.`)
		elseif not card then
			table.insert(problems, `Unknown card {id}.`)
		else
			total += count
			if count > Config.MaxCopies then
				table.insert(problems, `{card.name}: at most {Config.MaxCopies} copies allowed (you have {count}).`)
			end
			if banner and card.realm ~= "Generic" and card.realm ~= banner.realm then
				table.insert(problems, `{card.name} is not allowed by the {banner.name}.`)
			end
			if owned and (owned[id] or 0) < count then
				table.insert(problems, `You only own {owned[id] or 0} of {card.name}.`)
			end
		end
	end

	if total ~= Config.DeckSize then
		table.insert(problems, `A deck needs exactly {Config.DeckSize} cards (this one has {total}).`)
	end

	local partner = CardDatabase.get(deck.partner or "")
	if not partner then
		table.insert(problems, "Choose a Partner.")
	elseif partner.type ~= "Monster" then
		table.insert(problems, `{partner.name} is not a monster, so it cannot be your Partner.`)
	elseif not deck.cards[partner.id] then
		table.insert(problems, `Your Partner {partner.name} must be in the deck.`)
	end

	return #problems == 0, problems
end

-- Turns a deck list into a flat list of card ids (handy for building a match deck).
function DeckRules.expand(deck: Types.DeckList): { string }
	local ids: { string } = {}
	for id in deck.cards do
		table.insert(ids, id)
	end
	table.sort(ids)
	local flat: { string } = {}
	for _, id in ids do
		for _ = 1, deck.cards[id] do
			table.insert(flat, id)
		end
	end
	return flat
end

return table.freeze(DeckRules)
