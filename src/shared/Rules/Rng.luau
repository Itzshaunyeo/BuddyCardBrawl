--!strict
--[[
	Rng (ModuleScript)
	Studio location: ReplicatedStorage > Shared > Rules > Rng

	A small seeded random number generator (xorshift32). The match keeps its own
	generator state, so the same seed and the same actions always replay to the
	same result. The server picks the seed; clients never see it.
]]

local Rng = {}

local MASK = 0xFFFFFFFF

-- Turns any number into a valid non-zero 32-bit state.
function Rng.seed(seed: number): number
	local s = bit32.band(math.floor(math.abs(seed)), MASK)
	if s == 0 then
		s = 0x9E3779B9
	end
	return s
end

-- Advances the state. Returns (newState, value in 0 .. 2^32-1).
function Rng.next(state: number): (number, number)
	local x = state
	x = bit32.bxor(x, bit32.band(bit32.lshift(x, 13), MASK))
	x = bit32.bxor(x, bit32.rshift(x, 17))
	x = bit32.bxor(x, bit32.band(bit32.lshift(x, 5), MASK))
	x = bit32.band(x, MASK)
	return x, x
end

-- Integer in lo..hi, both ends included. Uses rejection so every value is equally likely.
function Rng.int(state: number, lo: number, hi: number): (number, number)
	local range = hi - lo + 1
	assert(range >= 1, "Rng.int: empty range")
	local limit = 4294967296 - (4294967296 % range)
	local value
	repeat
		state, value = Rng.next(state)
	until value < limit
	return state, lo + (value % range)
end

-- Fisher-Yates shuffle in place. Returns the new state.
function Rng.shuffle<T>(state: number, list: { T }): number
	for i = #list, 2, -1 do
		local j
		state, j = Rng.int(state, 1, i)
		list[i], list[j] = list[j], list[i]
	end
	return state
end

return Rng
