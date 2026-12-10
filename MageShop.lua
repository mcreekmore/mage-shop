local ADDON, ns = ...

local customers, portalUntil = {}, {}
local isOpen, faction = false, nil
local trader, tradeMoney = nil, 0
local starDone = false

local function find(name)
    for i, c in ipairs(customers) do
        if c.name == name then return c, i end
    end
end

local hasPaid = ns.hasPaid

local function whisper(name, fmt, ...)
    SendChatMessage(fmt:format(...), "WHISPER", nil, name)
end

local refresh

local function finish(c, outcome)
    local _, i = find(c.name)
    if not i then return end
    if outcome == "unpaid" or outcome == "not-here" then c.state, c.inGroup = "left", false else table.remove(customers, i) end
    local log = MageShopDB.log
    log[#log + 1] = { name = c.name, dest = c.dest, amount = c.amount, outcome = outcome, t = time() }
    if #log > 1000 then table.remove(log, 1) end
end

local frame = CreateFrame("Frame", "MageShopFrame", UIParent)
frame:SetSize(240, 100)
frame:SetPoint("CENTER")
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame:SetResizable(true)
if frame.SetResizeBounds then frame:SetResizeBounds(240, 0, 800, 2000) else frame:SetMinResize(240, 0); frame:SetMaxResize(800, 2000) end
local function stopAndSave(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    MageShopDB.pos = { point, relPoint, x, y }
    MageShopDB.width = self:GetWidth()
end
frame:SetScript("OnDragStart", frame.StartMoving)
frame:SetScript("OnDragStop", stopAndSave)

-- width only: the height fits the customer list on its own
local grip = CreateFrame("Button", nil, frame)
grip:SetSize(14, 14)
grip:SetPoint("BOTTOMRIGHT", -1, 1)
grip:SetFrameLevel(frame:GetFrameLevel() + 10)
grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
-- the panel holds secure buttons, so it can't be resized in combat
grip:SetScript("OnMouseDown", function() if not InCombatLockdown() then frame:StartSizing("RIGHT") end end)
grip:SetScript("OnMouseUp", function() stopAndSave(frame) end)
local bg = frame:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints()
bg:SetColorTexture(0, 0, 0, 0.6)

local button = CreateFrame("Button", "MageShopButton", frame, "SecureActionButtonTemplate,UIPanelButtonTemplate")
button:SetHeight(28)
button:SetPoint("TOPLEFT", 10, -8)
button:SetPoint("TOPRIGHT", -10, -8)
button:SetAttribute("type", "macro")
button:RegisterForClicks("AnyUp", "AnyDown")

local openButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
openButton:SetHeight(22)
openButton:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -4)
openButton:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, -4)

local runeText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
runeText:SetPoint("TOPLEFT", openButton, "BOTTOMLEFT", 0, -6)

local profitText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
profitText:SetPoint("TOPLEFT", runeText, "BOTTOMLEFT", 0, -4)

local status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
status:SetPoint("RIGHT", -10, 0)
status:SetJustifyH("LEFT")
status:SetText("No customers")

local coins = ns.coins

local RUNE_OF_PORTALS = 17032
local runes

local function countRunes()
    local count = (C_Item and C_Item.GetItemCount or GetItemCount)(RUNE_OF_PORTALS)
    if ns.runeAlert(runes, count, ns.cfg.runeWarn) then
        PlaySound(8960, "Master")
        UIErrorsFrame:AddMessage(("Low on Runes of Portals: %d left"):format(count), 1, 0.2, 0.2)
    end
    runes = count
end

local function isLeader()
    return UnitIsGroupLeader("player") or not IsInGroup()
end

local function kickMacro(c)
    if not c.inGroup then return "" end
    return isLeader() and ("/uninvite " .. c.name) or "/leave"
end

local function dismiss(c)
    local _, i = find(c.name)
    if i then table.remove(customers, i) end
    refresh()
end

local function removeCustomer(c)
    if c and c.state == "left" then return dismiss(c) end
    if not c or c.removed then return end
    c.removed = true
    if not c.inGroup then finish(c, ns.outcome(c, hasPaid(c))) end
    refresh()
end

local MARKS = {
    ["-"] = "|cff888888-|r",
    paid = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t",
    left = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:12|t",
}

local ROW_HEIGHT = 30
local rows = {}
for i = 1, 8 do
    local row = CreateFrame("Frame", nil, frame)
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("RIGHT", frame, "RIGHT", -10, 0)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        if not self.customer then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.customer.msg or "", 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)

    row.top = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.top:SetPoint("TOPLEFT", 24, 0)
    row.top:SetPoint("RIGHT", -22, 0)
    row.top:SetJustifyH("LEFT")
    row.top:SetWordWrap(false)

    row.msg = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.msg:SetPoint("TOPLEFT", row.top, "BOTTOMLEFT", 0, -2)
    row.msg:SetPoint("RIGHT", -22, 0)
    row.msg:SetJustifyH("LEFT")
    row.msg:SetWordWrap(false)

    row.cast = CreateFrame("Button", nil, row, "SecureActionButtonTemplate")
    row.cast:SetSize(20, 20)
    row.cast:SetPoint("LEFT")
    row.cast:SetAttribute("type", "macro")
    row.cast:RegisterForClicks("AnyUp", "AnyDown")
    row.cast:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    row.cast.icon = row.cast:CreateTexture(nil, "ARTWORK")
    row.cast.icon:SetAllPoints()

    row.x = CreateFrame("Button", nil, row, "SecureActionButtonTemplate")
    row.x:SetSize(20, 20)
    row.x:SetPoint("RIGHT")
    row.x:SetNormalTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Up")
    row.x:SetPushedTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Down")
    row.x:SetHighlightTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight", "ADD")
    row.x:SetAttribute("type", "macro")
    row.x:RegisterForClicks("AnyUp", "AnyDown")
    row.x:SetScript("PostClick", function() removeCustomer(row.customer) end)

    row.ban = CreateFrame("Button", nil, row, "SecureActionButtonTemplate,UIPanelButtonTemplate")
    row.ban:SetSize(34, 18)
    row.ban:SetPoint("RIGHT", row.x, "LEFT", -2, 0)
    row.ban:SetText("Ban")
    row.ban:SetAttribute("type", "macro")
    row.ban:RegisterForClicks("AnyUp", "AnyDown")
    row.ban:SetScript("PostClick", function()
        local c = row.customer
        if not c then return end
        MageShopDB.banned[c.name] = true
        removeCustomer(c)
    end)

    row:Hide()
    rows[i] = row
end

local function spellIcon(id)
    local get = C_Spell and C_Spell.GetSpellTexture or GetSpellTexture
    return get and get(id) or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local HEADER_HEIGHT = 16
local SECTIONS = {
    { title = "Pending", states = { invited = true, pending = true } },
    { title = "In group", states = { joined = true, away = true, paid = true, ported = true } },
    { title = "Didn't pay", states = { left = true, stole = true } },
}
for _, sec in ipairs(SECTIONS) do
    sec.header = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sec.header:SetText(sec.title)
end

local function updateUI(now)
    if InCombatLockdown() then return end
    local star = ""
    if ns.cfg.markSelf and not starDone and IsInGroup() and UnitIsGroupLeader("player") then
        star = "/tm [@player] 1\n"
    end
    local extra = ns.cfg.showProfit and 14 or 0
    local top = -86 - extra
    status:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, top)
    local y, used = top, 0
    for _, sec in ipairs(SECTIONS) do
        local any = false
        for _, c in ipairs(customers) do
            if sec.states[c.state] and used < #rows then
                if not any then
                    sec.header:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, y)
                    y, any = y - HEADER_HEIGHT, true
                end
                used = used + 1
                rows[used].customer = c
                rows[used]:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, y)
                y = y - ROW_HEIGHT
            end
        end
        sec.header:SetShown(any)
    end
    for i, row in ipairs(rows) do
        local c = i <= used and row.customer or nil
        row.customer = c
        if c then
            local paid = c.amount > 0 and ("  " .. coins(c.amount)) or ""
            local left = c.state == "left"
            local canBan = not hasPaid(c)
            row.top:SetText(("%s %s - %s - %s%s"):format(MARKS[ns.payMark(c)], c.name, c.dest or "where?", c.state, paid))
            row.top:SetPoint("RIGHT", canBan and -60 or -22, 0)
            row.ban:SetShown(canBan)
            row.ban:SetAttribute("macrotext", kickMacro(c))
            row.msg:SetText(c.msg or "")
            row.x:SetAttribute("macrotext", kickMacro(c))
            local canCast = c.dest ~= nil and not left
            row.cast:SetShown(canCast)
            if canCast then
                row.cast:SetAttribute("macrotext", star .. "/cast Portal: " .. c.dest)
                row.cast.icon:SetTexture(spellIcon(ns.portalSpell(faction, c.dest)))
                row.cast.icon:SetDesaturated(not hasPaid(c))
            end
        end
        row:SetShown(c ~= nil)
    end
    status:SetShown(used == 0)
    runeText:SetText(("Runes of Portals: %d"):format(runes or 0))
    if (runes or 0) <= ns.cfg.runeWarn then runeText:SetTextColor(1, 0.2, 0.2) else runeText:SetTextColor(1, 1, 1) end
    local p = MageShopDB.profit
    profitText:SetText(("Today: %s  Total: %s"):format(coins(ns.sumDays(p, now, 1)), coins(p.total)))
    profitText:SetShown(ns.cfg.showProfit)
    openButton:SetText(isOpen and "Close shop" or "Open shop")
    frame:SetHeight(10 - math.min(y, top - status:GetStringHeight()))
    local a = ns.nextAction(customers, now, portalUntil, isLeader())
    button:SetAttribute("macrotext", a and (star .. a.macro) or "")
    button:SetText(a and a.label or "Waiting")
end

function refresh()
    local now = time()
    for i = #customers, 1, -1 do
        local c = customers[i]
        if (c.state == "invited" or c.state == "pending") and now - c.t > ns.cfg.inviteTimeout then finish(c, "no-show") end
    end
    if not ns.cfg.inviteAnywhere then
        local here = C_Map.GetBestMapForUnit("player")
        for i = 1, GetNumSubgroupMembers() do
            local unit = "party" .. i
            local c = find(GetUnitName(unit, true))
            local there = C_Map.GetBestMapForUnit(unit)
            if c and c.state == "joined" and here and there and there ~= here then
                c.state = "away"
                for _, untilT in pairs(portalUntil) do
                    if untilT > now then c.state = "stole" end
                end
            end
        end
    end
    updateUI(now)
end

openButton:SetScript("OnClick", function()
    isOpen = not isOpen
    refresh()
end)

local function sellable(dest)
    if dest and dest ~= GetRealZoneText() and IsSpellKnown(ns.portalSpell(faction, dest)) then return dest end
end

local function learnDest(c, msg)
    if c.dest then return end
    c.dest = sellable((ns.parse(msg, faction, true)))
    if c.dest then refresh() end
end

local function onChat(msg, sender, nearby, whispered)
    sender = Ambiguate(sender, "none")
    local existing = find(sender)
    if existing then return learnDest(existing, msg) end
    if not isOpen or sender == UnitName("player") or MageShopDB.banned[sender] then return end
    local dest, asked = ns.parseRoute(msg, faction, GetRealZoneText()), false
    if not dest and nearby then dest, asked = ns.parse(msg, faction, whispered) end
    dest = sellable(dest)
    if not dest and not asked then return end
    if not ns.canInvite(customers, dest, time(), portalUntil) then return end
    customers[#customers + 1] = { name = sender, dest = dest, state = "invited", amount = 0, t = time(), msg = msg }
    C_PartyInfo.InviteUnit(sender)
    if dest then whisper(sender, ns.cfg.inviteMsg, dest) else whisper(sender, ns.cfg.askMsg) end
    if ns.cfg.soundOnInvite then
        PlaySound(8960, "Master")
        if FlashClientIcon then FlashClientIcon() end
    end
    refresh()
end

local function pattern(fmt)
    return "^" .. (fmt:gsub("[%.%-%(%)%[%]%+%*%?%^%$]", "%%%0"):gsub("%%s", "(.+)")) .. "$"
end
local DECLINED, IN_GROUP = pattern(ERR_DECLINE_GROUP_S), pattern(ERR_ALREADY_IN_GROUP_S)

local events = {}

function events.ADDON_LOADED(name)
    if name ~= ADDON then return end
    MageShopDB = MageShopDB or { log = {} }
    MageShopDB.cfg = MageShopDB.cfg or {}
    MageShopDB.profit = MageShopDB.profit or { days = {}, total = 0 }
    MageShopDB.banned = MageShopDB.banned or {}
    for k, v in pairs(ns.DEFAULTS) do
        if MageShopDB.cfg[k] == nil then MageShopDB.cfg[k] = v end
    end
    ns.cfg = MageShopDB.cfg
    if MageShopDB.width then frame:SetWidth(MageShopDB.width) end
    local pos = MageShopDB.pos
    if pos then
        frame:ClearAllPoints()
        frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    end
    frame:SetShown(ns.cfg.shown)
end

function events.PLAYER_LOGIN()
    faction = UnitFactionGroup("player")
    countRunes()
    C_Timer.NewTicker(5, refresh)
    refresh()
end

events.PLAYER_REGEN_ENABLED = refresh

function events.BAG_UPDATE_DELAYED()
    countRunes()
    refresh()
end

function events.CHAT_MSG_WHISPER(msg, sender) onChat(msg, sender, true, true) end
function events.CHAT_MSG_SAY(msg, sender) onChat(msg, sender, true, false) end
events.CHAT_MSG_YELL = events.CHAT_MSG_SAY
function events.CHAT_MSG_PARTY(msg, sender)
    local c = find(Ambiguate(sender, "none"))
    if c then learnDest(c, msg) end
end

function events.CHAT_MSG_CHANNEL(msg, sender, _, channelName)
    onChat(msg, sender, ns.cfg.inviteAnywhere or channelName:find("General") ~= nil, false)
end

function events.CHAT_MSG_SYSTEM(msg)
    local c = find(msg:match(DECLINED) or "")
    if c and c.state == "invited" then finish(c, "no-show") end
    c = find(msg:match(IN_GROUP) or "")
    if c and c.state == "invited" then c.state = "pending" end
    refresh()
end

local function starClicked(self)
    if not (self:GetAttribute("macrotext") or ""):find("^/tm ") then return end
    starDone = true
    refresh()
end
button:HookScript("PostClick", starClicked)
for _, row in ipairs(rows) do row.cast:HookScript("PostClick", starClicked) end

function events.GROUP_ROSTER_UPDATE()
    if not IsInGroup() then starDone = false end
    local party, now = {}, time()
    for i = 1, GetNumSubgroupMembers() do
        local n = GetUnitName("party" .. i, true)
        if n then party[n] = true end
    end
    for i = #customers, 1, -1 do
        local c = customers[i]
        if party[c.name] then
            if c.state == "invited" or c.state == "pending" then c.state, c.t = "joined", now end
            c.inGroup = true
        elseif c.inGroup then
            finish(c, ns.outcome(c, hasPaid(c)))
        end
    end
    refresh()
end

function events.TRADE_SHOW()
    trader, tradeMoney = GetUnitName("NPC", true), 0
end

function events.TRADE_MONEY_CHANGED() tradeMoney = GetTargetTradeMoney() end
events.TRADE_ACCEPT_UPDATE = events.TRADE_MONEY_CHANGED

function events.UI_INFO_MESSAGE(_, msg)
    if msg ~= ERR_TRADE_COMPLETE then return end
    local c = trader and find(trader)
    if not c then return end
    c.amount = c.amount + tradeMoney
    ns.addProfit(MageShopDB.profit, ns.dayKey(time()), tradeMoney)
    if (c.state == "invited" or c.state == "pending" or c.state == "joined") and hasPaid(c) then
        c.state = "paid"
        whisper(c.name, ns.cfg.paidMsg, c.dest or "your city")
    end
    refresh()
end

function events.UNIT_SPELLCAST_START(unit, _, spellID)
    if unit ~= "player" or not ns.cfg.announceCast or not IsInGroup() then return end
    local dest = ns.portalDest(faction, spellID)
    if dest then SendChatMessage(ns.cfg.partyMsg:format(dest), "PARTY") end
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

function ns.setShown(v)
    -- the panel holds secure buttons, so it can't be shown or hidden in combat
    if InCombatLockdown() then print("MageShop: can't show or hide the panel in combat.") return end
    ns.cfg.shown = v
    frame:SetShown(v)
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
    elseif arg == "banned" then
        local names = {}
        for name in pairs(MageShopDB.banned) do names[#names + 1] = name end
        table.sort(names)
        print("MageShop banned: " .. (#names > 0 and table.concat(names, ", ") or "nobody"))
    elseif arg:match("^unban ") then
        local name = arg:sub(7)
        print(MageShopDB.banned[name] and ("MageShop: unbanned " .. name) or ("MageShop: " .. name .. " isn't banned"))
        MageShopDB.banned[name] = nil
    elseif arg == "config" then
        ns.openOptions()
    elseif arg == "show" or arg == "hide" then
        ns.setShown(arg == "show")
    else
        ns.setShown(not frame:IsShown())
    end
end
