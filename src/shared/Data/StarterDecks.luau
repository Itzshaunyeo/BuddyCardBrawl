--!strict
--[[
	StarterDecks (ModuleScript)
	Studio location: ReplicatedStorage > Shared > Data > StarterDecks

	The ready-to-play starter decks, keyed by deck id. Each deck has exactly 50
	cards, at most 4 copies of any card, and only cards from its Banner's realm
	plus Generic cards. The Partner is always a monster in the deck.
]]

local Types = require("../Types")

local StarterDecks: { [string]: Types.DeckList } = {
	-- Aggro: lots of cheap attackers, Twin Strike and Pierce, then a Finisher.
	EmberWildsStarter = {
		name = "Ember Wilds Starter",
		banner = "EmberWildsBanner",
		partner = "EW001",
		cards = {
			-- Monsters (30)
			EW001 = 4, -- Cinderfang (Weight 1, Partner)
			EW002 = 2, -- Pyreclaw Wyvern (Weight 2)
			EW003 = 2, -- Ember Pup (Weight 0)
			EW004 = 1, -- Spark Salamander (Weight 0)
			EW005 = 3, -- Ashtail Fox (Weight 1)
			EW006 = 3, -- Flamewing Hatchling (Weight 1)
			EW007 = 3, -- Magma Hound (Weight 1)
			EW008 = 3, -- Kindle Raptor (Weight 1)
			EW009 = 2, -- Scorchhorn Rhino (Weight 1)
			EW010 = 2, -- Blaze Lizard Scout (Weight 1)
			EW011 = 2, -- Searing Basilisk (Weight 2)
			EW012 = 1, -- Triflame Chimera (Weight 2)
			EW013 = 1, -- Volcanic Tyrant Wyrm (Weight 3)
			EW014 = 1, -- Inferno Colossus (Weight 3)
			-- Spells (8)
			EW015 = 2, -- Flare Burst
			EW016 = 1, -- Roaring Rally
			EW017 = 1, -- Kindling Ritual
			EW018 = 2, -- Heat Haze (Reaction)
			EW019 = 1, -- Backdraft (Reaction)
			EW020 = 1, -- Second Wind Blaze
			-- Gear (3)
			EW021 = 1, -- Flamebrand Claws
			EW022 = 1, -- Dragonbone Spear
			EW023 = 1, -- Blazing Talon Blade
			-- Finishers (4)
			EW024 = 3, -- Meteor Roar
			EW025 = 1, -- Crimson Skyfall
			-- Generic (5)
			GN001 = 1, -- Neon Insight
			GN003 = 1, -- Street Snack
			GN004 = 2, -- Arcade Shield (Reaction)
			GN007 = 1, -- Pep Talk
		},
	},

	-- Control: sturdy monsters with Essence Ward, Gear breaking and strong Gear.
	IronCitadelStarter = {
		name = "Iron Citadel Starter",
		banner = "IronCitadelBanner",
		partner = "IC001",
		cards = {
			-- Monsters (29)
			IC001 = 4, -- Bulwark Prime (Weight 2, Partner)
			IC002 = 3, -- Rivet Squire (Weight 1)
			IC003 = 1, -- Cog Sentry (Weight 0)
			IC004 = 2, -- Gearling Drone (Weight 0)
			IC005 = 3, -- Shieldbearer Knight (Weight 1)
			IC006 = 2, -- Steamhelm Guard (Weight 1)
			IC007 = 2, -- Lancer Unit Mk-I (Weight 1)
			IC008 = 2, -- Scrapper Bot (Weight 1)
			IC009 = 3, -- Aegis Warden (Weight 1)
			IC010 = 2, -- Bastion Engineer (Weight 1)
			IC011 = 2, -- Ironclad Paladin (Weight 2)
			IC012 = 1, -- Siegebreaker Mech (Weight 2)
			IC013 = 1, -- Citadel Titan Mk-IX (Weight 3)
			IC014 = 1, -- Grand Marshal Valora (Weight 3)
			-- Spells (8)
			IC015 = 2, -- Tactical Scan
			IC016 = 1, -- Reinforce Plating
			IC017 = 1, -- Disarm Protocol
			IC018 = 2, -- Barrier Matrix (Reaction)
			IC019 = 1, -- Overload Spike (Reaction)
			IC020 = 1, -- Purge Directive
			-- Gear (5)
			IC021 = 2, -- Rampart Halberd
			IC022 = 1, -- Tower Shield Lance
			IC023 = 2, -- Arc Reactor Greatsword
			-- Finishers (4)
			IC024 = 3, -- Judgment Cannon
			IC025 = 1, -- Fortress Requiem
			-- Generic (4)
			GN001 = 1, -- Neon Insight
			GN004 = 1, -- Arcade Shield (Reaction)
			GN005 = 1, -- Lucky Recovery (Reaction)
			GN009 = 1, -- Arcadia Patrol Bot (Weight 1)
		},
	},
}

return StarterDecks
