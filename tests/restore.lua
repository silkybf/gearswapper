-- This file also runs standalone from the repository root.
setfenv(1, setmetatable({}, {__index=_G}))
setfenv(assert(loadfile("tests/mock.lua")), getfenv(1))()
ride(true)
assert(db.restore[1]=="helm" and db.restore[2]==false)
unavailable = "shirt"
cmd("mount Other")
drain()
assert(uses==1 and db.restore[3]==nil and db.restore[4]==nil)
unavailable = nil
gear[4],bags[1] = "helm","shirt"
cmd("retry")
drain()
assert(uses==1 and db.restore[4]==nil and log[#log]:find("back to slot 1"))
gear[4] = "shirt"
bags = {"helm"}
cmd("retry")
drain()
assert(uses==2 and db.restore[3]==false and db.restore[4]=="shirt" and db.restore[5]==nil)
ride(false)
assert(not db.restore and gear[1]=="helm" and not gear[2] and not gear[3] and gear[4]=="shirt")

-- Rapid mount and dismount before the update timer fires.
mounted = true
fire("PLAYER_MOUNT_DISPLAY_CHANGED")
ride(false)
assert(uses==2 and not db.restore and gear[1]=="helm")

-- Combat delays restoration until the player is safe.
bags = {}
ride(true)
combat = true
ride(false)
assert(db.restore and gear[1]=="second")
combat = false
fire("PLAYER_REGEN_ENABLED")
drain()
assert(not db.restore and gear[1]=="helm" and not gear[2])

-- Reload with a pending restore and full bags. Retry after freeing space.
bags = {}
ride(true)
for i=1,20 do bags[i] = bags[i] or "filler" end
mounted = false
loadAddon()
cmd = SlashCmdList.GEARSWAPPER
fire("PLAYER_LOGIN")
drain()
assert(GearSwapperDB==db and db.restore and log[#log]:find("Free a regular bag slot"))
bags[19],bags[20] = nil,nil
cmd("retry")
drain()
assert(not db.restore and gear[1]=="helm" and not gear[2] and not gear[3] and gear[4]=="shirt")

local beforeMissing = uses
bags = {}
ride(true)
bags = {}
cmd("spec Tank")
drain()
cmd("cancel confirm")
assert(db.restore)
ride(false)
assert(db.restore and db.pendingSpec and log[#log]:find("slot 1%."))
cmd("cancel")
assert(db.restore and log[#log]:find("cancel confirm"))
combat = true
cmd("cancel confirm")
assert(db.restore)
combat = false
cmd("retry")
cmd("cancel confirm")
drain()
assert(not db.restore and not db.pendingSpec and gear[5]=="armor" and uses==beforeMissing+2)
assert(db.specs[1]=="Tank" and db.mount=="Other")
db.restore = "GS Return"
cmd("cancel confirm")
drain()
assert(not db.restore and uses==beforeMissing+2)
io.write("Restoration regression checks passed\n")
