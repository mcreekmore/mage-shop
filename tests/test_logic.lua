local ns = dofile("Logic.lua")

local function eq(got, want, what)
    assert(got == want, ("%s: expected %s, got %s"):format(what, tostring(want), tostring(got)))
end

eq(ns.parse("WTB port to org", "Horde", false), "Orgrimmar", "basic request")
eq(ns.parse("LF mage portal TB", "Horde", false), "Thunder Bluff", "short name")
eq(ns.parse("anyone going to org?", "Horde", false), nil, "public chat needs a portal word")
eq(ns.parse("org pls", "Horde", true), "Orgrimmar", "whisper needs no portal word")
eq(ns.parse("WTS portals to org uc tb", "Horde", false), nil, "other mages selling")
eq(ns.parse("if anyone has a port to darn", "Alliance", false), "Darnassus", "'if' loses to a real city")
eq(ns.parse("wtb port IF", "Alliance", false), "Ironforge", "IF still works alone")
eq(ns.parse("wtb port to org", "Alliance", false), nil, "other faction's city")

local now = 1000
local function c(name, dest, state) return { name = name, dest = dest, state = state, amount = 0, t = now } end

eq(ns.canInvite({ c("a", "Orgrimmar", "joined") }, "Orgrimmar", now, {}), false, "one customer per destination")
eq(ns.canInvite({ c("a", "Orgrimmar", "joined") }, "Thunder Bluff", now, {}), true, "other destinations in parallel")
eq(ns.canInvite({}, "Orgrimmar", now, { Orgrimmar = now + 10 }), false, "wait for the open portal to close")
local full = { c("a", "A", "joined"), c("b", "B", "paid"), c("c", "C", "ported"), c("d", "D", "invited") }
eq(ns.canInvite(full, "E", now, {}), false, "party full")

eq(ns.nextAction({ c("a", "Undercity", "joined"), c("b", "Orgrimmar", "paid") }, now, {}).macro,
    "/cast Portal: Orgrimmar", "cast for the paid customer")
eq(ns.nextAction({ c("a", "Undercity", "joined") }, now, {}), nil, "wait while they pay")
local late = c("a", "Undercity", "joined")
late.t = now - ns.cfg.payTimeout - 1
eq(ns.nextAction({ late }, now, {}).macro, "/uninvite a", "kick non-payer after timeout")
eq(ns.nextAction({ c("a", "Undercity", "away") }, now, {}).label, "Kick a (not here)", "kick players in another zone")
eq(ns.canInvite({ c("a", "Undercity", "away") }, "Undercity", now, {}), false, "away player still holds the slot until kicked")
eq(ns.nextAction({ c("a", "Undercity", "ported") }, now, { Undercity = now + 5 }), nil, "don't kick while portal is up")
eq(ns.nextAction({ c("a", "Undercity", "ported") }, now, { Undercity = now - 1 }).macro, "/uninvite a", "kick once done")



eq(ns.portalSpell("Horde", "Thunder Bluff"), 11420, "TB portal spell id")
eq(ns.portalSpell("Alliance", "Shattrath"), 33691, "faction-specific Shattrath id")
eq(ns.portalDest("Horde", 11417), "Orgrimmar", "cast spell id back to a city")
eq(ns.portalDest("Horde", 133), nil, "non-portal spell")
print("portal id tests passed")

eq(ns.parseRoute("WTB port from uc to org", "Horde", "Undercity"), "Orgrimmar", "from our city")
eq(ns.parseRoute("wtb port to org from uc", "Horde", "Undercity"), "Orgrimmar", "'from' marks the origin even when it's last")
eq(ns.parseRoute("LF port uc to tb", "Horde", "Undercity"), "Thunder Bluff", "our city named first")
eq(ns.parseRoute("wtb port in uc need org", "Horde", "Undercity"), "Orgrimmar", "'in' marks the origin")
eq(ns.parseRoute("WTB port from uc to org", "Horde", "Orgrimmar"), nil, "they're in another city")
eq(ns.parseRoute("wtb port to org", "Horde", "Undercity"), nil, "no origin given")
eq(ns.parseRoute("wtb port to org or uc", "Horde", "Undercity"), nil, "our city only as a second choice")
eq(ns.parseRoute("wtb port from uc to org or tb", "Horde", "Undercity"), nil, "two destinations is ambiguous")
eq(ns.parseRoute("WTS port from uc to org", "Horde", "Undercity"), nil, "other mages selling")
eq(ns.parseRoute("anyone going from uc to org", "Horde", "Undercity"), nil, "no portal word")
print("route tests passed")

local d, asked = ns.parse("wtb port", "Horde", false)
eq(d, nil, "no city named")
eq(asked, true, "but it's still a portal request")
eq(select(2, ns.parse("LF mage for strat", "Horde", false)), nil, "'mage' alone isn't a portal request")
eq(select(2, ns.parse("port pls", "Horde", true)), true, "whisper without a city")
eq(ns.parse("ty for the port to org", "Horde", true), nil, "thank-you whisper")
eq(select(2, ns.parse("ty for the port", "Horde", true)), nil, "thank-you whisper without a city")
local unknown = c("u", nil, "joined")
eq(ns.canInvite({ unknown }, nil, now, {}), true, "several buyers can have no city yet")
eq(ns.canInvite({ unknown }, "Orgrimmar", now, {}), true, "unknown city doesn't block a real one")
local paidUnknown = c("u", nil, "paid")
eq(ns.nextAction({ paidUnknown }, now, {}), nil, "can't cast until they say where")
print("unknown destination tests passed")

eq(ns.runeAlert(6, 5, 5), true, "dropped to the threshold")
eq(ns.runeAlert(5, 4, 5), false, "already low, don't repeat")
eq(ns.runeAlert(nil, 3, 5), false, "first reading at login")
eq(ns.runeAlert(4, 10, 5), false, "restocked")
print("rune tests passed")

local function cust(state, removed) return { state = state, removed = removed } end
eq(ns.outcome(cust("joined", true), false), "removed", "removed before paying")
eq(ns.outcome(cust("paid", true), true), "paid", "removed after paying still counts as paid")
eq(ns.outcome(cust("away"), false), "not-here", "joined from another zone")
eq(ns.outcome(cust("joined"), false), "unpaid", "left without paying")
eq(ns.outcome(cust("ported"), true), "paid", "normal sale")
print("outcome tests passed")

eq(ns.canInvite({ c("a", "Orgrimmar", "pending") }, "Orgrimmar", now, {}), false, "pending holds its destination")
eq(ns.nextAction({ c("a", "Undercity", "ported") }, now, { Undercity = now - 1 }, false).macro, "/leave", "leave their group once done")
eq(ns.nextAction({ c("a", "Undercity", "ported") }, now, { Undercity = now - 1 }, false).label, "Leave group (done)", "leave label")
print("pending tests passed")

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

eq(select(2, ns.parse("is that your port?", "Horde", true)), nil, "question about a portal isn't a request")
eq(select(2, ns.parse("nice port", "Horde", false)), nil, "comment about a portal isn't a request")
eq(select(2, ns.parse("can i get a port", "Horde", true)), true, "asking for a port")
eq(select(2, ns.parse("lf portal", "Horde", false)), true, "lf portal")
eq(select(2, ns.parse("port?", "Horde", true)), true, "bare port whisper")
eq(ns.canInvite({}, nil, now, { Orgrimmar = now + 10 }), false, "no city while a portal is open")
eq(ns.canInvite({}, "Thunder Bluff", now, { Orgrimmar = now + 10 }), false, "nobody new while any portal is open")
print("intent tests passed")

ns.cfg = ns.DEFAULTS
local thief = { name = "t", dest = "Thunder Bluff", state = "stole", amount = 0, t = now }
eq(ns.payMark(thief), "left", "portal thief gets the red x")
eq(ns.outcome(thief, false), "unpaid", "portal thief is logged as unpaid")
eq(ns.nextAction({ thief }, now, {}).label, "Kick t (took portal)", "kick portal thief")
eq(ns.canInvite({ thief }, "Thunder Bluff", now, {}), false, "thief holds the slot until kicked")
print("portal thief tests passed")
