--!nonstrict
--[[
	TestKit (ModuleScript)
	Studio location: ServerStorage > Tests > TestKit

	A tiny test framework that runs the same way in Studio and in Lune.
	Each spec module returns `function(t, M)`:
	  t.test(name, fn)        -- register a test
	  t.eq(actual, expected)  -- fail unless equal
	  t.ok(value, message)    -- fail unless truthy
	M is a table of the game modules (Engine, Board, Config, ...), passed in by the runner.
]]

local TestKit = {}

export type Result = { passed: number, failed: number, lines: { string } }

local function describe(value: any): string
	if type(value) == "string" then
		return string.format("%q", value)
	end
	return tostring(value)
end

function TestKit.run(specs: { { name: string, fn: any } }, modules: any): Result
	local result: Result = { passed = 0, failed = 0, lines = {} }
	for _, spec in specs do
		local tests: { { name: string, fn: () -> () } } = {}
		local t = {}
		function t.test(name: string, fn: () -> ())
			table.insert(tests, { name = name, fn = fn })
		end
		function t.ok(value: any, message: string?)
			if not value then
				error(message or "expected a true value", 2)
			end
		end
		function t.eq(actual: any, expected: any, message: string?)
			if actual ~= expected then
				error(`{message or "values differ"}: expected {describe(expected)}, got {describe(actual)}`, 2)
			end
		end
		local loaded, loadErr = pcall(spec.fn, t, modules)
		if not loaded then
			result.failed += 1
			table.insert(result.lines, `FAIL {spec.name} (could not load): {loadErr}`)
			continue
		end
		for _, test in tests do
			local ok, err = pcall(test.fn)
			if ok then
				result.passed += 1
				table.insert(result.lines, `pass {spec.name} > {test.name}`)
			else
				result.failed += 1
				table.insert(result.lines, `FAIL {spec.name} > {test.name}: {err}`)
			end
		end
	end
	return result
end

return TestKit
