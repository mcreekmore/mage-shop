local _, ns = ...
ns = ns or {}

ns.DEFAULTS = {
    inviteTimeout = 60,
    payTimeout = 90,
    maxCustomers = 4,
    soundOnInvite = true,
    inviteAnywhere = false,
    showProfit = true,
    markSelf = true,
    shown = true,
    adMsg = "Portals to all cities! Whisper me your city.",
    adChannels = "y, 1",
    busyMsg = "Busy right now. You're next in line, I'll invite you in a minute or so.",
    queueTimeout = 180,
}
ns.cfg = ns.DEFAULTS

ns.modules = {}
ns.active = ns.modules

function ns.register(mod)
    ns.modules[#ns.modules + 1] = mod
    ns.modules[mod.key] = mod
    return mod
end

ns.ACTIVE = { invited = true, pending = true, joined = true, away = true, stole = true }

local function anyJob(c, field, ...)
    for _, job in ipairs(c.jobs) do
        local f = ns.modules[job.module][field]
        if f and f(c, job, ...) then return true end
    end
    return false
end

function ns.addMats(c, items)
    for id, n in pairs(items) do c.mats[id] = (c.mats[id] or 0) + n end
end

function ns.removeMats(c, items)
    for id, n in pairs(items) do
        if c.mats[id] then
            c.mats[id] = c.mats[id] - n
            if c.mats[id] <= 0 then c.mats[id] = nil end
        end
    end
end

function ns.isPaid(c) return anyJob(c, "paid") end
function ns.anyReady(c, ctx) return anyJob(c, "ready", ctx) end
function ns.wanders(c) return anyJob(c, "wanders") end

function ns.allDone(c, now, ctx)
    if #c.jobs == 0 then return false end
    for _, job in ipairs(c.jobs) do
        if not ns.modules[job.module].done(c, job, now, ctx) then return false end
    end
    return true
end

function ns.stole(c, ctx)
    for _, mod in ipairs(ns.active) do
        if mod.stole and mod.stole(c, ctx) then return true end
    end
    return false
end

function ns.canInvite(customers, jobs, now, ctx)
    local n = 0
    for _, c in ipairs(customers) do
        if ns.ACTIVE[c.state] then n = n + 1 end
    end
    if n >= ns.cfg.maxCustomers then return false end
    for _, mod in ipairs(ns.active) do
        if not mod.canInvite(customers, jobs, now, ctx) then return false end
    end
    return true
end

local function allOpen(c)
    for _, job in ipairs(c.jobs) do
        if not ns.open[job.module] then return false end
    end
    return true
end

function ns.promote(customers, now, ctx)
    for i = #customers, 1, -1 do
        local c = customers[i]
        if c.state == "queued" and now - c.t > ns.cfg.queueTimeout and c.amount == 0 and next(c.mats) == nil then
            table.remove(customers, i)
        end
    end
    for _, c in ipairs(customers) do
        if c.state == "queued" and allOpen(c) and ns.canInvite(customers, c.jobs, now, ctx) then return c end
    end
end

function ns.adMacro(msg, channels)
    local lines = {}
    for ch in channels:gmatch("[^,%s]+") do lines[#lines + 1] = "/" .. ch .. " " .. msg end
    return table.concat(lines, "\n")
end

function ns.nextAction(customers, now, isLeader, ctx)
    for _, mod in ipairs(ns.active) do
        local a = mod.cast(customers, now, ctx)
        if a then return a end
    end
    for _, c in ipairs(customers) do
        local away = c.state == "away"
        local stole = c.state == "stole"
        local overdue = c.state == "joined" and now - c.t > ns.cfg.payTimeout and not ns.isPaid(c)
            and not ns.anyReady(c, ctx) and next(c.mats) == nil
        local done = ns.ACTIVE[c.state] and ns.allDone(c, now, ctx)
        if away or stole or overdue or done then
            local why = away and " (not here)" or stole and " (took portal)" or done and " (done)" or " (no pay)"
            if isLeader == false then return { macro = "/leave", label = "Leave group" .. why } end
            return { macro = "/uninvite " .. c.name, label = "Kick " .. c.name .. why }
        end
    end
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

function ns.payMark(c)
    if c.state == "left" or c.state == "stole" then return "left" end
    return ns.isPaid(c) and "paid" or "-"
end

function ns.outcome(c)
    if ns.isPaid(c) then return "paid" end
    if c.state == "stole" then return "unpaid" end
    if c.state == "away" then return "not-here" end
    if c.removed then return "removed" end
    return "unpaid"
end

return ns
