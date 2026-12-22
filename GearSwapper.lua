local frame = CreateFrame("Frame")
local sets = C_EquipmentSet
local db, timer
local function say(message)
    print("|cff66ccffGearSwapper|r " .. message)
end

local function notify(message)
    if db.notifications then say(message) end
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

local function snapshot(id, context)
    local ignored = sets.GetIgnoredSlots and sets.GetIgnoredSlots(id) or {}
    -- Extend the original snapshot atomically when a new set uses more slots.
    local saved, owners = {}, {}
    for slot, guid in pairs(db.restore or {}) do
        saved[slot] = guid
        if guid then owners[guid] = slot end
    end
    for slot = 1, 19 do
        -- A two-handed pole can displace an ignored off-hand item.
        local weapon = context ~= "mount" and slot == 17 and not ignored[16]
        if (weapon or not ignored[slot]) and saved[slot] == nil then
            local guid = worn(slot)
            if guid == nil then
                say("Gear information unavailable. Use /gswap retry.")
                return
            end
            if guid and owners[guid] then
                say("Move the item in slot " .. slot .. " back to slot " .. owners[guid] .. " and use /gswap retry.")
                return
            end
            if guid then owners[guid] = slot end
            saved[slot] = guid -- false records an empty slot
        end
    end
    db.restore, db.context = saved, context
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
            pending = pending or slot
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
        db.restore, db.context = nil, nil
        notify("Previous gear restored.")
        schedule()
    elseif attempts < 35 and not GetCursorInfo() then
        attempts = attempts + 5
        schedule()
        return
    else
        local reason = GetCursorInfo() and "Clear your cursor."
            or (db.restore[pending] and "Check bags for the original item." or "Free a regular bag slot.")
        say("Restore incomplete at slot " .. pending .. ". " .. reason .. " Use /gswap retry or /gswap cancel.")
    end
    attempts = 0
end
local function activeGroup()
    local api = C_SpecializationInfo
    return api and api.GetActiveSpecGroup and api.GetActiveSpecGroup()
end

local function swapsEnabled()
    local _, kind = IsInInstance()
    return db.enabled and (kind ~= "party" or db.dungeons) and (kind ~= "raid" or db.raids)
end

local fishing, tradeOpen, tradeKey
local function professionKey()
    local api = C_TradeSkillUI
    if not tradeOpen or not api or not api.GetBaseProfessionInfo then return end
    if api.IsTradeSkillLinked and api.IsTradeSkillLinked() then return end
    local ok, info = pcall(api.GetBaseProfessionInfo)
    if not ok then return end
    local id = info and (info.professionID or info.parentProfessionID or info.skillLineID)
    if id and id > 0 then return "trade:" .. id end
end

local function instanceKey()
    local _, kind = IsInInstance()
    if (kind ~= "party" and kind ~= "raid") or not GetInstanceInfo then return end
    local id = select(8, GetInstanceInfo())
    if id and id > 0 then return "instance:" .. id end
end

local function noteInstance()
    local key = instanceKey()
    if key ~= db.lastInstance then
        db.lastInstance = key
        db.skipInstance = nil
    end
end

local function temporarySet()
    if not swapsEnabled() then return end
    if IsMounted() and db.mountEnabled then return "mount", db.mount end
    if fishing then return "fish", db.activities.fish end
    local key = tradeKey
    if key and db.activities[key] then return key, db.activities[key] end
    key = instanceKey()
    if key and not db.skipInstance and db.activities[key] then return key, db.activities[key] end
end

local specAttempt = 0
local specInFlight = false
local function clearSpecAttempt()
    specAttempt = specAttempt + 1
    specInFlight = false
end

local function resetSpec(group)
    db.pendingSpec = group
    db.specFailed = nil
    clearSpecAttempt()
end

local function busy()
    return UnitOnTaxi("player") or InCombatLockdown() or UnitIsDeadOrGhost("player")
end

local refresh = function() end
local function applySpec()
    local group = db.pendingSpec
    if not group or group ~= activeGroup() then return end
    local name = db.specs[group]
    if not name then resetSpec(nil) return end
    local id = sets.GetEquipmentSetID(name)
    if not id then
        if not db.specFailed then
            db.specFailed = true
            clearSpecAttempt()
            say("Missing set '" .. name .. "'. Use /gswap spec NAME, /gswap unspec or /gswap retry.")
        end
        return
    end
    if equipped(id) then resetSpec(nil) return end
    if db.specFailed or specInFlight then return end
    specAttempt = specAttempt + 1
    local attempt = specAttempt
    specInFlight = true
    sets.UseEquipmentSet(id)
    C_Timer.After(1, function()
        if attempt ~= specAttempt then return end
        specInFlight = false
        if db.pendingSpec ~= group or db.specs[group] ~= name or activeGroup() ~= group then
            refresh()
            return
        end
        if equipped(id) then
            resetSpec(nil)
            notify("Equipped " .. name .. ".")
        elseif not busy() and not IsMounted() and not db.restore and swapsEnabled() then
            db.specFailed = true
            say("Could not equip '" .. name .. "'. Check your bags and use /gswap retry.")
        end
        refresh()
    end)
end

local function noteGroup()
    local allowed = swapsEnabled() and db.specEnabled
    if not allowed and not db.specFailed then resetSpec(nil) end
    local group = activeGroup()
    if group and group ~= db.lastGroup then
        if db.lastGroup then
            resetSpec(allowed and db.specs[group] and group or nil)
        end
        db.lastGroup = group
    end
end

local function update()
    timer = nil
    if not db then return end
    noteInstance()
    noteGroup()
    if db.pendingSpec and db.lastInstance and swapsEnabled() and db.specEnabled then
        db.skipInstance = true
    end
    -- Flight paths can report mounted. Resume pending work after landing.
    if busy() then return end
    local context, name = temporarySet()
    if not context and not db.restore and not db.pendingSpec then return end
    if not sets or not sets.UseEquipmentSet then
        say("Equipment Manager is unavailable.")
        return
    end
    if not context and not db.restore then
        if swapsEnabled() and db.specEnabled and not IsMounted() then applySpec() end
        return
    end
    -- Finish one temporary outfit before saving a different activity.
    clearSpecAttempt()
    if type(db.restore) == "table" and context ~= (db.context or "mount") then
        return restore()
    end
    if type(db.restore) == "string" then
        if context == "mount" then return end
        context, name = nil, db.restore
    end
    attempts = 0
    local id = sets.GetEquipmentSetID(name)
    if not id then
        say("Missing set '" .. name .. "'." .. (context and " Use /gswap list." or " Use /gswap retry or /gswap cancel."))
        return
    end
    if equipped(id) then
        if not context then
            db.restore = nil
            schedule()
        end
        return
    end
    if context and (name == "GS Return") then
        say("Choose a riding set other than GS Return.")
        return
    end
    if context and not snapshot(id, context) then return end
    local restoreTarget = db.restore
    sets.UseEquipmentSet(id)
    C_Timer.After(1, function()
        if db.restore ~= restoreTarget then return end
        local current, target = temporarySet()
        if busy() or (context and (context ~= current or name ~= target)) then return end
        if not equipped(id) then
            say("Could not equip '" .. name .. "'. Check your bags and use /gswap retry.")
        elseif context then
            notify("Equipped " .. name .. ".")
        elseif db.restore == name then
            notify("Previous gear restored.")
            db.restore = nil
            refresh()
            schedule()
        end
    end)
end

schedule = function()
    if timer then timer:Cancel() end
    timer = C_Timer.NewTimer(0.2, function() update() refresh() end)
end

for _, event in ipairs({"ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE", "ACTIVE_COMBAT_CONFIG_CHANGED"}) do
    if C_EventUtils and C_EventUtils.IsEventValid(event) then frame:RegisterEvent(event) end
end
local function setOption(key, value)
    db[key] = value
    if not swapsEnabled() then fishing = nil end
    if not swapsEnabled() or not db.specEnabled then resetSpec(nil) end
    refresh()
    schedule()
end

local function availableSets()
    local names = {}
    for _, id in ipairs(sets.GetEquipmentSetIDs()) do
        local name = sets.GetEquipmentSetInfo(id)
        if name and name ~= "GS Return" then names[#names + 1] = name end
    end
    table.sort(names)
    return names
end

local function assign(key, name)
    if name then
        local id = sets.GetEquipmentSetID(name)
        name = id and sets.GetEquipmentSetInfo(id)
        if not name or name == "GS Return" then
            say("Choose a saved set from /gswap list.")
            refresh()
            return false
        end
    end
    if type(key) == "string" and key ~= "mount" then
        db.activities[key] = name
        schedule()
    elseif key == "mount" then
        db.mount = name
        schedule()
    else
        db.specs[key] = name
        if key == activeGroup() then
            resetSpec(name and swapsEnabled() and db.specEnabled and key or nil)
            schedule()
        end
    end
    refresh()
    return true
end

local function retry()
    if specInFlight then return end
    attempts = 0
    resetSpec(db.pendingSpec)
    schedule()
end

local function createMinimapButton(category)
    if not Minimap then return end
    local button = CreateFrame("Button", "GearSwapperMinimap", Minimap)
    button:SetSize(32, 32)
    button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Icons\\INV_Chest_Plate04")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER")
    local rim = button:CreateTexture(nil, "OVERLAY")
    rim:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    rim:SetSize(54, 54)
    rim:SetPoint("TOPLEFT")

    local function position()
        local angle = tonumber(db.minimapAngle) or -2.3
        button:ClearAllPoints()
        button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * (Minimap:GetWidth()/2 + 4),
            math.sin(angle) * (Minimap:GetHeight()/2 + 4))
    end
    local function drag()
        local x, y = Minimap:GetCenter()
        if not x then return end
        local cx, cy = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        db.minimapAngle = math.atan2(cy/scale - y, cx/scale - x)
        position()
    end
    local function stop(self)
        self:SetScript("OnUpdate", nil)
    end
    button:SetScript("OnShow", position)
    button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", drag) end)
    button:SetScript("OnDragStop", stop)
    button:SetScript("OnHide", stop)
    button:SetScript("OnClick", function(_, key)
        if key == "RightButton" then
            setOption("enabled", not db.enabled)
            say(db.enabled and "Enabled." or "Disabled.")
        elseif Settings.OpenToCategory and category then
            Settings.OpenToCategory(category:GetID())
        end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(db.enabled and "GearSwapper (on)" or "GearSwapper (off)")
        GameTooltip:AddLine("Left-click for settings. Right-click to toggle. Drag to move.", 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    position()
    return button
end


local function registerSettings()
    local panel = CreateFrame("Frame", "GearSwapperPanel")
    local checks, menus = {}, {}
    local function label(text, x, y, font)
        local line = panel:CreateFontString(nil, "ARTWORK", font or "GameFontHighlight")
        line:SetPoint("TOPLEFT", x, -y)
        line:SetText(text)
        return line
    end
    local function check(key, text, x, y)
        local button = CreateFrame("CheckButton", "GearSwapperToggle_" .. key, panel, "UICheckButtonTemplate")
        button:SetPoint("TOPLEFT", x, -y)
        button.Text:SetText(text)
        button:SetScript("OnClick", function(self) setOption(key, not not self:GetChecked()) end)
        checks[key] = button
    end
    local function selected(key)
        if key == "mount" then return db.mount end
        return db.specs[key]
    end
    local function selector(key, text, y)
        label(text, 24, y + 7)
        local menu = CreateFrame("DropdownButton", "GearSwapperSet_" .. key, panel, "WowStyle1DropdownTemplate")
        menu:SetPoint("TOPLEFT", 190, -y)
        menu:SetWidth(220)
        menu:SetupMenu(function(_, root)
            local function choice(name)
                root:CreateRadio(name == "Unassigned" and "Unassigned (set)" or name or "Unassigned", function() return selected(key) == name end,
                    function() assign(key, name) end)
            end
            if key ~= "mount" then choice(nil) end
            for _, name in ipairs(availableSets()) do choice(name) end
        end)
        menus[key] = menu
    end

    label("GearSwapper", 20, 16, "GameFontNormalLarge")
    check("enabled", "Enable GearSwapper", 16, 44)
    check("mountEnabled", "Swap gear when mounting", 16, 86)
    selector("mount", "Riding set", 122)
    check("specEnabled", "Swap gear when changing talent groups", 16, 166)
    selector(1, "Primary spec", 202)
    selector(2, "Secondary spec", 238)
    label("Choose sets saved in Equipment Manager. Active assignments apply when safe.", 24, 276, "GameFontHighlightSmall")
    label("Allow swaps in", 20, 313, "GameFontNormal")
    check("dungeons", "Dungeons", 16, 334)
    check("raids", "Raids", 190, 334)
    local status = label("", 20, 392)
    local button = CreateFrame("Button", "GearSwapperRetry", panel, "UIPanelButtonTemplate")
    button:SetPoint("TOPLEFT", 290, -384)
    button:SetSize(120, 24)
    button:SetText("Retry")
    button:SetScript("OnClick", retry)

    check("notifications", "Chat notifications", 16, 426)
    check("minimap", "Minimap button", 190, 426)
    local minimap
    refresh = function()
        if minimap then minimap:SetShown(db.minimap) end
        if not panel:IsShown() then return end
        for key, control in pairs(checks) do control:SetChecked(db[key]) end
        for key, menu in pairs(menus) do
            local name = selected(key)
            if name and not sets.GetEquipmentSetID(name) then name = "Missing: " .. name end
            menu:OverrideText(name or "Unassigned")
        end
        status:SetText(db.restore and "Previous gear pending restoration" or
            (db.pendingSpec and "Spec swap pending" or "No pending swaps"))
        button:SetEnabled(not specInFlight and (db.restore ~= nil or db.pendingSpec ~= nil))
    end
    panel:SetScript("OnShow", refresh)
    local category = Settings.RegisterCanvasLayoutCategory(panel, "GearSwapper")
    Settings.RegisterAddOnCategory(category)
    minimap = createMinimapButton(category)
    refresh()
end

for _, event in ipairs({"TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "TRADE_SKILL_UPDATE"}) do
    if C_EventUtils and C_EventUtils.IsEventValid(event) then frame:RegisterEvent(event) end
end
frame:RegisterEvent("EQUIPMENT_SETS_CHANGED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
frame:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
frame:RegisterEvent("PLAYER_CONTROL_GAINED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:RegisterEvent("PLAYER_ALIVE")
frame:RegisterEvent("PLAYER_UNGHOST")
frame:SetScript("OnEvent", function(_, event)
    if event == "TRADE_SKILL_CLOSE" then
        tradeOpen, tradeKey = nil, nil
    elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_UPDATE" then
        if event == "TRADE_SKILL_SHOW" then tradeOpen = true end
        local key = professionKey()
        if key == tradeKey then return end
        tradeKey = key
    end
    if event == "PLAYER_ENTERING_WORLD" or (event == "PLAYER_MOUNT_DISPLAY_CHANGED" and IsMounted()) then
        fishing, tradeOpen, tradeKey = nil, nil, nil
    end
    if event == "EQUIPMENT_SETS_CHANGED" then refresh() return end
    if event == "PLAYER_LOGIN" then
        GearSwapperDB = GearSwapperDB or { enabled = true, mount = "Mount" }
        db = GearSwapperDB
        db.specs = db.specs or {}
        db.activities = db.activities or {}
        db.mount = db.mount or "Mount"
        for _, key in ipairs({"enabled", "mountEnabled", "specEnabled", "dungeons", "raids"}) do
            if db[key] == nil then db[key] = true end
        end
        if db.notifications == nil then db.notifications = false end
        if db.minimap == nil then db.minimap = false end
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
    if cmd == "fish" then
        if name ~= "" and not assign("fish", name) then return end
        if not db.activities.fish then say("Choose a fishing set with /gswap fish NAME.") return end
        if not swapsEnabled() or IsMounted() then say("Enable swaps and dismount before fishing.") return end
        fishing = true
        schedule()
        return
    elseif cmd == "stop" then
        fishing = nil
        schedule()
        return
    elseif cmd == "instance" or cmd == "uninstance" then
        noteInstance()
        local key = db.lastInstance
        if not key then say("Enter a dungeon or raid first.") return end
        if cmd == "uninstance" then
            assign(key, nil)
        elseif name ~= "" then
            if not assign(key, name) then return end
            db.skipInstance = nil
        end
        say("Instance set = " .. (db.activities[key] or "Unassigned"))
        return
    elseif cmd == "profession" or cmd == "unprofession" then
        local key = professionKey()
        if not key then say("Open your own crafting window first.") return end
        tradeKey = key
        if cmd == "unprofession" then
            assign(key, nil)
        elseif name ~= "" and not assign(key, name) then return end
        say("Profession set = " .. (db.activities[key] or "Unassigned"))
        return
    elseif cmd == "spec" or cmd == "unspec" then
        local group = activeGroup()
        if not group then say("Active talent group unavailable.") return end
        if cmd == "unspec" then
            assign(group, nil)
        elseif name ~= "" and not assign(group, name) then
            return
        end
        say("Talent group " .. group .. " = " .. (db.specs[group] or "Unassigned"))
        return
    elseif cmd == "list" then
        local names = availableSets()
        say(#names > 0 and table.concat(names, ", ") or "No sets found. Save your riding gear in Equipment Manager.")
        return
    elseif cmd == "mount" and name ~= "" then
        if not assign("mount", name) then return end
    elseif cmd == "on" or cmd == "off" then
        setOption("enabled", cmd == "on")
    elseif cmd == "cancel" then
        if not db.restore then
            say("No gear restore pending.")
        elseif IsMounted() or busy() then
            say("Dismount and wait until alive, off taxi and out of combat to cancel.")
        elseif name ~= "confirm" then
            say("Use /gswap cancel confirm to forget previous gear permanently. A pending spec set may equip.")
        else
            db.restore, db.context, fishing = nil, nil, nil
            attempts = 0
            refresh()
            say("Gear restore cancelled.")
            schedule()
        end
        return
    elseif cmd == "retry" then
        retry()
    else
        say("/gswap instance [NAME] or uninstance inside a dungeon or raid")
        say("/gswap fish [NAME], stop, profession [NAME] or unprofession")
        say("/gswap spec [NAME] to view or bind the current spec, /gswap unspec to clear")
        say("/gswap list, /gswap mount NAME, /gswap on, off, retry or cancel")
        say((db.enabled and "On" or "Off") .. " | Mount = " .. db.mount .. " | Return = Previous gear")
        return
    end
    say((db.enabled and "On" or "Off") .. " | Mount = " .. db.mount .. " | Return = Previous gear")
end
