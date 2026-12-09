local ADDON, ns = ...

local customers, portalUntil = {}, {}
local isOpen, faction = false, nil
local trader, tradeMoney = nil, 0

local function find(name)
    for i, c in ipairs(customers) do
        if c.name == name then return c, i end
    end
end

local function hasPaid(c)
    return c.amount > 0 and c.amount >= ns.cfg.minPayment
end

local function whisper(name, fmt, ...)
    SendChatMessage(fmt:format(...), "WHISPER", nil, name)
end

local function finish(c, outcome)
    local _, i = find(c.name)
    table.remove(customers, i)
    local log = MageShopDB.log
    log[#log + 1] = { name = c.name, dest = c.dest, amount = c.amount, outcome = outcome, t = time() }
    if #log > 1000 then table.remove(log, 1) end
end

-- UI: a draggable panel holding the secure "next step" button, an open/close toggle and the customer list.
local frame = CreateFrame("Frame", "MageShopFrame", UIParent)
frame:SetSize(240, 100)
frame:SetPoint("CENTER")
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart", frame.StartMoving)
frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
local bg = frame:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints()
bg:SetColorTexture(0, 0, 0, 0.6)

local button = CreateFrame("Button", "MageShopButton", frame, "SecureActionButtonTemplate,UIPanelButtonTemplate")
button:SetSize(220, 28)
button:SetPoint("TOP", 0, -8)
button:SetAttribute("type", "macro")
-- ponytail: Up+Down makes secure clicks fire whatever ActionButtonUseKeyDown is set to; if it double-casts, use "AnyUp" only.
button:RegisterForClicks("AnyUp", "AnyDown")

local openButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
openButton:SetSize(220, 22)
openButton:SetPoint("TOP", button, "BOTTOM", 0, -4)

local status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
status:SetPoint("TOPLEFT", openButton, "BOTTOMLEFT", 0, -6)
status:SetWidth(220)
status:SetJustifyH("LEFT")

-- Own formatter: this client has no GetCoinTextureString.
local function coins(copper)
    return ("%dg %ds %dc"):format(math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

local function updateUI(now)
    local lines = {}
    for _, c in ipairs(customers) do
        local paid = c.amount > 0 and ("  " .. coins(c.amount)) or ""
        lines[#lines + 1] = ("%s - %s - %s%s"):format(c.name, c.dest, c.state, paid)
    end
    status:SetText(#lines > 0 and table.concat(lines, "\n") or "No customers")
    openButton:SetText(isOpen and "Close shop" or "Open shop")
    if InCombatLockdown() then return end -- PLAYER_REGEN_ENABLED refreshes again
    frame:SetHeight(76 + status:GetStringHeight())
    local a = ns.nextAction(customers, now, portalUntil)
    button:SetAttribute("macrotext", a and a.macro or "")
    button:SetText(a and a.label or "Waiting")
end

local function refresh()
    local now = time()
    for i = #customers, 1, -1 do
        local c = customers[i]
        if c.state == "invited" and now - c.t > ns.cfg.inviteTimeout then finish(c, "no-show") end
    end
    if not ns.cfg.inviteAnywhere then
        -- ponytail: party map lookups can return nil briefly after joining; the 5s ticker retries.
        local here = C_Map.GetBestMapForUnit("player")
        for i = 1, GetNumSubgroupMembers() do
            local unit = "party" .. i
            local c = find(GetUnitName(unit, true))
            local there = C_Map.GetBestMapForUnit(unit)
            if c and c.state == "joined" and here and there and there ~= here then c.state = "away" end
        end
    end
    updateUI(now)
end

openButton:SetScript("OnClick", function()
    isOpen = not isOpen
    refresh()
end)

local function onChat(msg, sender, whispered)
    if not isOpen then return end
    sender = Ambiguate(sender, "none")
    if sender == UnitName("player") or find(sender) then return end
    local dest = ns.parse(msg, faction, whispered)
    if not dest or not IsSpellKnown(ns.portalSpell(faction, dest)) then return end
    -- Busy with this destination (or its portal is still up): skip the request entirely.
    if not ns.canInvite(customers, dest, time(), portalUntil) then return end
    customers[#customers + 1] = { name = sender, dest = dest, state = "invited", amount = 0, t = time() }
    if C_PartyInfo and C_PartyInfo.InviteUnit then C_PartyInfo.InviteUnit(sender) else InviteUnit(sender) end
    whisper(sender, ns.cfg.inviteMsg, dest)
    -- Ready-check sound on the Master channel plus a taskbar flash, so you notice while tabbed out.
    if ns.cfg.soundOnInvite then
        PlaySound(8960, "Master")
        if FlashClientIcon then FlashClientIcon() end
    end
    refresh()
end

local function pattern(fmt)
    return "^" .. (fmt:gsub("[%.%-%(%)%[%]%+%*%?%^%$]", "%%%0"):gsub("%%s", "(.+)")) .. "$"
end
local NO_INVITE = {}
for _, fmt in ipairs({ ERR_DECLINE_GROUP_S, ERR_ALREADY_IN_GROUP_S }) do NO_INVITE[#NO_INVITE + 1] = pattern(fmt) end

local events = {}

function events.ADDON_LOADED(name)
    if name ~= ADDON then return end
    MageShopDB = MageShopDB or { log = {} }
    MageShopDB.cfg = MageShopDB.cfg or {}
    for k, v in pairs(ns.DEFAULTS) do
        if MageShopDB.cfg[k] == nil then MageShopDB.cfg[k] = v end
    end
    ns.cfg = MageShopDB.cfg
end

function events.PLAYER_LOGIN()
    faction = UnitFactionGroup("player")
    C_Timer.NewTicker(5, refresh)
    refresh()
end

events.PLAYER_REGEN_ENABLED = refresh

function events.CHAT_MSG_WHISPER(msg, sender) onChat(msg, sender, true) end
function events.CHAT_MSG_SAY(msg, sender) onChat(msg, sender, false) end
events.CHAT_MSG_YELL = events.CHAT_MSG_SAY
-- Only General is per-zone; Trade is shared by every capital, so its buyers may be in another city.
function events.CHAT_MSG_CHANNEL(msg, sender, _, channelName)
    if ns.cfg.inviteAnywhere or channelName:find("General") then onChat(msg, sender, false) end
end

function events.CHAT_MSG_SYSTEM(msg)
    for _, p in ipairs(NO_INVITE) do
        local c = find(msg:match(p) or "")
        if c and c.state == "invited" then
            finish(c, "no-show")
            refresh()
        end
    end
end

function events.GROUP_ROSTER_UPDATE()
    local party, now = {}, time()
    for i = 1, GetNumSubgroupMembers() do
        local n = GetUnitName("party" .. i, true)
        if n then party[n] = true end
    end
    for i = #customers, 1, -1 do
        local c = customers[i]
        if party[c.name] then
            if c.state == "invited" then c.state, c.t = "joined", now end
            c.inGroup = true
        elseif c.inGroup then
            finish(c, c.state == "away" and "not-here" or hasPaid(c) and "paid" or "unpaid")
        end
    end
    refresh()
end

function events.TRADE_SHOW()
    trader, tradeMoney = GetUnitName("NPC", true), 0
end

-- Cache the offered gold: it reads 0 again once the trade window closes.
function events.TRADE_MONEY_CHANGED() tradeMoney = GetTargetTradeMoney() end
events.TRADE_ACCEPT_UPDATE = events.TRADE_MONEY_CHANGED

function events.UI_INFO_MESSAGE(_, msg)
    if msg ~= ERR_TRADE_COMPLETE then return end
    local c = trader and find(trader)
    if not c then return end
    c.amount = c.amount + tradeMoney
    if (c.state == "invited" or c.state == "joined") and hasPaid(c) then
        c.state = "paid"
        whisper(c.name, ns.cfg.paidMsg, c.dest)
    end
    refresh()
end

function events.UNIT_SPELLCAST_SUCCEEDED(unit, _, spellID)
    if unit ~= "player" then return end
    local dest = ns.portalDest(faction, spellID)
    if not dest then return end
    portalUntil[dest] = time() + ns.cfg.portalSeconds
    for _, c in ipairs(customers) do
        if c.dest == dest and c.state == "paid" then c.state = "ported" end
    end
    refresh()
end

local listener = CreateFrame("Frame")
for e in pairs(events) do listener:RegisterEvent(e) end
listener:SetScript("OnEvent", function(_, e, ...) events[e](...) end)

SLASH_MAGESHOP1 = "/mageshop"
SLASH_MAGESHOP2 = "/ms"
SlashCmdList.MAGESHOP = function(arg)
    if arg == "unpaid" then
        local shown = 0
        for i = #MageShopDB.log, 1, -1 do
            local e = MageShopDB.log[i]
            if e.outcome == "unpaid" and shown < 20 then
                print(date("%m/%d %H:%M", e.t), e.name, e.dest)
                shown = shown + 1
            end
        end
        if shown == 0 then print("MageShop: nobody has skipped paying.") end
    elseif arg == "config" then
        ns.openOptions()
    elseif not InCombatLockdown() then
        frame:SetShown(not frame:IsShown())
    end
end
