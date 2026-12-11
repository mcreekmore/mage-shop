local _, ns = ...

local frame = CreateFrame("Frame", "MageShopFrame", UIParent)
ns.frame = frame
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

local grip = CreateFrame("Button", nil, frame)
grip:SetSize(14, 14)
grip:SetPoint("BOTTOMRIGHT", -1, 1)
grip:SetFrameLevel(frame:GetFrameLevel() + 10)
grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
grip:SetScript("OnMouseDown", function() if not InCombatLockdown() then frame:StartSizing("RIGHT") end end)
grip:SetScript("OnMouseUp", function() stopAndSave(frame) end)
local bg = frame:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints()
bg:SetColorTexture(0, 0, 0, 0.6)

local button = CreateFrame("Button", "MageShopButton", frame, "SecureActionButtonTemplate,UIPanelButtonTemplate")
button:SetHeight(28)
button:SetPoint("TOPLEFT", 10, -8)
button:SetPoint("TOPRIGHT", -68, -8)
button:SetAttribute("type", "macro")
button:RegisterForClicks("AnyUp", "AnyDown")

local starButton = CreateFrame("Button", nil, frame, "SecureActionButtonTemplate")
starButton:SetSize(24, 24)
starButton:SetPoint("TOPRIGHT", -10, -10)
starButton:SetNormalTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
starButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
starButton:SetAttribute("type", "macro")
starButton:SetAttribute("macrotext", "/tm [@player] 1")
starButton:RegisterForClicks("AnyUp", "AnyDown")

local adButton = CreateFrame("Button", nil, frame, "SecureActionButtonTemplate")
adButton:SetSize(24, 24)
adButton:SetPoint("TOPRIGHT", -38, -10)
adButton:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIcon-Chat-Up")
adButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
adButton:SetAttribute("type", "macro")
adButton:RegisterForClicks("AnyUp", "AnyDown")
adButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Send ad")
    GameTooltip:Show()
end)
adButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

local toggles = {}
for i = 1, 4 do
    local t = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    t:SetHeight(22)
    t:SetScript("OnClick", function(self)
        ns.open[self.mod.key] = not ns.open[self.mod.key]
        ns.refresh()
    end)
    t:Hide()
    toggles[i] = t
end

local info = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
info:SetJustifyH("LEFT")

local status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
status:SetPoint("RIGHT", -10, 0)
status:SetJustifyH("LEFT")
status:SetText("No customers")

local function kickMacro(c)
    if not c.inGroup then return "" end
    return (UnitIsGroupLeader("player") or not IsInGroup()) and ("/uninvite " .. c.name) or "/leave"
end

function ns.spellIcon(id)
    local get = C_Spell and C_Spell.GetSpellTexture or GetSpellTexture
    return id and get and get(id) or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local MARKS = {
    ["-"] = "|cff888888-|r",
    paid = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t",
    left = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:12|t",
}

local starDone = false
local function starClicked(self)
    if not (self:GetAttribute("macrotext") or ""):find("^/tm ") then return end
    starDone = true
    ns.refresh()
end
button:HookScript("PostClick", starClicked)
function ns.resetStar() starDone = false end

local JOB_BUTTONS = 6
local ROW_HEIGHT = 46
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
    row.top:SetPoint("TOPLEFT", 0, 0)
    row.top:SetPoint("RIGHT", -22, 0)
    row.top:SetJustifyH("LEFT")
    row.top:SetWordWrap(false)

    row.msg = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.msg:SetPoint("TOPLEFT", row.top, "BOTTOMLEFT", 0, -2)
    row.msg:SetPoint("RIGHT", -22, 0)
    row.msg:SetJustifyH("LEFT")
    row.msg:SetWordWrap(false)

    row.jobs = {}
    for j = 1, JOB_BUTTONS do
        local b = CreateFrame("Button", nil, row, "SecureActionButtonTemplate")
        b:SetSize(20, 20)
        b:SetPoint("TOPLEFT", (j - 1) * 22, -24)
        b:SetAttribute("type", "macro")
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b:HookScript("PostClick", function(self)
            starClicked(self)
            if self.spec and self.spec.onClick then self.spec.onClick() end
        end)
        b:SetScript("OnEnter", function(self)
            if not self.spec then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.spec.tooltip or "", 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.jobs[j] = b
    end

    row.action = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.action:SetSize(56, 18)
    row.action:SetPoint("TOPRIGHT", -22, -25)
    row.action:SetScript("OnClick", function(self)
        if self.mod and row.customer then self.mod.rowButton.onClick(row.customer, ns.ctx) end
        ns.refresh()
    end)

    row.jobText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.jobText:SetPoint("LEFT", row.jobs[1], "LEFT", 0, 0)
    row.jobText:SetPoint("RIGHT", row.action, "LEFT", -4, 0)
    row.jobText:SetJustifyH("LEFT")
    row.jobText:SetWordWrap(false)

    row.x = CreateFrame("Button", nil, row, "SecureActionButtonTemplate")
    row.x:SetSize(20, 20)
    row.x:SetPoint("TOPRIGHT")
    row.x:SetNormalTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Up")
    row.x:SetPushedTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Down")
    row.x:SetHighlightTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight", "ADD")
    row.x:SetAttribute("type", "macro")
    row.x:RegisterForClicks("AnyUp", "AnyDown")
    row.x:SetScript("PostClick", function() ns.removeCustomer(row.customer) end)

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
        ns.removeCustomer(c)
    end)

    row:Hide()
    rows[i] = row
end

local HEADER_HEIGHT = 16
local SECTIONS = {
    { title = "Pending", states = { invited = true, pending = true } },
    { title = "In group", states = { joined = true, away = true } },
    { title = "Didn't pay", states = { left = true, stole = true } },
    { title = "Queued", states = { queued = true } },
}
for _, sec in ipairs(SECTIONS) do
    sec.header = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sec.header:SetText(sec.title)
end

local function jobSummary(c)
    local parts = {}
    for _, job in ipairs(c.jobs) do parts[#parts + 1] = ns.modules[job.module].jobLabel(job) end
    return #parts > 0 and table.concat(parts, ", ") or "?"
end

local function fillJobs(row, c, ctx, star)
    local specs, texts = {}, {}
    for _, job in ipairs(c.jobs) do
        local mod = ns.modules[job.module]
        for _, spec in ipairs(mod.button and mod.button(c, job, ctx) or {}) do specs[#specs + 1] = spec end
    end
    for _, mod in ipairs(ns.active) do
        local t = mod.rowText and mod.rowText(c, ctx)
        if t then texts[#texts + 1] = t end
    end
    for j, b in ipairs(row.jobs) do
        local spec = specs[j]
        b.spec = spec
        b:SetShown(spec ~= nil)
        if spec then
            b:SetAttribute("macrotext", (spec.lit or spec.always) and spec.macro and (star .. spec.macro) or "")
            b.icon:SetTexture(spec.icon)
            b.icon:SetDesaturated(not spec.lit)
        end
    end
    row.jobText:SetPoint("LEFT", row.jobs[1], "LEFT", math.min(#specs, JOB_BUTTONS) * 22, 0)
    row.jobText:SetText(table.concat(texts, "  "))
    local actionMod
    for _, mod in ipairs(ns.active) do
        if mod.rowButton and mod.rowButton.shown(c, ctx) then actionMod = mod break end
    end
    row.action.mod = actionMod
    row.action:SetShown(actionMod ~= nil)
    if actionMod then
        row.action:SetText(actionMod.rowButton.text)
        row.action:SetEnabled(actionMod.rowButton.enabled(c, ctx))
    end
end

function ns.updateUI(now)
    if InCombatLockdown() then return end
    local ctx, customers = ns.ctx, ns.customers
    local star = ""
    if ns.cfg.markSelf and not starDone and IsInGroup() and UnitIsGroupLeader("player") then
        star = "/tm [@player] 1\n"
    end
    local y = -40
    for i, t in ipairs(toggles) do
        local mod = ns.active[i]
        t.mod = mod
        t:SetShown(mod ~= nil)
        if mod then
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", 10, y)
            t:SetPoint("TOPRIGHT", -10, y)
            t:SetText(mod.label .. ": " .. (ns.open[mod.key] and "open" or "closed"))
            y = y - 26
        end
    end
    local lines = {}
    for _, mod in ipairs(ns.active) do
        local s = mod.status and mod.status()
        if s then lines[#lines + 1] = s end
    end
    if ns.cfg.showProfit then
        local p = MageShopDB.profit
        lines[#lines + 1] = ("Today: %s  Total: %s"):format(ns.coins(ns.sumDays(p, now, 1)), ns.coins(p.total))
    end
    info:ClearAllPoints()
    info:SetPoint("TOPLEFT", 10, y - 2)
    info:SetText(table.concat(lines, "\n"))
    local top = y - 8 - (#lines > 0 and info:GetStringHeight() or 0)
    status:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, top)
    y = top
    local used = 0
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
            local paid = c.amount > 0 and ("  " .. ns.coins(c.amount)) or ""
            local canBan = not ns.isPaid(c)
            row.top:SetText(("%s %s - %s - %s%s"):format(MARKS[ns.payMark(c)], c.name, jobSummary(c), c.state, paid))
            row.top:SetPoint("RIGHT", canBan and -60 or -22, 0)
            row.ban:SetShown(canBan)
            row.ban:SetAttribute("macrotext", kickMacro(c))
            row.msg:SetText(c.msg or "")
            row.x:SetAttribute("macrotext", kickMacro(c))
            fillJobs(row, c, ctx, star)
        end
        row:SetShown(c ~= nil)
    end
    status:SetShown(used == 0)
    frame:SetHeight(10 - math.min(y, top - status:GetStringHeight()))
    local a = ns.nextAction(customers, now, UnitIsGroupLeader("player") or not IsInGroup(), ctx)
    button:SetAttribute("macrotext", a and (star .. a.macro) or "")
    adButton:SetAttribute("macrotext", ns.adMacro(ns.cfg.adMsg, ns.cfg.adChannels))
    button:SetText(a and a.label or "Waiting")
end
