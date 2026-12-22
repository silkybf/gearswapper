-- Run with Lua 5.1 from the repository root.
local passed = 0
local function test(name, scenario, saved)
    local env = setmetatable({GearSwapperDB=saved}, {__index=_G})
    io.write(name, " ... ")
    setfenv(assert(loadfile("tests/mock.lua")), env)()
    setfenv(scenario, env)()
    io.write("ok\n")
    passed = passed + 1
end

dofile("tests/restore.lua")

test("First login and invalid bindings", function()
    assert(db.enabled and db.dungeons and db.mount=="Mount")
    cmd("spec Unknown")
    cmd("mount Unknown")
    drain()
    assert(not db.specs[1] and db.mount=="Mount" and uses==0)
end)

test("Mount defers talent swap until the previous gear returns", function()
    outfits.Tank[1] = "tank helm"
    db.specs[2] = "Tank"
    ride(true)
    group = 2
    fire("ACTIVE_TALENT_GROUP_CHANGED")
    drain()
    assert(db.pendingSpec==2 and gear[1]=="ride" and uses==1)
    local equip = C_EquipmentSet.UseEquipmentSet
    C_EquipmentSet.UseEquipmentSet = function(id)
        assert(id=="Tank" and gear[1]=="helm" and not gear[2] and not db.restore)
        equip(id)
    end
    ride(false)
    assert(not gear[2] and gear[1]=="tank helm" and not db.restore and not db.pendingSpec and uses==2)
end)

test("Disabled dungeon change is recorded before leaving", function()
    db.dungeons, db.specs[2] = false, "Tank"
    instance, group = "party", 2
    fire("PLAYER_TALENT_UPDATE")
    instance = nil
    fire("PLAYER_ENTERING_WORLD")
    drain()
    assert(db.lastGroup==2 and not db.pendingSpec and uses==0)
    instance = "raid"
    ride(true)
    assert(uses==1 and gear[1]=="ride")
end)

test("Entering a disabled dungeon still restores riding gear", function()
    db.dungeons = false
    ride(true)
    instance = "party"
    fire("PLAYER_ENTERING_WORLD")
    drain()
    assert(not db.restore and gear[1]=="helm" and uses==1)
end)

test("Failed swap waits for explicit retry", function()
    fail = true
    cmd("spec Tank")
    drain()
    assert(db.specFailed and uses==1)
    fail = false
    fire("PLAYER_REGEN_ENABLED")
    drain()
    assert(uses==1 and db.pendingSpec==1)
    cmd("retry")
    drain()
    assert(uses==2 and gear[5]=="armor" and not db.specFailed and not db.pendingSpec)
end)

test("No overlapping attempts or stale failure after rebinding", function()
    fail = true
    cmd("spec Tank")
    drain(0.3)
    fire("PLAYER_TALENT_UPDATE")
    drain(0.3)
    assert(uses==1)
    cmd("spec Other")
    drain(0.7)
    assert(uses==2 and not db.specFailed and db.pendingSpec==1 and #log==2)
    gear[1],gear[2],gear[3],gear[4] = "second","chain","pads","uniform"
    drain()
    assert(not db.pendingSpec and not db.specFailed and uses==2)
end)

test("Missing set recovers after manual equip", function()
    db.specs[2], group = "Gone", 2
    fire("ACTIVE_COMBAT_CONFIG_CHANGED")
    drain()
    assert(db.specFailed and #log==1)
    fire("PLAYER_ENTERING_WORLD")
    drain()
    assert(#log==1)
    outfits.Gone = {[1]="helm"}
    fire("PLAYER_TALENT_UPDATE")
    drain()
    assert(not db.pendingSpec and not db.specFailed and uses==0)
end)

test("Flight path and death delay pending work", function()
    taxi = true
    ride(true)
    assert(not db.restore and uses==0)
    cmd("spec Tank")
    drain()
    taxi, mounted, dead = false, false, true
    fire("PLAYER_CONTROL_GAINED")
    drain()
    assert(uses==0 and db.pendingSpec==1)
    dead = false
    fire("PLAYER_ALIVE")
    drain()
    assert(uses==1 and gear[5]=="armor" and not db.pendingSpec)
end)

test("Identical item IDs restore by individual GUID", function()
    function GetInventoryItemID(_,slot) return gear[slot] and 42 end
    gear[11], gear[12] = "ring A","ring B"
    outfits.Mount = {[11]="ride A",[12]="ride B"}
    ride(true)
    bags = {"ring B","ring A"}
    ride(false)
    assert(gear[11]=="ring A" and gear[12]=="ring B" and not db.restore)
end)

test("Old character settings and named return set", function()
    assert(db.specs and db.dungeons and db.mount=="Other")
    assert(not db.restore and gear[5]=="armor" and uses==1)
end, {enabled=true, mount="Other", restore="Tank"})

test("Saved GUIDs and empty slots survive login", function()
    assert(not db.dungeons and db.restore[1]=="lost" and db.restore[4]==false)
    assert(not gear[4])
    bags[2] = "lost"
    cmd("retry")
    drain()
    assert(not db.restore and gear[1]=="lost" and not gear[4])
end, {enabled=true, mount="Mount", dungeons=false, restore={[1]="lost",[4]=false}})

test("Settings preserve existing choices and initialize new switches", function()
    GearSwapperPanel:Show()
    assert(not GearSwapperToggle_enabled:GetChecked() and not GearSwapperToggle_dungeons:GetChecked())
    assert(GearSwapperToggle_mountEnabled:GetChecked() and GearSwapperToggle_specEnabled:GetChecked())
    assert(GearSwapperToggle_raids:GetChecked() and db.mount=="Other" and db.specs[2]=="Tank")
    cmd("on")
    drain()
    assert(GearSwapperToggle_enabled:GetChecked())
    GearSwapperToggle_enabled:Click()
    ride(true)
    assert(not db.enabled and uses==0)
end, {enabled=false, dungeons=false, mount="Other", specs={[2]="Tank"}})

test("Dropdown choices track slash commands, spaces and removed sets", function()
    outfits["Fast Ride"] = outfits.Other
    GearSwapperPanel:Show()
    GearSwapperSet_mount:Menu()["Fast Ride"].choose()
    assert(db.mount=="Fast Ride")
    outfits["Fast Ride"]=nil
    fire("EQUIPMENT_SETS_CHANGED")
    assert(GearSwapperSet_mount.text == "Missing: Fast Ride")
    assert(not GearSwapperSet_mount:Menu()["Fast Ride"] and db.mount=="Fast Ride")
    cmd("mount Other")
    drain()
    assert(GearSwapperSet_mount:Menu().Other.selected())
    cmd("spec Tank")
    drain()
    assert(GearSwapperSet_1:Menu().Tank.selected() and not GearSwapperRetry.enabled)
    cmd("unspec")
    assert(not GearSwapperSet_1:Menu().Tank.selected())
end)

test("Inactive group assignment waits and disabled changes stay skipped", function()
    GearSwapperPanel:Show()
    GearSwapperSet_2:Menu().Tank.choose()
    drain()
    assert(uses==0 and db.specs[2]=="Tank")
    GearSwapperToggle_specEnabled:Click()
    group=2
    fire("ACTIVE_TALENT_GROUP_CHANGED")
    drain()
    GearSwapperToggle_specEnabled:Click()
    drain()
    assert(uses==0 and not db.pendingSpec)
    group=1
    fire("PLAYER_TALENT_UPDATE")
    drain()
    group=2
    fire("PLAYER_TALENT_UPDATE")
    drain()
    assert(uses==1 and gear[5]=="armor")
end)

test("Retry waits for a spec attempt to finish", function()
    GearSwapperPanel:Show()
    fail=true
    GearSwapperSet_1:Menu().Tank.choose()
    drain(0.3)
    assert(uses==1 and not GearSwapperRetry.enabled)
    cmd("retry")
    drain()
    assert(uses==1 and GearSwapperRetry.enabled)
    fail=false
    GearSwapperRetry:Click()
    drain()
    assert(uses==2 and not GearSwapperRetry.enabled and not db.pendingSpec)
end)

test("Disabled riding leaves spec changes queued until dismount", function()
    ride(true)
    group=2
    fire("ACTIVE_TALENT_GROUP_CHANGED")
    drain()
    assert(uses==0 and db.pendingSpec==2)
    ride(false)
    assert(uses==1 and gear[5]=="armor" and not db.pendingSpec)
end, {mountEnabled=false, specs={[2]="Tank"}})

test("Raid and dungeon switches are independent", function()
    GearSwapperPanel:Show()
    GearSwapperToggle_raids:Click()
    instance="raid"
    ride(true)
    db.specs[2],group="Tank",2
    fire("PLAYER_TALENT_UPDATE")
    ride(false)
    assert(not db.raids and db.dungeons and uses==0 and not db.pendingSpec)
    instance="party"
    ride(true)
    assert(uses==1 and gear[1]=="ride")
    GearSwapperToggle_dungeons:Click()
    drain()
    assert(not db.dungeons and gear[1]=="helm" and not db.restore)
end)

test("Disabling riding swaps retains recovery through the retry button", function()
    GearSwapperPanel:Show()
    ride(true)
    bags={}
    GearSwapperToggle_mountEnabled:Click()
    ride(false)
    assert(db.restore[1]=="helm" and not db.mountEnabled)
    bags[2]="helm"
    GearSwapperRetry:Click()
    drain()
    assert(gear[1]=="helm" and not db.restore)
    ride(true)
    assert(uses==1)
end)

test("Optional minimap shortcut opens settings, toggles swaps and stops dragging", function()
    local button = GearSwapperMinimap
    assert(not db.minimap and not button:IsShown())
    GearSwapperPanel:Show()
    GearSwapperToggle_minimap:Click()
    assert(db.minimap and button:IsShown())
    button:Click("LeftButton")
    assert(openedCategory=="GearSwapper" and db.enabled)
    button:Click("RightButton")
    ride(true)
    assert(not db.enabled and not GearSwapperToggle_enabled:GetChecked() and uses==0)
    button:OnDragStart()
    button:OnUpdate()
    button:OnDragStop()
    assert(not button.OnUpdate and math.abs(db.minimapAngle - math.pi/2)<0.001)
    button:OnDragStart()
    GearSwapperToggle_minimap:Click()
    assert(not button.OnUpdate and not button:IsShown() and not db.minimap)
end)

test("Notifications report completed swaps only", function()
    ride(true)
    ride(false)
    assert(#log==0)
    GearSwapperToggle_notifications:Click()
    ride(true)
    assert(#log==1 and log[1]:find("Mount"))
    ride(false)
    assert(#log==2 and log[2]:find("restored"))
    db.specs[2],group="Tank",2
    fire("PLAYER_TALENT_UPDATE")
    drain()
    assert(#log==3 and log[3]:find("Tank"))
    ride(true)
    ride(false)
    assert(#log==5)
end)

test("Fishing saves both weapons before a pole displaces the offhand", function()
    gear[16],gear[17]="sword","shield"
    outfits["Lake Gear"]={[16]="pole"}
    cmd("fish Lake Gear")
    drain()
    assert(db.restore[17]=="shield" and gear[16]=="pole")
    bags[2],gear[17]=gear[17],nil
    combat=true
    cmd("stop")
    drain()
    assert(db.restore)
    combat=false
    fire("PLAYER_REGEN_ENABLED")
    drain()
    assert(gear[16]=="sword" and gear[17]=="shield" and not db.restore)
    cmd("fish")
    drain()
    ride(true)
    ride(false)
    assert(gear[16]=="sword" and gear[1]=="helm" and not db.restore)
end)

test("Crafting only swaps for the assigned personal profession", function()
    local linked=false
    C_TradeSkillUI={GetBaseProfessionInfo=function() return {professionID=7} end,
        IsTradeSkillLinked=function() return linked end}
    fire("TRADE_SKILL_SHOW")
    cmd("profession Tank")
    drain()
    assert(gear[5]=="armor")
    fire("TRADE_SKILL_CLOSE")
    drain()
    assert(gear[5]=="chest")
    linked=true
    fire("TRADE_SKILL_SHOW")
    drain()
    assert(uses==1)
    linked=false
    fire("TRADE_SKILL_UPDATE")
    drain()
    assert(uses==2)
    cmd("unprofession")
    drain()
    assert(not db.restore and gear[5]=="chest")
end)

test("Instance sets restore across mounts, exits and disabled visits", function()
    local map=12
    GetInstanceInfo=function() return "Vault",nil,nil,nil,nil,nil,nil,map end
    instance="party"
    cmd("instance Tank")
    drain()
    assert(gear[5]=="armor")
    ride(true)
    assert(gear[1]=="ride")
    ride(false)
    assert(gear[5]=="armor" and gear[1]=="helm")
    map=13
    fire("ZONE_CHANGED_NEW_AREA")
    drain()
    assert(gear[5]=="chest" and not db.restore)
    GearSwapperToggle_dungeons:Click()
    map=12
    fire("PLAYER_ENTERING_WORLD")
    drain()
    assert(gear[5]=="chest")
    GearSwapperToggle_dungeons:Click()
    drain()
    assert(gear[5]=="armor")
    cmd("uninstance")
    drain()
    assert(gear[5]=="chest" and not db.restore)
end)

test("Raid outfit yields to assigned spec until next visit", function()
    GetInstanceInfo=function() return "Raid",nil,nil,nil,nil,nil,nil,22 end
    instance="raid"
    cmd("instance Tank")
    drain()
    db.specs[2],group="Other",2
    fire("PLAYER_TALENT_UPDATE")
    drain()
    assert(gear[1]=="second" and gear[5]=="chest" and not db.restore)
    fire("PLAYER_ENTERING_WORLD")
    drain()
    assert(gear[5]=="chest")
    instance=nil
    fire("PLAYER_ENTERING_WORLD")
    drain()
    instance="raid"
    fire("PLAYER_ENTERING_WORLD")
    drain()
    assert(gear[5]=="armor")
    combat=true
    instance=nil
    fire("PLAYER_ENTERING_WORLD")
    drain()
    assert(db.restore)
    combat=false
    fire("PLAYER_REGEN_ENABLED")
    drain()
    assert(not db.restore and gear[5]=="chest")
end)

test("Disabled riding and ignored weapons leave raid gear alone", function()
    GetInstanceInfo=function() return "Raid",nil,nil,nil,nil,nil,nil,44 end
    instance="raid"
    gear[16]="axe"
    GearSwapperToggle_mountEnabled:Click()
    cmd("instance Tank")
    drain()
    assert(gear[5]=="armor" and not db.restore[16])
    gear[16]="sword"
    ride(true)
    assert(gear[5]=="armor" and uses==1)
    ride(false)
    cmd("uninstance")
    drain()
    assert(gear[16]=="sword" and gear[5]=="chest" and uses==1)
end)

test("Repeated crafting updates do not delay or repeat failed swaps", function()
    C_TradeSkillUI={GetBaseProfessionInfo=function() return {professionID=7} end}
    db.activities["trade:7"]="Missing"
    fire("TRADE_SKILL_SHOW")
    for i=1,10 do fire("TRADE_SKILL_UPDATE") drain(0.1) end
    assert(#log==1)
    C_TradeSkillUI.GetBaseProfessionInfo=function() error("Unavailable") end
    fire("TRADE_SKILL_UPDATE")
    drain()
    assert(#log==1)
end)

io.write(passed, " isolated scenarios and the restoration suite passed\n")
