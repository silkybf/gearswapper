-- Loaded in a fresh Lua 5.1 environment for each scenario.
local function noop() end
scripts, timers, log = {}, {}, {}
local events = {}
C_EventUtils = {IsEventValid=function() return true end}
function fire(name)
    assert(events[name], "Unregistered event "..name)
    scripts.OnEvent(nil,name)
end
local ui = {SetPoint=noop, SetWidth=noop, SetSize=noop, SetHeight=noop}
ui.__index = ui
function ui:RegisterEvent(name) events[name]=true end
function ui:SetScript(key,fn)
    self[key]=fn
    if key=="OnEvent" then scripts[key]=fn end
end
function ui:SetText(text) self.text=text end
ui.OverrideText=ui.SetText
function ui:SetDefaultText(text) self.text=text end
function ui:SetChecked(value) self.checked=value end
function ui:GetChecked() return self.checked end
function ui:SetEnabled(value) self.enabled=value end
function ui:IsShown() return self.shown end
function ui:Show()
    self.shown=true
    if self.OnShow then self:OnShow() end
end
function ui:Click(key)
    assert(self.enabled~=false)
    if self.kind=="CheckButton" then self.checked=not self.checked end
    self:OnClick(key)
end
function ui:SetupMenu(generator) self.generate=generator end
function ui:Menu()
    local entries={}
    self:generate({CreateRadio=function(_,label,selected,select,data)
        entries[label]={selected=function() return selected(data) end, choose=function() select(data) end}
    end, CreateTitle=noop})
    return entries
end
function ui:CreateFontString() return setmetatable({},ui) end
function CreateFrame(kind,name)
    local frame=setmetatable({kind=kind,shown=true,Text=setmetatable({},ui)},ui)
    if name then getfenv(1)[name]=frame end
    return frame
end
ui.SetFrameLevel, ui.RegisterForClicks, ui.RegisterForDrag = noop, noop, noop
ui.SetHighlightTexture, ui.SetTexture, ui.ClearAllPoints = noop, noop, noop
ui.CreateTexture = ui.CreateFontString
function ui:SetShown(value)
    if value then self:Show() else
        self.shown=false
        if self.OnHide then self:OnHide() end
    end
end
Minimap = {
    GetWidth=function() return 140 end, GetHeight=function() return 140 end,
    GetCenter=function() return 100,100 end, GetEffectiveScale=function() return 2 end,
    GetFrameLevel=function() return 1 end,
}
function GetCursorPosition() return 200,300 end
Settings = {
    RegisterCanvasLayoutCategory=function(_, name) return {GetID=function() return name end} end,
    RegisterAddOnCategory=noop, OpenToCategory=function(id) openedCategory=id end,
}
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
    GetEquipmentSetIDs=function()
        local ids={}
        for id in pairs(outfits) do table.insert(ids,id) end
        return ids
    end,
    GetEquipmentSetID=function(name) return outfits[name] and name end,
    GetEquipmentSetInfo=function(id)
        if not outfits[id] then return end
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
