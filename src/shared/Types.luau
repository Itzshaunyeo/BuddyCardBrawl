--!strict
--[[
	Types (ModuleScript)
	Studio location: ReplicatedStorage > Shared > Types

	Shared type definitions. This module has no code that runs; other modules
	use it so the Luau type checker can catch mistakes like a misspelled field.
]]

-- Card data ------------------------------------------------------------------

export type CardType = "Monster" | "Spell" | "Gear" | "Finisher"
export type Rarity = "Common" | "Uncommon" | "Rare" | "UltraRare" | "SecretRare"
export type Trigger = "OnCall" | "OnCast" | "OnAttack" | "OnDestroy" | "StartOfTurn" | "EndOfTurn"

-- Who an effect works on. "Chosen..." targets are picked by the Clasher when the
-- card is played (the action's `targets` list).
export type TargetKind =
	"Self" -- the card that owns the effect
	| "Controller" -- the Clasher who controls the card
	| "Opponent" -- the other Clasher
	| "ChosenOpponentMonster"
	| "ChosenOwnMonster"
	| "AllOpponentMonsters"
	| "AllOwnMonsters"
	| "OpponentGear"
	| "Attackers" -- the cards in the current attack (used by Reactions)
	| "AttackTarget" -- the monster being attacked (used by Reactions)

export type Condition = {
	kind: "OpponentLifeAtMost" | "ControllerLifeAtMost" | "ControllerHasMonsterInCenter" | "OpponentHasNoCenter" | "ControllerHasGear",
	value: number?,
}

export type EffectSpec = {
	trigger: Trigger,
	op: string, -- name of an operation in Rules/Effects (e.g. "Draw", "Destroy")
	target: TargetKind?,
	amount: number?,
	stat: ("Power" | "Defense" | "Critical")?,
	condition: Condition?,
	text: string?, -- optional human-readable text for the card UI
}

export type Keywords = {
	TwinStrike: boolean?,
	TrinityStrike: boolean?,
	Pierce: boolean?,
	EssenceWard: boolean?,
	Shift: boolean?,
	Bloodbond: number?, -- Bloodbond N
}

export type CardCost = {
	charge: number?,
	life: number?,
}

export type CardDef = {
	id: string,
	name: string,
	realm: string, -- "EmberWilds" | "IronCitadel" | "Generic" | ...
	type: CardType,
	cost: CardCost,
	weight: number?, -- monsters only
	power: number?, -- monsters and Gear
	defense: number?, -- monsters only
	critical: number?, -- monsters and Gear
	essenceOnCall: number?, -- put this many cards from the top of the deck under it when called
	keywords: Keywords?,
	reaction: boolean?, -- spells only: castable on the opponent's turn
	finisherCondition: Condition?, -- Finishers only
	effects: { EffectSpec }?,
	rarity: Rarity,
	series: string,
	artId: string,
	text: string?,
	flavor: string?,
}

export type BannerDef = {
	id: string,
	name: string,
	realm: string,
	startingLife: number?,
	startingCharge: number?,
}

export type DeckList = {
	name: string,
	banner: string, -- banner id
	partner: string, -- card id of the Partner monster
	cards: { [string]: number }, -- card id -> count
}

-- Match state ------------------------------------------------------------------

export type Slot = "Left" | "Center" | "Right"
export type Phase = "Setup" | "Stand" | "Draw" | "ChargeUp" | "Main" | "Attack" | "Finale" | "End" | "GameOver"

export type CardInstance = {
	uid: string, -- unique per card in a match, e.g. "P1-017"
	cardId: string,
	owner: number, -- player index 1 or 2
	rested: boolean,
	attacksThisTurn: number,
	shiftsThisTurn: number,
	essence: { CardInstance }, -- cards stacked under this card
	buffs: { [string]: number }, -- Power / Defense / Critical changes until end of turn
}

export type PlayerState = {
	index: number,
	userId: number?, -- Roblox UserId, nil for AI or tests
	life: number,
	deck: { CardInstance }, -- index 1 is the top of the deck
	hand: { CardInstance },
	charge: { CardInstance },
	drop: { CardInstance },
	field: { [string]: CardInstance }, -- keys "Left", "Center", "Right"
	gear: CardInstance?,
	bannerId: string,
	partnerCardId: string,
	bondGiftUsed: boolean,
	mulligansLeft: number,
	setupDone: boolean,
	chargeUpsThisTurn: number,
	attacksThisTurn: number,
}

export type Attack = {
	attacker: number, -- player index
	attackerRefs: { string }, -- "Left" | "Center" | "Right" | "Gear"
	attackerUids: { string },
	target: string, -- "Left" | "Center" | "Right" | "Player"
	targetUid: string?,
	negated: boolean,
}

export type Window = {
	kind: "AttackDeclared" | "BeforeDamage" | "EndOfTurn",
	responder: number,
}

export type MatchResult = {
	winner: number?, -- nil means a draw
	reason: string,
}

export type MatchState = {
	players: { PlayerState },
	activePlayer: number,
	firstPlayer: number,
	turn: number,
	phase: Phase,
	attack: Attack?,
	window: Window?,
	pendingStep: string?, -- what happens after the open Reaction window closes
	result: MatchResult?,
	rngState: number,
	nextUid: number,
	actionCount: number,
	log: { string },
}

-- Actions a Clasher can send to the rules engine -----------------------------------

export type Action = {
	type: string,
	uid: string?,
	slot: string?,
	toSlot: string?,
	targets: { string }?,
	attackers: { string }?,
	target: string?,
	redraw: boolean?,
}

return {}
