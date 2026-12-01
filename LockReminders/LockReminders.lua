local _, class = UnitClass("player")
if class ~= "WARLOCK" then return end

local SOUL_SHARD = 6265
local DEFAULT_MIN_SHARDS = 2
local HEALTHSTONES = { 9421, 19012, 19013, 5510, 19010, 19011, 5509, 19008, 19009, 5511, 19006, 19007, 5512, 19004, 19005 }
local CREATE_HEALTHSTONE = { 11730, 11729, 5699, 6202, 6201 }
local SOULSTONES = { 16896, 16895, 16893, 16892, 5232 }
local CREATE_SOULSTONE = { 20757, 20756, 20755, 20752, 693 }
local SOULSTONE_BUFFS = { [20707] = true, [20762] = true, [20763] = true, [20764] = true, [20765] = true }
local SOUL_LINK = 19028
local SOUL_LINK_BUFFS = { 19028, 25228 } -- talent cast and player-side aura
local DEMONIC_SACRIFICE = 18788
local DEMONIC_PACT = 425464
-- Burning Shadow (Imp), Fel Stamina (Felhunter), Touch of Fire (Succubus/Incubus), Fel Energy (Voidwalker)
local SACRIFICE_BUFFS = { 18789, 18790, 18791, 18792 }
local ICON_SIZE, SPACING = 40, 4

local function Count(id) return C_Item.GetItemCount(id) or 0 end

local function KnowsAny(spells)
    for _, id in ipairs(spells) do
        if C_SpellBook.IsSpellKnown(id) then return true end
    end
    return false
end

local function HasAny(items)
    for _, id in ipairs(items) do
        if Count(id) > 0 then return true end
    end
    return false
end

local function IsSecret(v) return issecretvalue and issecretvalue(v) end

-- Ignores the GCD. Returns seconds left, or nil when ready. The game hides
-- cooldowns in combat; treat those as blocked (0) until combat ends.
local function CooldownLeft(start, duration)
    if IsSecret(start) or IsSecret(duration) then return 0 end
    if start and duration and duration > 1.5 then
        return start + duration - GetTime()
    end
end

local function SoulstoneItemCooldown()
    -- All soulstones share one cooldown.
    for _, id in ipairs(SOULSTONES) do
        local left = CooldownLeft(C_Container.GetItemCooldown(id))
        if left then return left end
    end
end

local function CreateSoulstoneCooldown()
    for _, id in ipairs(CREATE_SOULSTONE) do
        if C_SpellBook.IsSpellKnown(id) then
            local cd = C_Spell.GetSpellCooldown(id)
            return cd and CooldownLeft(cd.startTime, cd.duration)
        end
    end
end

local function HasMySoulstone(unit)
    for i = 1, 40 do
        local aura = C_UnitAuras.GetAuraDataByIndex(unit, i, "HELPFUL")
        if not aura then return false end
        local id, mine = aura.spellId, aura.isFromPlayerOrPlayerPet
        -- If the caster is hidden, assume it's mine so the icon doesn't flash.
        if not IsSecret(id) and SOULSTONE_BUFFS[id] and (IsSecret(mine) or mine) then return true end
    end
    return false
end

local function GroupHasMySoulstone()
    -- The game blocks aura reads in combat; assume yes so the icon stays hidden.
    if C_Secrets and C_Secrets.ShouldAurasBeSecret() then return true end
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            if HasMySoulstone("raid" .. i) then return true end
        end
        return false
    end
    if HasMySoulstone("player") then return true end
    for i = 1, GetNumSubgroupMembers() do
        if HasMySoulstone("party" .. i) then return true end
    end
    return false
end

-- Shows when you have Soul Link, a live pet, and no Soul Link buff.
local function SoulLinkMissing()
    if not C_SpellBook.IsSpellKnown(SOUL_LINK) then return false end
    if not UnitExists("pet") or UnitIsDead("pet") then return false end
    -- In combat the game blocks aura reads (lookups return nil); keep the icon hidden.
    if C_Secrets and C_Secrets.ShouldAurasBeSecret() then return false end
    for _, id in ipairs(SOUL_LINK_BUFFS) do
        local aura = C_UnitAuras.GetPlayerAuraBySpellID(id)
        -- A hidden aura result means we can't tell; keep the icon hidden.
        if IsSecret(aura) or aura then return false end
    end
    return true
end

-- Demonic Pact keeps the sacrifice buff through pet swaps, so it should always be up.
local function SacrificeMissing()
    if not IsPlayerSpell(DEMONIC_PACT) then return false end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret() then return false end
    for _, id in ipairs(SACRIFICE_BUFFS) do
        local aura = C_UnitAuras.GetPlayerAuraBySpellID(id)
        if IsSecret(aura) or aura then return false end
    end
    return true
end

local anchor = CreateFrame("Frame", "LockRemindersAnchor", UIParent)
anchor:SetSize(ICON_SIZE * 5 + SPACING * 4, ICON_SIZE)
anchor:SetMovable(true)
anchor:SetClampedToScreen(true)

local function SavePosition()
    local point, _, relPoint, x, y = anchor:GetPoint()
    LockRemindersDB.pos = { point, relPoint, x, y }
end

local function MakeIcon(texture, label)
    local f = CreateFrame("Frame", nil, anchor)
    f:SetSize(ICON_SIZE, ICON_SIZE)
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints()
    f.tex:SetTexture(texture)
    f.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f.text = f:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
    f.text:SetPoint("BOTTOMRIGHT", -2, 2)
    f.label = label
    -- Shift-drag on any icon moves the whole group.
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() if IsShiftKeyDown() then anchor:StartMoving() end end)
    f:SetScript("OnDragStop", function() anchor:StopMovingOrSizing(); SavePosition() end)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.label)
        GameTooltip:AddLine("Shift-drag to move", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", GameTooltip_Hide)
    f:Hide()
    return f
end

local shardIcon = MakeIcon(C_Item.GetItemIconByID(SOUL_SHARD), "Low on Soul Shards")
local stoneIcon = MakeIcon(C_Item.GetItemIconByID(5509), "No Healthstone")
local soulIcon = MakeIcon(C_Item.GetItemIconByID(16896), "Your Soulstone is not on anyone")

local linkIcon = MakeIcon(C_Spell.GetSpellTexture(SOUL_LINK), "Soul Link is not active")
local sacIcon = MakeIcon(C_Spell.GetSpellTexture(DEMONIC_SACRIFICE), "No Demonic Sacrifice buff")

local function Layout(icons)
    local x = 0
    for _, f in ipairs(icons) do
        if f:IsShown() then
            f:ClearAllPoints()
            f:SetPoint("LEFT", anchor, "LEFT", x, 0)
            x = x + ICON_SIZE + SPACING
        end
    end
end

local refreshTimer
local function ScheduleRefresh(left, fn)
    if refreshTimer then refreshTimer:Cancel(); refreshTimer = nil end
    if left and left > 0 then refreshTimer = C_Timer.NewTimer(left + 0.1, fn) end
end

-- Shows when your Soulstone is on nobody in the group and you can apply one now.
local function SoulstoneMissing(update)
    if not KnowsAny(CREATE_SOULSTONE) then
        ScheduleRefresh(nil)
        return false
    end
    local itemCd, createCd = SoulstoneItemCooldown(), CreateSoulstoneCooldown()
    local canCreate = not createCd and Count(SOUL_SHARD) > 0
    local canApply = not itemCd and (HasAny(SOULSTONES) or canCreate)
    -- Refresh when the blocking cooldown runs out.
    ScheduleRefresh(itemCd or (not HasAny(SOULSTONES) and createCd) or nil, update)
    return canApply and not GroupHasMySoulstone()
end

local function Update()
    if not (LockRemindersDB and LockRemindersDB.minShards) then return end -- bag events can fire before PLAYER_LOGIN
    local shards = Count(SOUL_SHARD)
    shardIcon.text:SetText(shards)
    shardIcon:SetShown(shards < LockRemindersDB.minShards)
    stoneIcon:SetShown(KnowsAny(CREATE_HEALTHSTONE) and not HasAny(HEALTHSTONES))
    soulIcon:SetShown(SoulstoneMissing(Update))
    linkIcon:SetShown(SoulLinkMissing())
    sacIcon:SetShown(SacrificeMissing())
    Layout({ shardIcon, stoneIcon, soulIcon, linkIcon, sacIcon })
end

anchor:RegisterEvent("PLAYER_LOGIN")
anchor:RegisterEvent("BAG_UPDATE_DELAYED")
anchor:RegisterEvent("SPELLS_CHANGED")
anchor:RegisterEvent("GROUP_ROSTER_UPDATE")
anchor:RegisterEvent("BAG_UPDATE_COOLDOWN")
anchor:RegisterEvent("SPELL_UPDATE_COOLDOWN")
anchor:RegisterEvent("UNIT_AURA")
anchor:RegisterEvent("PLAYER_REGEN_ENABLED")
anchor:RegisterEvent("UNIT_PET")
anchor:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_AURA" and not (unit == "player" or unit:find("^party") or unit:find("^raid")) then return end
    if event == "PLAYER_LOGIN" then
        LockRemindersDB = LockRemindersDB or {}
        LockRemindersDB.minShards = LockRemindersDB.minShards or DEFAULT_MIN_SHARDS
        local p = LockRemindersDB.pos
        if p then
            anchor:SetPoint(p[1], UIParent, p[2], p[3], p[4])
        else
            anchor:SetPoint("CENTER", UIParent, "CENTER", 0, -150)
        end
    end
    Update()
end)

SLASH_LOCKREMINDERS1 = "/lockrem"
SlashCmdList.LOCKREMINDERS = function(msg)
    local n = tonumber(msg:match("^%s*shards%s+(%d+)%s*$"))
    if n then
        LockRemindersDB.minShards = n
        Update()
    end
    print(("LockReminders: shard icon shows below %d shards. Change with /lockrem shards <number>.")
        :format(LockRemindersDB.minShards))
end
