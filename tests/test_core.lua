local ns = dofile("Core/Logic.lua")

local function eq(got, want, what)
    assert(got == want, ("%s: expected %s, got %s"):format(what, tostring(want), tostring(got)))
end

ns.register({
    key = "stub",
    paid = function(c, j) return j.paid end,
    ready = function(c, j) return j.ready end,
    done = function(c, j) return j.done end,
    canInvite = function(customers, jobs) return not jobs[1].blocked end,
    cast = function() end,
})
local now = 1000
local ctx = { now = now }
local function cust(state, opts)
    opts = opts or {}
    return { name = "a", state = state, removed = opts.removed, amount = 0, t = opts.t or now, mats = {}, jobs = { { module = "stub", paid = opts.paid, ready = opts.ready, done = opts.done } } }
end
eq(ns.outcome(cust("joined", { removed = true })), "removed", "removed before paying")
eq(ns.outcome(cust("joined", { removed = true, paid = true })), "paid", "removed after paying still counts as paid")
eq(ns.outcome(cust("away")), "not-here", "joined from another zone")
eq(ns.outcome(cust("joined")), "unpaid", "left without paying")
eq(ns.outcome(cust("joined", { paid = true })), "paid", "normal sale")
eq(ns.outcome(cust("stole")), "unpaid", "thief")
print("outcome tests passed")

local profit = { days = {}, total = 0 }
ns.addProfit(profit, "2026-12-09", 300)
ns.addProfit(profit, "2026-12-09", 200)
ns.addProfit(profit, "2026-12-07", 1000)
ns.addProfit(profit, "2026-12-08", 0)
eq(profit.days["2026-12-09"], 500, "same day adds up")
eq(profit.total, 1500, "total covers every day")
eq(profit.days["2026-12-08"], nil, "zero copper changes nothing")
local noon = os.time({ year = 2026, month = 12, day = 9, hour = 12 })
eq(ns.dayKey(noon), "2026-12-09", "day key")
eq(ns.sumDays(profit, noon, 1), 500, "today only")
eq(ns.sumDays(profit, noon, 2), 500, "missing day counts as 0")
eq(ns.sumDays(profit, noon, 7), 1500, "last 7 days")
eq(ns.coins(12345), "1g 23s 45c", "coin format")
print("profit tests passed")

eq(ns.payMark(cust("joined")), "-", "not paid yet")
eq(ns.payMark(cust("joined", { paid = true })), "paid", "paid")
eq(ns.payMark(cust("left")), "left", "left without paying")
eq(ns.payMark(cust("stole")), "left", "thief")
print("pay mark tests passed")

local c = cust("joined", { t = now - 999 })
eq(ns.nextAction({ c }, now, true, ctx).label, "Kick a (no pay)", "nothing traded after timeout")
ns.addMats(c, { [123] = 2 })
ns.addMats(c, { [123] = 3, [456] = 1 })
eq(c.mats[123], 5, "mats add up across trades and slots")
eq(ns.nextAction({ c }, now, true, ctx), nil, "partial mats aren't kicked")
ns.removeMats(c, { [123] = 9 })
eq(c.mats[123], nil, "giving back more than they traded clears the entry")
ns.removeMats(c, { [456] = 1, [789] = 4 })
eq(next(c.mats), nil, "all given back")
c.jobs[1].ready = true
eq(ns.nextAction({ c }, now, true, ctx), nil, "a ready job isn't overdue")
c.jobs[1].ready, c.jobs[1].done = nil, true
eq(ns.nextAction({ c }, now, true, ctx).label, "Kick a (done)", "all jobs done")
eq(ns.nextAction({ c }, now, false, ctx).macro, "/leave", "leave when not leader")
eq(ns.allDone({ jobs = {} }, now, ctx), false, "no jobs is not done")
eq(ns.isPaid(cust("joined", { paid = true })), true, "isPaid")
eq(ns.anyReady(cust("joined", { ready = true }), ctx), true, "anyReady")
eq(ns.canInvite({}, { { module = "stub" } }, now, ctx), true, "stub allows")
eq(ns.canInvite({}, { { module = "stub", blocked = true } }, now, ctx), false, "any module can block")
local four = { cust("joined"), cust("invited"), cust("pending"), cust("away") }
eq(ns.canInvite(four, { { module = "stub" } }, now, ctx), false, "party cap")
four[4].state = "left"
eq(ns.canInvite(four, { { module = "stub" } }, now, ctx), true, "left customers don't count")
eq(ns.wanders(cust("joined")), false, "stub has no wanders")
eq(ns.stole(cust("joined"), ctx), false, "stub has no stole")
print("job tests passed")

eq(ns.adMacro("hi", "y, 1"), "/y hi\n/1 hi", "one line per channel")
eq(ns.adMacro("hi", "y,1  2"), "/y hi\n/1 hi\n/2 hi", "commas or spaces")
eq(ns.adMacro("hi", ""), "", "no channels")

local function queued(name, t, blocked)
    return { name = name, state = "queued", amount = 0, t = t, mats = {}, jobs = { { module = "stub", blocked = blocked } } }
end
ns.open = { stub = true }
local list = { queued("old", now - 181), queued("a", now - 10, true), queued("b", now - 5) }
eq(ns.promote(list, now, ctx).name, "b", "skips expired and blocked, takes the next in line")
eq(#list, 2, "expired spot removed")
eq(list[1].name, "a", "blocked buyer keeps their spot")
eq(ns.promote({ queued("x", now - 181) }, now, ctx), nil, "expired buyer is never promoted")
local full = { cust("joined"), cust("joined"), cust("joined"), cust("joined"), queued("q", now) }
eq(ns.promote(full, now, ctx), nil, "full shop holds the queue")
eq(ns.canInvite({ queued("q", now), queued("r", now), queued("s", now), queued("t", now) }, { { module = "stub" } }, now, ctx), true, "queued buyers don't count toward the cap")
print("queue tests passed")

ns.open = {}
eq(ns.promote({ queued("c", now) }, now, ctx), nil, "closed shop doesn't invite the queue")
ns.open = { stub = true }
local paidQ = queued("p", now - 181)
paidQ.amount = 100
local keep = { paidQ }
eq(ns.promote(keep, now, ctx).name, "p", "a buyer who paid while queued keeps their spot")
print("queue guard tests passed")
