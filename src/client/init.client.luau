--!strict
--[[
	Client (LocalScript) - the one client entry point
	Studio location: StarterPlayer > StarterPlayerScripts > Client

	For now it only checks that the shared game data and the remotes reached
	this player. The duel UI controllers arrive in a later step as
	ModuleScripts inside this script.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CardDatabase = require(Shared:WaitForChild("Data"):WaitForChild("CardDatabase")) :: any
local remotes = ReplicatedStorage:WaitForChild("Remotes", 10)

if remotes then
	print(`[BuddyCardBrawl] Client ready: {#CardDatabase.all()} cards loaded, {#remotes:GetChildren()} remotes found`)
else
	warn("[BuddyCardBrawl] Client could not find ReplicatedStorage > Remotes. Is the Server script running?")
end
