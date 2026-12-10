local ns = dofile("Core/Logic.lua")
loadfile("Portals/Logic.lua")("MageShop", ns)

local function eq(got, want, what)
    assert(got == want, ("%s: expected %s, got %s"):format(what, tostring(want), tostring(got)))
end

local function cust(state, removed) return { state = state, removed = removed } end
eq(ns.outcome(cust("joined", true), false), "removed", "removed before paying")
eq(ns.outcome(cust("paid", true), true), "paid", "removed after paying still counts as paid")
eq(ns.outcome(cust("away"), false), "not-here", "joined from another zone")
eq(ns.outcome(cust("joined"), false), "unpaid", "left without paying")
eq(ns.outcome(cust("ported"), true), "paid", "normal sale")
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

ns.cfg = { minPayment = 100 }
eq(ns.payMark({ state = "joined", amount = 0 }), "-", "not paid yet")
eq(ns.payMark({ state = "joined", amount = 50 }), "-", "below minimum")
eq(ns.payMark({ state = "paid", amount = 100 }), "paid", "paid")
eq(ns.payMark({ state = "left", amount = 50 }), "left", "left without paying")
ns.cfg = ns.DEFAULTS
print("pay mark tests passed")
