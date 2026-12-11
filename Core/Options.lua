local _, ns = ...

local FIELDS = {
    { key = "inviteTimeout", label = "Drop invites not accepted after (seconds)" },
    { key = "payTimeout", label = "Offer to kick non-payers after (seconds)" },
    { key = "maxCustomers", label = "Max customers in the group (1-4)", min = 1, max = 4 },
    { key = "queueTimeout", label = "Drop queued buyers after (seconds)" },
    { key = "busyMsg", label = "Whisper when they're queued (no %s)", text = true, noArgs = true },
    { key = "adMsg", label = "Ad message (no %s)", text = true, noArgs = true },
    { key = "adChannels", label = "Ad channels (e.g. y, 1, 2)", text = true, noArgs = true },
}

local function display(f)
    local v = ns.cfg[f.key]
    return f.silver and tostring(v / 100) or tostring(v)
end

local function parse(f, text)
    if f.text then
        local ok
        if f.noArgs then ok = pcall(string.format, text) else ok = pcall(string.format, text, "Orgrimmar") end
        if text ~= "" and ok then return text end
        return nil
    end
    local n = tonumber(text)
    if not n or n < (f.min or 0) or (f.max and n > f.max) then return nil end
    return math.floor(n * (f.silver and 100 or 1) + 0.5)
end

local panel = CreateFrame("Frame")
panel.name = "MageShop"
panel:Hide()

local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 0, -4)
scroll:SetPoint("BOTTOMRIGHT", -28, 4)
local content = CreateFrame("Frame", nil, scroll)
content:SetSize(600, 1)
scroll:SetScrollChild(content)
scroll:SetScript("OnSizeChanged", function(self, w) content:SetWidth(w) end)

local title = content:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -16)
title:SetText("MageShop")

local profitText = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
profitText:SetPoint("TOPLEFT", 16, -42)

local CHECKS = {
    { key = "shown", label = "Show the panel (/ms show, /ms hide, /ms toggle)" },
    { key = "inviteAnywhere", label = "Invite from anywhere (any Trade or global request, skip the same-zone check)" },
    { key = "soundOnInvite", label = "Play a sound and flash the taskbar when a buyer is invited" },
    { key = "showProfit", label = "Show profit on the panel" },
    { key = "markSelf", label = "Mark yourself with a star on your first portal or kick click in a new party" },
}

local y = -66
local allChecks, allFields = {}, {}

local function addChecks(list)
    for _, f in ipairs(list) do
        local check = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
        check:SetPoint("TOPLEFT", 12, y)
        check:SetScript("OnClick", function(self)
            if f.key == "shown" then ns.setShown(self:GetChecked()) else ns.cfg[f.key] = self:GetChecked() end
            self:SetChecked(ns.cfg[f.key])
        end)
        local label = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        label:SetPoint("LEFT", check, "RIGHT", 4, 0)
        label:SetText(f.label)
        f.check = check
        allChecks[#allChecks + 1] = f
        y = y - 30
    end
end

addChecks(CHECKS)

y = y - 14

local banTitle = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
banTitle:SetPoint("TOPLEFT", 400, y)
banTitle:SetText("Banned players")
local banEmpty = content:CreateFontString(nil, "ARTWORK", "GameFontDisable")
banEmpty:SetPoint("TOPLEFT", banTitle, "BOTTOMLEFT", 0, -8)
banEmpty:SetText("Nobody")

local BAN_ROWS = 12
local banRows = {}
local showBans
for i = 1, BAN_ROWS do
    local row = CreateFrame("Frame", nil, content)
    row:SetSize(220, 22)
    row:SetPoint("TOPLEFT", banTitle, "BOTTOMLEFT", 0, -4 - (i - 1) * 22)
    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.name:SetPoint("LEFT")
    row.name:SetPoint("RIGHT", -64, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.unban = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.unban:SetSize(60, 20)
    row.unban:SetPoint("RIGHT")
    row.unban:SetText("Unban")
    row.unban:SetScript("OnClick", function()
        MageShopDB.banned[row.player] = nil
        showBans()
    end)
    banRows[i] = row
end

function showBans()
    local names = {}
    for name in pairs(MageShopDB.banned) do names[#names + 1] = name end
    table.sort(names)
    for i, row in ipairs(banRows) do
        row.player = names[i]
        row.name:SetText(i == BAN_ROWS and #names > BAN_ROWS and ("+%d more, see /ms banned"):format(#names - i + 1) or names[i] or "")
        row.unban:SetShown(names[i] ~= nil and not (i == BAN_ROWS and #names > BAN_ROWS))
        row:SetShown(names[i] ~= nil)
    end
    banEmpty:SetShown(#names == 0)
end

local function addFields(list)
    for _, f in ipairs(list) do
        local label = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        label:SetPoint("TOPLEFT", 16, y)
        label:SetText(f.label)

        local box = CreateFrame("EditBox", nil, content, "InputBoxTemplate")
        box:SetPoint("TOPLEFT", 22, y - 18)
        box:SetSize(f.text and 520 or 80, 20)
        box:SetAutoFocus(false)
        box:SetMaxLetters(255)
        local function save()
            local v = parse(f, box:GetText())
            if v ~= nil then ns.cfg[f.key] = v end
            box:SetText(display(f))
            box:ClearFocus()
        end
        box:SetScript("OnEnterPressed", save)
        box:SetScript("OnEditFocusLost", save)
        box:SetScript("OnEscapePressed", function()
            box:SetText(display(f))
            box:ClearFocus()
        end)
        f.box = box
        allFields[#allFields + 1] = f
        y = y - 50
    end
end

addFields(FIELDS)

for _, mod in ipairs(ns.modules) do
    if mod.checks or mod.fields then
        y = y - 10
        local heading = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        heading:SetPoint("TOPLEFT", 16, y)
        heading:SetText(mod.label)
        y = y - 24
        addChecks(mod.checks or {})
        addFields(mod.fields or {})
    end
end

content:SetHeight(-y + 20)

panel:SetScript("OnShow", function()
    showBans()
    local p, now = MageShopDB.profit, time()
    profitText:SetText(("Profit  -  Today: %s    Last 7 days: %s    Total: %s"):format(
        ns.coins(ns.sumDays(p, now, 1)), ns.coins(ns.sumDays(p, now, 7)), ns.coins(p.total)))
    for _, f in ipairs(allChecks) do f.check:SetChecked(ns.cfg[f.key]) end
    for _, f in ipairs(allFields) do f.box:SetText(display(f)) end
end)

if Settings and Settings.RegisterCanvasLayoutCategory then
    local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
    Settings.RegisterAddOnCategory(category)
    ns.openOptions = function() Settings.OpenToCategory(category.ID) end
else
    InterfaceOptions_AddCategory(panel)
    ns.openOptions = function() InterfaceOptionsFrame_OpenToCategory(panel) end
end
