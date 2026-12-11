--!strict
--[[
	RemoteList (ModuleScript)
	Studio location: ReplicatedStorage > Shared > RemoteList

	The one list of every RemoteEvent in the game. The server creates them at
	startup inside ReplicatedStorage > Remotes (a folder made by code, so you do
	not create it by hand). To add a remote, add one line here.

	Direction tells you who fires it:
	  ClientToServer: the client asks, the server checks everything and decides
	  ServerToClient: the server tells a client what changed
]]

export type RemoteSpec = {
	name: string,
	direction: "ClientToServer" | "ServerToClient",
	maxPerSecond: number?, -- rate limit for ClientToServer remotes
}

local RemoteList: { RemoteSpec } = {
	-- Start a practice duel against the bot (payload: { deckId = "EmberWildsStarter" }).
	{ name = "DuelRequest", direction = "ClientToServer", maxPerSecond = 2 },
	-- A Clasher's duel action (call a monster, attack, pass, ...).
	{ name = "MatchAction", direction = "ClientToServer", maxPerSecond = 10 },
	-- The server sends each viewer only what they may see (see Rules > Views).
	{ name = "MatchUpdate", direction = "ServerToClient" },
	-- The server opens a Reaction window with a countdown for the responder.
	{ name = "ReactionPrompt", direction = "ServerToClient" },
}

return RemoteList
