--!strict
--[[
	Server (Script) - the one server entry point
	Studio location: ServerScriptService > Server

	Loads every ModuleScript in ServerScriptService > Server > Systems in two
	phases: first `init` on all of them (set-up, no waiting), then `start` on
	all of them (long-running work). Every server feature is a module in
	Systems; there are no other server Scripts.
]]

local Systems = script:WaitForChild("Systems")

local loaded: { [string]: any } = {}
local names: { string } = {}
for _, child in Systems:GetChildren() do
	if child:IsA("ModuleScript") then
		loaded[child.Name] = require(child) :: any
		table.insert(names, child.Name)
	end
end
table.sort(names) -- same order every time

for _, name in names do
	local system = loaded[name]
	if type(system.init) == "function" then
		system.init()
	end
end
for _, name in names do
	local system = loaded[name]
	if type(system.start) == "function" then
		task.spawn(system.start)
	end
end

print(`[BuddyCardBrawl] Server started ({#names} systems: {table.concat(names, ", ")})`)
