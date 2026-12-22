-- Loaded in a fresh Lua 5.1 environment for each scenario.
local function noop() end
scripts, timers, log = {}, {}, {}
local events = {}
C_EventUtils = {IsEventValid=function() return true end}
function fire(name)
    assert(events[name], "Unregistered event "..name)
    scripts.OnEvent(nil,name)
end
local ui = {RegisterEvent=function(_, name) events[name]=true end, SetPoint=noop, SetText=noop, SetChecked=noop,
    SetScript=function(_, key, fn) scripts[key] = fn end}
function CreateFrame() return ui end
ui.Text, ui.CreateFontString = ui, CreateFrame
Settings = {RegisterCanvasLayoutCategory=noop, RegisterAddOnCategory=noop}
SlashCmdList = {}
local now = 0
local function enqueue(delay, fn)
    local t = {at=now+delay, run=fn, Cancel=function(self) self.run=noop end}
    local i = #timers + 1
    while i > 1 and timers[i-1].at > t.at do i = i-1 end
    table.insert(timers, i, t)
    return t
end
C_Timer = {NewTimer=enqueue, After=enqueue}
function drain(seconds)
    local limit = seconds and now+seconds
    for i=1,100 do
        if #timers == 0 or (limit and timers[1].at > limit) then
            now = limit or now
            return
        end
        now = timers[1].at
        table.remove(timers, 1).run()
    end
    error("timer loop")
end
local cursor
function print(msg) table.insert(log, msg) end
function IsMounted() return mounted end
function InCombatLockdown() return combat end
function UnitOnTaxi() return taxi end
function UnitIsDeadOrGhost() return dead end
function IsInInstance() return instance ~= nil, instance end
group = 1
C_SpecializationInfo = {GetActiveSpecGroup=function() return group end}
gear, bags = {[1]="helm",[4]="shirt",[5]="chest"}, {}
outfits = {
    Mount={[1]="ride",[2]="neck"},
    Other={[1]="second",[2]="chain",[3]="pads",[4]="uniform"},
    Tank={[5]="armor"}
}
uses = 0
C_EquipmentSet = {
    GetEquipmentSetID=function(name) return outfits[name] and name end,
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
        if fail then return end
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

function loadAddon()
    setfenv(assert(loadfile("GearSwapper.lua")), getfenv(1))()
end
loadAddon()
cmd = SlashCmdList.GEARSWAPPER
function ride(state)
    mounted = state
    fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    drain()
end
fire("PLAYER_LOGIN")
drain()
db = GearSwapperDB
