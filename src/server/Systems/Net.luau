--!strict
--[[
	Net (ModuleScript)
	Studio location: ServerScriptService > Server > Systems > Net

	Creates every RemoteEvent listed in ReplicatedStorage > Shared > RemoteList,
	inside a folder ReplicatedStorage > Remotes, and gives other server systems
	a safe way to listen to them:

	    Net.on("MatchAction", function(player, payload) ... end)

	Every handler gets a rate limit per player and only runs for real Players.
	The handler must still check the payload's type and contents itself.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteList = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RemoteList"))

local Net = {}

local remotes: { [string]: RemoteEvent } = {}
local specs: { [string]: any } = {}
-- player -> remote name -> { tokens, last }
local buckets: { [Player]: { [string]: { tokens: number, last: number } } } = {}

function Net.init()
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Remotes"
		folder.Parent = ReplicatedStorage
	end
	for _, spec in RemoteList do
		local remote = Instance.new("RemoteEvent")
		remote.Name = spec.name
		remote.Parent = folder
		remotes[spec.name] = remote
		specs[spec.name] = spec
	end
	Players.PlayerRemoving:Connect(function(player)
		buckets[player] = nil
	end)
end

-- Token bucket: allows short bursts but no more than maxPerSecond on average.
local function allow(player: Player, name: string): boolean
	local limit = specs[name].maxPerSecond or 5
	local perPlayer = buckets[player]
	if not perPlayer then
		perPlayer = {}
		buckets[player] = perPlayer
	end
	local now = os.clock()
	local bucket = perPlayer[name]
	if not bucket then
		bucket = { tokens = limit, last = now }
		perPlayer[name] = bucket
	end
	bucket.tokens = math.min(limit, bucket.tokens + (now - bucket.last) * limit)
	bucket.last = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

-- Listens to a ClientToServer remote. The handler gets (player, payload: unknown).
function Net.on(name: string, handler: (Player, unknown) -> ())
	local remote = remotes[name]
	assert(remote, "Unknown remote " .. name)
	assert(specs[name].direction == "ClientToServer", name .. " is not a ClientToServer remote")
	remote.OnServerEvent:Connect(function(player: Player, payload: unknown)
		if typeof(player) ~= "Instance" or not player:IsA("Player") then
			return
		end
		if not allow(player, name) then
			return -- too many requests: ignore quietly
		end
		handler(player, payload)
	end)
end

-- Sends a ServerToClient remote to one player.
function Net.fire(name: string, player: Player, payload: any)
	local remote = remotes[name]
	assert(remote, "Unknown remote " .. name)
	remote:FireClient(player, payload)
end

return Net
