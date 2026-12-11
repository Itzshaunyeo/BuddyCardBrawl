--!nonstrict
--[[
	Generic (ModuleScript)
	Studio location: ReplicatedStorage > Shared > Data > Cards > Generic

	Generic cards belong to no realm, so any deck may use them. They are basic
	support: drawing, Charge, Life, and simple Reactions. Generic cards never
	include Finishers.

	Pure data: the rules engine reads these tables, nothing here runs.
]]

local Types = require("../../Types")

local ART = "rbxassetid://0" -- placeholder until card art is uploaded

local cards: { Types.CardDef } = {
	-- Spells -------------------------------------------------------------------
	{
		id = "GN001",
		name = "Neon Insight",
		realm = "Generic",
		type = "Spell",
		cost = { charge = 1 },
		effects = {
			{ trigger = "OnCast", op = "Draw", amount = 2, text = "Draw 2 cards." },
		},
		rarity = "Common",
		series = "S1",
		artId = ART,
		text = "Draw 2 cards.",
		flavor = "The billboards of Neo Arcadia always seem to know what you need.",
	},
	{
		id = "GN002",
		name = "Power Surge",
		realm = "Generic",
		type = "Spell",
		cost = { charge = 0, life = 1 },
		effects = {
			{
				trigger = "OnCast",
				op = "GainCharge",
				amount = 2,
				text = "Put the top 2 cards of your deck into your Charge.",
			},
		},
		rarity = "Uncommon",
		series = "S1",
		artId = ART,
		text = "Pay 1 Life. Put the top 2 cards of your deck into your Charge.",
		flavor = "The whole block flickers for a second. Worth it.",
	},
	{
		id = "GN003",
		name = "Street Snack",
		realm = "Generic",
		type = "Spell",
		cost = { charge = 1 },
		effects = {
			{ trigger = "OnCast", op = "GainLife", target = "Controller", amount = 2, text = "Gain 2 Life." },
		},
		rarity = "Common",
		series = "S1",
		artId = ART,
		text = "Gain 2 Life.",
		flavor = "Best noodle cart in the city. Open all night.",
	},
	{
		id = "GN004",
		name = "Arcade Shield",
		realm = "Generic",
		type = "Spell",
		cost = { charge = 1 },
		reaction = true,
		effects = {
			{ trigger = "OnCast", op = "NegateAttack", text = "Cancel the current attack." },
		},
		rarity = "Uncommon",
		series = "S1",
		artId = ART,
		text = "Reaction. Cancel the current attack.",
		flavor = "Insert one coin. Block one hit.",
	},
	{
		id = "GN005",
		name = "Lucky Recovery",
		realm = "Generic",
		type = "Spell",
		cost = { charge = 1 },
		reaction = true,
		effects = {
			{ trigger = "OnCast", op = "GainLife", target = "Controller", amount = 2, text = "Gain 2 Life." },
		},
		rarity = "Common",
		series = "S1",
		artId = ART,
		text = "Reaction. Gain 2 Life.",
		flavor = "Sometimes the city looks after its own.",
	},
	{
		id = "GN006",
		name = "Hustle Up",
		realm = "Generic",
		type = "Spell",
		cost = { charge = 1 },
		effects = {
			{ trigger = "OnCast", op = "Stand", target = "ChosenOwnMonster", text = "Stand one of your monsters." },
		},
		rarity = "Uncommon",
		series = "S1",
		artId = ART,
		text = "Stand one of your monsters.",
		flavor = "No time to rest. The match is still on.",
	},
	{
		id = "GN007",
		name = "Pep Talk",
		realm = "Generic",
		type = "Spell",
		cost = { charge = 0 },
		effects = {
			{
				trigger = "OnCast",
				op = "Buff",
				target = "ChosenOwnMonster",
				stat = "Power",
				amount = 2,
				text = "One of your monsters gets Power +2 this turn.",
			},
		},
		rarity = "Common",
		series = "S1",
		artId = ART,
		text = "One of your monsters gets Power +2 this turn.",
		flavor = "You got this. Seriously. Go!",
	},

	-- Monsters ---------------------------------------------------------------
	{
		id = "GN008",
		name = "Neon Alley Cat",
		realm = "Generic",
		type = "Monster",
		cost = { charge = 0 },
		weight = 0,
		power = 1,
		defense = 1,
		critical = 1,
		effects = {
			{ trigger = "OnDestroy", op = "Draw", amount = 1, text = "When this is destroyed, draw a card." },
		},
		rarity = "Common",
		series = "S1",
		artId = ART,
		text = "When this is destroyed, draw a card.",
		flavor = "It always lands on its feet, and usually on your cards.",
	},
	{
		id = "GN009",
		name = "Arcadia Patrol Bot",
		realm = "Generic",
		type = "Monster",
		cost = { charge = 1 },
		weight = 1,
		power = 3,
		defense = 3,
		critical = 1,
		effects = {
			{ trigger = "OnCall", op = "GainLife", target = "Controller", amount = 1, text = "When called, gain 1 Life." },
		},
		rarity = "Common",
		series = "S1",
		artId = ART,
		text = "When this is called, gain 1 Life.",
		flavor = "Keeping the streets of Neo Arcadia safe, one beep at a time.",
	},

	-- Gear -----------------------------------------------------------------------
	{
		id = "GN010",
		name = "Practice Bat",
		realm = "Generic",
		type = "Gear",
		cost = { charge = 1 },
		power = 3,
		critical = 1,
		rarity = "Common",
		series = "S1",
		artId = ART,
		text = "No special ability.",
		flavor = "Every champion started by swinging one of these.",
	},
}

return cards
