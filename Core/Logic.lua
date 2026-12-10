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
}
ns.cfg = ns.DEFAULTS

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
