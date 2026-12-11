--!strict
--[[
	Client (LocalScript) - the one client entry point
	Studio location: StarterPlayer > StarterPlayerScripts > Client

	Waits for the shared game data and the remotes, then starts the duel board
	(the ModuleScript DuelBoard inside this script).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CardDatabase = require(Shared:WaitForChild("Data"):WaitForChild("CardDatabase")) :: any
local remotes = ReplicatedStorage:WaitForChild("Remotes", 10)

if remotes then
	print(`[BuddyCardBrawl] Client ready: {#CardDatabase.all()} cards loaded, {#remotes:GetChildren()} remotes found`)
	local DuelBoard = require(script:WaitForChild("DuelBoard")) :: any
	DuelBoard.start(remotes)
else
	warn("[BuddyCardBrawl] Client could not find ReplicatedStorage > Remotes. Is the Server script running?")
end
