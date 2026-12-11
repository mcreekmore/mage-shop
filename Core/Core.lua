local ADDON, ns = ...

local customers = {}
ns.customers = customers
ns.open = {}
local ctx = { portalUntil = {}, tradeItems = {}, givenItems = {}, recipes = {}, slotItem = false, sellable = function(d) return d end }
ns.ctx = ctx

local trade = { items = {}, given = {}, money = 0 }

local function find(name)
    for i, c in ipairs(customers) do
        if c.name == name then return c, i end
    end
end
ns.find = find

function ns.whisper(name, fmt, ...)
    SendChatMessage(fmt:format(...), "WHISPER", nil, name)
end

local function labels(c)
    local out, dest = {}, nil
    for _, job in ipairs(c.jobs) do
        out[#out + 1] = ns.modules[job.module].jobLabel(job)
        if job.module == "portals" then dest = dest or job.dest end
    end
    return out, dest
end

local function finish(c, outcome)
    local _, i = find(c.name)
    if not i then return end
    if outcome == "unpaid" or outcome == "not-here" then c.state, c.inGroup = "left", false else table.remove(customers, i) end
    local jobs, dest = labels(c)
    local log = MageShopDB.log
    log[#log + 1] = { name = c.name, dest = dest, jobs = jobs, amount = c.amount, outcome = outcome, t = time() }
    if #log > 1000 then table.remove(log, 1) end
end

local function dismiss(c)
    local _, i = find(c.name)
    if i then table.remove(customers, i) end
    ns.refresh()
end

function ns.removeCustomer(c)
    if c and (c.state == "left" or c.state == "queued") then return dismiss(c) end
    if not c or c.removed then return end
    c.removed = true
    if not c.inGroup then finish(c, ns.outcome(c)) end
    ns.refresh()
end

local function inviteWhisper(sender, jobs)
    local mod = ns.modules[jobs[1].module]
    for _, job in ipairs(jobs) do
        if job.module ~= mod.key then mod = ns.modules.enchanting or mod break end
    end
    ns.whisper(sender, mod.inviteWhisper(jobs))
end

local function invite(c)
    c.state, c.t = "invited", time()
    if not find(c.name) then customers[#customers + 1] = c end
    C_PartyInfo.InviteUnit(c.name)
    inviteWhisper(c.name, c.jobs)
    if ns.cfg.soundOnInvite then
        PlaySound(8960, "Master")
        if FlashClientIcon then FlashClientIcon() end
    end
end

function ns.refresh()
    local now = time()
    ctx.now, ctx.zone = now, GetRealZoneText()
    local party = {}
    for i = 1, GetNumSubgroupMembers() do
        local n = GetUnitName("party" .. i, true)
        if n then party[n] = true end
    end
    for i = #customers, 1, -1 do
        local c = customers[i]
        if c.state == "invited" or c.state == "pending" then
            if party[c.name] then
                c.state, c.t, c.inGroup = "joined", now, true
            elseif now - c.t > ns.cfg.inviteTimeout and ctx.trader ~= c.name and next(c.mats) == nil then
                finish(c, "no-show")
            end
        end
    end
    if not ns.cfg.inviteAnywhere then
        local here = C_Map.GetBestMapForUnit("player")
        for i = 1, GetNumSubgroupMembers() do
            local unit = "party" .. i
            local c = find(GetUnitName(unit, true))
            local there = C_Map.GetBestMapForUnit(unit)
            if c and c.state == "joined" and not ns.wanders(c) and here and there and there ~= here then
                c.state = ns.stole(c, ctx) and "stole" or "away"
            end
        end
    end
    local q = ns.promote(customers, now, ctx)
    if q and (UnitIsGroupLeader("player") or not IsInGroup()) then invite(q) end
    ns.updateUI(now)
end

local function openModules()
    local out = {}
    for _, mod in ipairs(ns.active) do
        if ns.open[mod.key] then out[#out + 1] = mod end
    end
    return out
end

local function onChat(msg, sender, nearby, whispered)
    sender = Ambiguate(sender, "none")
    ctx.whispered, ctx.nearby, ctx.zone = whispered, nearby, GetRealZoneText()
    local existing = find(sender)
    if existing then
        local changed = false
        for _, mod in ipairs(ns.active) do
            if mod.merge(existing, msg, ctx, ns.open[mod.key]) then changed = true end
        end
        if changed then ns.refresh() end
        return
    end
    if sender == UnitName("player") or MageShopDB.banned[sender] then return end
    local jobs = {}
    for _, mod in ipairs(openModules()) do
        for _, job in ipairs(mod.jobs(msg, ctx) or {}) do jobs[#jobs + 1] = job end
    end
    if #jobs == 0 then return end
    for _, mod in ipairs(ns.active) do
        local ask = mod.ask and mod.ask(jobs)
        if ask then
            if whispered then ns.whisper(sender, ask) end
            return
        end
    end
    local now = time()
    local c = { name = sender, state = "queued", amount = 0, t = now, msg = msg, jobs = jobs, mats = {} }
    if ns.canInvite(customers, jobs, now, ctx) then
        invite(c)
    elseif whispered then
        customers[#customers + 1] = c
        ns.whisper(sender, ns.cfg.busyMsg)
    else
        return
    end
    ns.refresh()
end

local function itemID(link)
    return link and tonumber(link:match("item:(%d+)"))
end

local function readSlots(info, link)
    local items = {}
    for i = 1, 6 do
        local id = itemID(link(i))
        local _, _, n = info(i)
        if id and n then items[id] = (items[id] or 0) + n end
    end
    return items
end

local function snapshot()
    if not ctx.trader then return end
    ctx.tradeItems = readSlots(GetTradeTargetItemInfo, GetTradeTargetItemLink)
    ctx.givenItems = readSlots(GetTradePlayerItemInfo, GetTradePlayerItemLink)
    ctx.slotItem = GetTradeTargetItemInfo(7) ~= nil
    ns.refresh()
end

local function record()
    snapshot()
    trade.items, trade.given, trade.money = ctx.tradeItems, ctx.givenItems, GetTargetTradeMoney()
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
    MageShopDB.recipes = MageShopDB.recipes or {}
    for k, v in pairs(ns.DEFAULTS) do
        if MageShopDB.cfg[k] == nil then MageShopDB.cfg[k] = v end
    end
    ns.cfg = MageShopDB.cfg
    local frame = ns.frame
    if MageShopDB.width then frame:SetWidth(MageShopDB.width) end
    local pos = MageShopDB.pos
    if pos then
        frame:ClearAllPoints()
        frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    end
    frame:SetShown(ns.cfg.shown)
end

local listener = CreateFrame("Frame")
local moduleEvents = {}

function events.PLAYER_LOGIN()
    ctx.faction = UnitFactionGroup("player")
    local active = {}
    for _, mod in ipairs(ns.modules) do
        if not mod.available or mod.available() then
            active[#active + 1] = mod
            if mod.login then mod.login() end
            for e, h in pairs(mod.events or {}) do
                moduleEvents[e] = moduleEvents[e] or {}
                table.insert(moduleEvents[e], h)
                pcall(listener.RegisterEvent, listener, e)
            end
        end
    end
    ns.active = active
    C_Timer.NewTicker(5, ns.refresh)
    ns.refresh()
end

events.PLAYER_REGEN_ENABLED = function() ns.refresh() end

function events.CHAT_MSG_WHISPER(msg, sender) onChat(msg, sender, true, true) end
function events.CHAT_MSG_SAY(msg, sender) onChat(msg, sender, true, false) end
events.CHAT_MSG_YELL = events.CHAT_MSG_SAY
function events.CHAT_MSG_PARTY(msg, sender)
    local c = find(Ambiguate(sender, "none"))
    if c then onChat(msg, sender, true, true) end
end

function events.CHAT_MSG_CHANNEL(msg, sender, _, channelName)
    onChat(msg, sender, ns.cfg.inviteAnywhere or channelName:find("General") ~= nil, false)
end

function events.CHAT_MSG_SYSTEM(msg)
    local c = find(msg:match(DECLINED) or "")
    if c and c.state == "invited" then finish(c, "no-show") end
    c = find(msg:match(IN_GROUP) or "")
    if c and c.state == "invited" then c.state = "pending" end
    ns.refresh()
end

function events.GROUP_ROSTER_UPDATE()
    if not IsInGroup() then ns.resetStar() end
    local party, now = {}, time()
    for i = 1, GetNumSubgroupMembers() do
        local n = GetUnitName("party" .. i, true)
        if n then party[n] = true end
    end
    for i = #customers, 1, -1 do
        local c = customers[i]
        if party[c.name] then
            if c.state == "invited" or c.state == "pending" or c.state == "queued" then c.state, c.t = "joined", now end
            c.inGroup = true
        elseif c.inGroup then
            finish(c, ns.outcome(c))
        end
    end
    ns.refresh()
end

function events.TRADE_SHOW()
    ctx.trader = GetUnitName("NPC", true)
    trade.trader, trade.items, trade.given, trade.money = ctx.trader, {}, {}, 0
    local c = find(ctx.trader)
    if c then c.enchantCast = nil end
    snapshot()
end

events.TRADE_MONEY_CHANGED = record
events.TRADE_ACCEPT_UPDATE = record
events.TRADE_TARGET_ITEM_CHANGED = snapshot
events.TRADE_PLAYER_ITEM_CHANGED = snapshot

function events.TRADE_CLOSED()
    ctx.trader, ctx.tradeItems, ctx.givenItems, ctx.slotItem = nil, {}, {}, false
    ns.refresh()
end

function events.UI_INFO_MESSAGE(_, msg)
    if msg ~= ERR_TRADE_COMPLETE then return end
    local c = trade.trader and find(trade.trader)
    if not c then return end
    ns.addMats(c, trade.items)
    ns.removeMats(c, trade.given)
    c.amount = c.amount + trade.money
    ns.addProfit(MageShopDB.profit, ns.dayKey(time()), trade.money)
    trade.items, trade.given, trade.money = {}, {}, 0
    for _, mod in ipairs(ns.active) do
        if mod.tradeDone then mod.tradeDone(c, ctx) end
    end
    ns.refresh()
end

function ns.setShown(v)
    if InCombatLockdown() then print("MageShop: can't show or hide the panel in combat.") return end
    ns.cfg.shown = v
    ns.frame:SetShown(v)
end

for e in pairs(events) do listener:RegisterEvent(e) end
listener:SetScript("OnEvent", function(_, e, a, b, ...)
    -- chat text and senders are secret during encounters; they can't be read, so skip them
    if issecretvalue and (issecretvalue(a) or issecretvalue(b)) then return end
    if events[e] then events[e](a, b, ...) end
    for _, h in ipairs(moduleEvents[e] or {}) do h(a, b, ...) end
end)

SLASH_MAGESHOP1 = "/mageshop"
SLASH_MAGESHOP2 = "/ms"
SlashCmdList.MAGESHOP = function(arg)
    if arg == "unpaid" then
        local shown = 0
        for i = #MageShopDB.log, 1, -1 do
            local e = MageShopDB.log[i]
            if e.outcome == "unpaid" and shown < 20 then
                print(date("%m/%d %H:%M", e.t), e.name, e.jobs and table.concat(e.jobs, ", ") or e.dest)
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
        ns.setShown(not ns.frame:IsShown())
    end
end
