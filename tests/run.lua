-- Temporary branch protection probe. The first version deliberately fails.
assert(loadfile("GearSwapper.lua"))
local file = assert(io.open("GearSwapper.toc"))
local manifest = file:read("*a")
file:close()
assert(manifest:find("IntentionalFailure.lua", 1, true), "Branch protection probe: expected file absent")
