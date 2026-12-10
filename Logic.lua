local _, ns = ...
ns = ns or {}

ns.DEFAULTS = {
    minPayment = 0,
    inviteTimeout = 60,
    payTimeout = 90,
    portalSeconds = 60,
    maxCustomers = 4,
    runeWarn = 5,
    soundOnInvite = true,
    inviteAnywhere = false,
    showProfit = true,
    markSelf = true,
    announceCast = true,
    shown = true,
    inviteMsg = "Inviting you for a portal to %s. Please trade me your payment first, then I'll cast it.",
    askMsg = "Inviting you for a portal. Where would you like to go? Please trade me your payment first.",
    partyMsg = "Casting a portal to %s. If you asked for a different city, please wait for yours.",
    paidMsg = "Thanks! Casting your portal to %s now.",
}
ns.cfg = ns.DEFAULTS

ns.DESTS = {
    Alliance = {
        { "Stormwind", 10059, { "sw", "storm", "stormwind" } },
        { "Darnassus", 11419, { "darn", "darna", "darnassus" } },
        { "Exodar", 32266, { "exo", "exodar" } },
        { "Shattrath", 33691, { "shat", "shatt", "shattrath" } },
        { "Ironforge", 11416, { "if", "ironforge" } },
    },
    Horde = {
        { "Orgrimmar", 11417, { "org", "og", "orgri", "orgrimmar" } },
        { "Undercity", 11418, { "uc", "undercity" } },
        { "Thunder Bluff", 11420, { "tb", "thunder", "bluff", "thunderbluff" } },
        { "Silvermoon", 32267, { "smc", "silvermoon" } },
        { "Shattrath", 35717, { "shat", "shatt", "shattrath" } },
    },
}

local PORTAL_WORDS = { "port", "ports", "portal", "portals", "mage", "tele" }
local REQUEST_WORDS = { "port", "ports", "portal", "portals" }
local BUY_WORDS = { "wtb", "lf", "lfm", "need", "want", "buy", "buying", "can", "could", "pls", "plz", "please", "any", "anyone", "sell", "how", "get", "me" }
local SKIP_WORDS = { "wts", "selling", "ty", "thx", "thanks", "thank" }

local function hasAny(words, list)
    for _, w in ipairs(list) do
        if words[w] then return true end
    end
    return false
end

function ns.parse(msg, faction, whispered)
    local words = {}
    local count = 0
    for w in msg:lower():gmatch("%a+") do
        if not words[w] then count = count + 1 end
        words[w] = true
    end
    if hasAny(words, SKIP_WORDS) then return nil end
    if not whispered and not hasAny(words, PORTAL_WORDS) then return nil end
    for _, d in ipairs(ns.DESTS[faction] or {}) do
        for _, k in ipairs(d[3]) do
            if words[k] then return d[1], true end
        end
    end
    if hasAny(words, REQUEST_WORDS) and (hasAny(words, BUY_WORDS) or count == 1) then return nil, true end
end

local ORIGIN_WORDS = { from = true, ["in"] = true, at = true }

function ns.parseRoute(msg, faction, here)
    if not ns.parse(msg, faction, false) then return nil end
    local city = {}
    for _, d in ipairs(ns.DESTS[faction] or {}) do
        for _, k in ipairs(d[3]) do
            if k ~= "if" then city[k] = d[1] end
        end
    end
    local prev, origin, dest = nil, false, nil
    for w in msg:lower():gmatch("%a+") do
        local c = city[w]
        if c == here then
            origin = origin or ORIGIN_WORDS[prev] or dest == nil
        elseif c then
            if dest and dest ~= c then return nil end
            dest = c
        end
        prev = w
    end
    return origin and dest or nil
end

function ns.portalSpell(faction, dest)
    for _, d in ipairs(ns.DESTS[faction] or {}) do
        if d[1] == dest then return d[2] end
    end
end

function ns.portalDest(faction, spellID)
    for _, d in ipairs(ns.DESTS[faction] or {}) do
        if d[2] == spellID then return d[1] end
    end
end

local ACTIVE = { invited = true, pending = true, stole = true, joined = true, away = true, paid = true, ported = true }

function ns.canInvite(customers, dest, now, portalUntil)
    for _, untilT in pairs(portalUntil) do
        if untilT > now then return false end
    end
    local n = 0
    for _, c in ipairs(customers) do
        if ACTIVE[c.state] then
            n = n + 1
            if dest and c.dest == dest then return false end
        end
    end
    return n < ns.cfg.maxCustomers
end

function ns.nextAction(customers, now, portalUntil, isLeader)
    for _, c in ipairs(customers) do
        if c.state == "paid" and c.dest then
            return { macro = "/cast Portal: " .. c.dest, label = "Portal: " .. c.dest }
        end
    end
    for _, c in ipairs(customers) do
        local away = c.state == "away"
        local stole = c.state == "stole"
        local overdue = c.state == "joined" and now - c.t > ns.cfg.payTimeout
        local done = c.state == "ported" and (portalUntil[c.dest] or 0) <= now
        if away or stole or overdue or done then
            local why = away and " (not here)" or stole and " (took portal)" or overdue and " (no pay)" or " (done)"
            if isLeader == false then return { macro = "/leave", label = "Leave group" .. why } end
            return { macro = "/uninvite " .. c.name, label = "Kick " .. c.name .. why }
        end
    end
end

function ns.runeAlert(before, after, threshold)
    return before ~= nil and before > threshold and after <= threshold
end

local date = date or os.date

function ns.dayKey(t)
    return date("%Y-%m-%d", t)
end

function ns.addProfit(profit, day, copper)
    if copper <= 0 then return end
    profit.days[day] = (profit.days[day] or 0) + copper
    profit.total = profit.total + copper
end

function ns.sumDays(profit, now, n)
    local sum = 0
    for k = 0, n - 1 do
        sum = sum + (profit.days[ns.dayKey(now - k * 86400)] or 0)
    end
    return sum
end

function ns.coins(copper)
    return ("%dg %ds %dc"):format(math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

function ns.hasPaid(c)
    return c.amount > 0 and c.amount >= ns.cfg.minPayment
end

function ns.payMark(c)
    if c.state == "left" or c.state == "stole" then return "left" end
    return ns.hasPaid(c) and "paid" or "-"
end

function ns.outcome(c, paid)
    if paid then return "paid" end
    if c.state == "stole" then return "unpaid" end
    if c.state == "away" then return "not-here" end
    if c.removed then return "removed" end
    return "unpaid"
end

return ns
