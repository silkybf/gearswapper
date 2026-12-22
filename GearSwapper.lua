local frame = CreateFrame("Frame")
local sets = C_EquipmentSet
local db, timer
local function say(message)
    print("|cff66ccffGearSwapper|r " .. message)
end

local function equipped(id)
    local _, _, _, wearing = sets.GetEquipmentSetInfo(id)
    return wearing
end

local schedule

local function worn(slot)
    if not GetInventoryItemID("player", slot) then return false end
    return C_Item.GetItemGUID(ItemLocation:CreateFromEquipmentSlot(slot))
end

local function snapshot(id)
    local ignored = sets.GetIgnoredSlots and sets.GetIgnoredSlots(id) or {}
    local saved = {}
    for slot = 1, 19 do
        if not ignored[slot] then
            local guid = worn(slot)
            if guid == nil then
                say("Gear information unavailable. Use /gswap retry.")
                return
            end
            saved[slot] = guid -- false records an empty slot
        end
    end
    db.restore = saved
    return true
end

local function findItem(guid)
    for bag = 0, NUM_BAG_SLOTS do
        for pos = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, pos)
            if not info then
                if not guid and C_Container.GetContainerNumFreeSlots(bag) > 0 then
                    local _, family = C_Container.GetContainerNumFreeSlots(bag)
                    if family == 0 then return bag, pos end
                end
            elseif guid and not info.isLocked and
                C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag, pos)) == guid then
                return bag, pos
            end
        end
    end
end

-- Move one item per tick so the next lookup sees the updated bag contents.
local attempts = 0
local function restore()
    local pending
    for slot = 1, 19 do
        local guid = db.restore[slot]
        if guid ~= nil and worn(slot) ~= guid then
            pending = true
            if attempts >= 35 or GetCursorInfo() then break end
            local bag, pos = findItem(guid)
            local source
            if guid and not bag then
                for other = 1, 19 do
                    if worn(other) == guid then source = other break end
                end
            end
            if bag or source then
                attempts = attempts + 1
                if guid then
                    if source then PickupInventoryItem(source)
                    else C_Container.PickupContainerItem(bag, pos) end
                    if CursorHasItem() then EquipCursorItem(slot) end
                else
                    PickupInventoryItem(slot)
                    if CursorHasItem() then C_Container.PickupContainerItem(bag, pos) end
                end
                if CursorHasItem() then ClearCursor() end
                schedule()
                return
            end
        end
    end
    if not pending then
        db.restore = nil
        if db.pendingSpec then schedule() end
    elseif attempts < 35 and not GetCursorInfo() then
        attempts = attempts + 5
        schedule()
        return
    else
        say("Restore incomplete. Check bags, free space and cursor, then /gswap retry.")
    end
    attempts = 0
end
local function activeGroup()
    local api = C_SpecializationInfo
    return api and api.GetActiveSpecGroup and api.GetActiveSpecGroup()
end

local specAttempt = 0
local specInFlight = false
local function clearSpecAttempt()
    specAttempt = specAttempt + 1
    specInFlight = false
end

local function applySpec()
    local group = db.pendingSpec
    if not group or db.specFailed or group ~= activeGroup() then return end
    local name = db.specs[group]
    if not name then db.pendingSpec = nil clearSpecAttempt() return end
    local id = sets.GetEquipmentSetID(name)
    if not id then
        db.specFailed = true
        say("Missing set '" .. name .. "'. Use /gswap spec NAME or /gswap unspec.")
        return
    end
    if equipped(id) then db.pendingSpec = nil clearSpecAttempt() return end
    if specInFlight then return end
    specAttempt = specAttempt + 1
    local attempt = specAttempt
    specInFlight = true
    sets.UseEquipmentSet(id)
    C_Timer.After(1, function()
        if attempt ~= specAttempt then return end
        specInFlight = false
        if db.pendingSpec ~= group or db.specs[group] ~= name or activeGroup() ~= group then return end
        if equipped(id) then
            db.pendingSpec = nil
        elseif not InCombatLockdown() and not IsMounted() then
            db.specFailed = true
            say("Could not equip '" .. name .. "'. Check your bags and use /gswap retry.")
        end
    end)
end

local function swapsEnabled()
    local _, kind = IsInInstance()
    return db.enabled and (kind ~= "party" or db.dungeons)
end

local function noteGroup()
    local allowed = swapsEnabled()
    if not allowed then db.pendingSpec = nil clearSpecAttempt() end
    local group = activeGroup()
    if group and group ~= db.lastGroup then
        if db.lastGroup then
            db.pendingSpec = allowed and db.specs[group] and group or nil
            db.specFailed = nil
            clearSpecAttempt()
        end
        db.lastGroup = group
    end
end

local function update()
    timer = nil
    if not db then return end
    noteGroup()
    local allowed = swapsEnabled()
    -- Flight paths can report mounted. Resume pending work after landing.
    if UnitOnTaxi("player") or InCombatLockdown() or UnitIsDeadOrGhost("player") then return end
    local riding = allowed and IsMounted()
    if not riding and not db.restore and not db.pendingSpec then return end

    if not sets or not sets.UseEquipmentSet then
        say("Equipment Manager is unavailable.")
        return
    end
    if not riding and not db.restore then return applySpec() end
    if not riding and type(db.restore) == "table" then return restore() end
    -- Older versions may still have a pending return set name.
    attempts = 0
    local name = riding and db.mount or db.restore
    local id = sets.GetEquipmentSetID(name)
    if not id then
        say("Missing set '" .. name .. "'. Use /gswap list.")
        return
    end
    if equipped(id) then
        if not riding then
            db.restore = nil
            if db.pendingSpec then schedule() end
        end
        return
    end
    if riding and (name == "GS Return") then
        say("Choose a riding set other than GS Return.")
        return
    end
    if riding and not db.restore and not snapshot(id) then return end
    sets.UseEquipmentSet(id)
    C_Timer.After(1, function()
        if UnitOnTaxi("player") or InCombatLockdown() or riding ~= (swapsEnabled() and IsMounted()) then return end
        if not equipped(id) then
            say("Could not equip '" .. name .. "'. Check your bags and use /gswap retry.")
        elseif not riding and db.restore == name then
            db.restore = nil
            if db.pendingSpec then schedule() end
        end
    end)
end

schedule = function()
    if timer then timer:Cancel() end
    timer = C_Timer.NewTimer(0.2, update)
end

for _, event in ipairs({"ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE", "ACTIVE_COMBAT_CONFIG_CHANGED"}) do
    if C_EventUtils and C_EventUtils.IsEventValid(event) then frame:RegisterEvent(event) end
end
local function registerSettings()
    local panel = CreateFrame("Frame")
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("GearSwapper")

    local toggle = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    toggle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -16)
    toggle.Text:SetText("Enable gear swaps in dungeons")
    toggle:SetChecked(db.dungeons)
    toggle:SetScript("OnClick", function(self)
        db.dungeons = not not self:GetChecked()
        schedule()
    end)

    local hint = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", toggle, "BOTTOMLEFT", 4, -6)
    hint:SetText("Controls mount and spec swaps for this character in party dungeons. Raids are unaffected.")
    local category = Settings.RegisterCanvasLayoutCategory(panel, "GearSwapper")
    Settings.RegisterAddOnCategory(category)
end

frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
frame:RegisterEvent("PLAYER_CONTROL_GAINED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:RegisterEvent("PLAYER_ALIVE")
frame:RegisterEvent("PLAYER_UNGHOST")
frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        GearSwapperDB = GearSwapperDB or { enabled = true, mount = "Mount" }
        db = GearSwapperDB
        db.specs = db.specs or {}
        if db.dungeons == nil then db.dungeons = true end
        registerSettings()
        db.backupID = nil
        db.normal = nil -- Preserve any pending restore from version 1.0.
    end
    if db and db.specs and (event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "PLAYER_TALENT_UPDATE" or event == "ACTIVE_COMBAT_CONFIG_CHANGED") then
        noteGroup()
    end
    schedule()
end)

SLASH_GEARSWAPPER1 = "/gswap"
SlashCmdList.GEARSWAPPER = function(input)
    local cmd, name = input:match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd == "spec" or cmd == "unspec" then
        local group = activeGroup()
        if not group then say("Active talent group unavailable.") return end
        if cmd == "unspec" then
            db.specs[group] = nil
            db.pendingSpec = nil
            db.specFailed = nil
            clearSpecAttempt()
        elseif name ~= "" then
            local id = sets.GetEquipmentSetID(name)
            if not id or name == "GS Return" then
                say("Choose a saved set from /gswap list.")
                return
            end
            db.specs[group] = sets.GetEquipmentSetInfo(id)
            db.pendingSpec = swapsEnabled() and group or nil
            db.specFailed = nil
            clearSpecAttempt()
            schedule()
        end
        say("Talent group " .. group .. " = " .. (db.specs[group] or "Unassigned"))
        return
    elseif cmd == "list" then
        local names = {}
        for _, id in ipairs(sets.GetEquipmentSetIDs()) do
            if sets.GetEquipmentSetInfo(id) ~= "GS Return" then
                names[#names + 1] = sets.GetEquipmentSetInfo(id)
            end
        end
        say(#names > 0 and table.concat(names, ", ") or "No sets found. Save your riding gear in Equipment Manager.")
        return
    elseif cmd == "mount" and name ~= "" then
        local id = sets.GetEquipmentSetID(name)
        if not id or name == "GS Return" then
            say("Choose a saved riding set from /gswap list.")
            return
        end
        db.mount = sets.GetEquipmentSetInfo(id)
    elseif cmd == "on" or cmd == "off" then
        db.enabled = cmd == "on"
        if not db.enabled then
            db.pendingSpec = nil
            db.specFailed = nil
            clearSpecAttempt()
        end
    elseif cmd == "retry" then
        db.specFailed = nil
        clearSpecAttempt()
    else
        say("/gswap spec [NAME] to view or bind the current spec, /gswap unspec to clear")
        say("/gswap list, /gswap mount NAME, /gswap on, off or retry")
        say((db.enabled and "On" or "Off") .. " | Mount = " .. db.mount .. " | Return = Previous gear")
        return
    end
    say((db.enabled and "On" or "Off") .. " | Mount = " .. db.mount .. " | Return = Previous gear")
    schedule()
end
