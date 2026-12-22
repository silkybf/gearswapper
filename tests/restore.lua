-- Run from the repository root with lua5.1 tests/restore.lua
local function noop() end
local scripts, timers, log = {}, {}, {}
local ui = {RegisterEvent=noop, SetPoint=noop, SetText=noop, SetChecked=noop,
    SetScript=function(_, key, fn) scripts[key] = fn end}
function CreateFrame() return ui end
ui.Text, ui.CreateFontString = ui, CreateFrame
Settings = {RegisterCanvasLayoutCategory=noop, RegisterAddOnCategory=noop}
SlashCmdList = {}
local function enqueue(_, fn)
    local t = {run=fn, Cancel=function(self) self.run=noop end}
    table.insert(timers, t)
    return t
end
C_Timer = {NewTimer=enqueue, After=enqueue}
local function drain()
    for i=1,100 do
        if #timers == 0 then return end
        table.remove(timers, 1).run()
    end
    error("timer loop")
end
local mounted, combat, unavailable, cursor
function print(msg) table.insert(log, msg) end
function IsMounted() return mounted end
function InCombatLockdown() return combat end
UnitOnTaxi, UnitIsDeadOrGhost, IsInInstance = noop, noop, noop
C_SpecializationInfo = {GetActiveSpecGroup=function() return 1 end}
local gear, bags = {[1]="helm",[4]="shirt",[5]="chest"}, {}
local outfits = {
    Mount={[1]="ride",[2]="neck"},
    Other={[1]="second",[2]="chain",[3]="pads",[4]="uniform"},
    Tank={[5]="armor"}
}
local uses = 0
C_EquipmentSet = {
    GetEquipmentSetID=function(name) return name end,
    GetEquipmentSetInfo=function(id)
        for slot,item in pairs(outfits[id]) do
            if gear[slot] ~= item then return id,nil,nil,false end
        end
        return id,nil,nil,true
    end,
    GetIgnoredSlots=function(id)
        local ignored = {}
        for i=1,19 do ignored[i] = not outfits[id][i] end
        return ignored
    end,
    UseEquipmentSet=function(id)
        uses = uses + 1
        for slot,item in pairs(outfits[id]) do
            if gear[slot] then table.insert(bags, gear[slot]) end
            gear[slot] = item
        end
    end
}
NUM_BAG_SLOTS = 0
function GetInventoryItemID(_,slot) return gear[slot] end
ItemLocation = {
    CreateFromEquipmentSlot=function(_,slot) return gear[slot] end,
    CreateFromBagAndSlot=function(_,bag,pos) return bags[pos] end
}
C_Item = {GetItemGUID=function(item) if item ~= unavailable then return item end end}
C_Container = {
    GetContainerNumSlots=function() return 20 end,
    GetContainerNumFreeSlots=function()
        local free = 0
        for i=1,20 do if not bags[i] then free = free + 1 end end
        return free,0
    end,
    GetContainerItemInfo=function(_,pos) if bags[pos] then return {} end end,
    PickupContainerItem=function(_,pos) cursor,bags[pos] = bags[pos],cursor end
}
function GetCursorInfo() return cursor end
CursorHasItem = GetCursorInfo
function PickupInventoryItem(slot) cursor,gear[slot] = gear[slot],cursor end
function EquipCursorItem(slot)
    local old = gear[slot]
    gear[slot],cursor = cursor,nil
    if old then
        for i=1,20 do
            if not bags[i] then bags[i] = old break end
        end
    end
end
function ClearCursor() cursor=nil end

dofile("GearSwapper.lua")
local cmd = SlashCmdList.GEARSWAPPER
local function ride(state)
    mounted = state
    scripts.OnEvent(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
    drain()
end
scripts.OnEvent(nil,"PLAYER_LOGIN")
drain()
local db = GearSwapperDB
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
scripts.OnEvent(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
ride(false)
assert(uses==2 and not db.restore and gear[1]=="helm")

-- Combat delays restoration until the player is safe.
bags = {}
ride(true)
combat = true
ride(false)
assert(db.restore and gear[1]=="second")
combat = false
scripts.OnEvent(nil,"PLAYER_REGEN_ENABLED")
drain()
assert(not db.restore and gear[1]=="helm" and not gear[2])

-- Reload with a pending restore and full bags. Retry after freeing space.
bags = {}
ride(true)
for i=1,20 do bags[i] = bags[i] or "filler" end
mounted = false
dofile("GearSwapper.lua")
cmd = SlashCmdList.GEARSWAPPER
scripts.OnEvent(nil,"PLAYER_LOGIN")
drain()
assert(GearSwapperDB==db and db.restore and log[#log]:find("Free a regular bag slot"))
bags[19],bags[20] = nil,nil
cmd("retry")
drain()
assert(not db.restore and not gear[2] and not gear[3] and gear[4]=="shirt")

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
