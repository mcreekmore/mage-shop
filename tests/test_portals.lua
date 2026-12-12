local ns = dofile("Core/Logic.lua")
loadfile("Portals/Logic.lua")("MageShop", ns)

local function eq(got, want, what)
    assert(got == want, ("%s: expected %s, got %s"):format(what, tostring(want), tostring(got)))
end

eq(ns.portal.parse("WTB port to org", "Horde", false), "Orgrimmar", "basic request")
eq(ns.portal.parse("LF mage portal TB", "Horde", false), "Thunder Bluff", "short name")
eq(ns.portal.parse("anyone going to org?", "Horde", false), nil, "public chat needs a portal word")
eq(ns.portal.parse("org pls", "Horde", true), "Orgrimmar", "whisper needs no portal word")
eq(ns.portal.parse("WTS portals to org uc tb", "Horde", false), nil, "other mages selling")
eq(ns.portal.parse("if anyone has a port to darn", "Alliance", false), "Darnassus", "'if' loses to a real city")
eq(ns.portal.parse("wtb port IF", "Alliance", false), "Ironforge", "IF still works alone")
eq(ns.portal.parse("wtb port to org", "Alliance", false), nil, "other faction's city")

local now = 1000
local P = ns.portal
local function cust(name, dest, state, status)
    return { name = name, state = state, amount = 0, t = now, mats = {}, jobs = { { module = "portals", dest = dest, status = status or "waiting" } } }
end
local function pj(dest) return { module = "portals", dest = dest, status = "waiting" } end
local function ctx() return { now = now, faction = "Horde", portalUntil = {}, sellable = function(d) return d end, tradeItems = {}, recipes = {} } end
local function ctxWith(t)
    local x = ctx()
    for k, v in pairs(t) do x[k] = v end
    return x
end
local function pu(t) return ctxWith({ portalUntil = t }) end

eq(ns.canInvite({ cust("a", "Orgrimmar", "joined") }, { pj("Orgrimmar") }, now, ctx()), false, "one customer per destination")
eq(ns.canInvite({ cust("a", "Orgrimmar", "joined") }, { pj("Thunder Bluff") }, now, ctx()), true, "other destinations in parallel")
eq(ns.canInvite({}, { pj("Orgrimmar") }, now, pu({ Orgrimmar = now + 10 })), false, "wait for the open portal to close")
local full = { cust("a", "A", "joined"), cust("b", "B", "joined", "paid"), cust("c", "C", "joined", "ported"), cust("d", "D", "invited") }
eq(ns.canInvite(full, { pj("E") }, now, ctx()), false, "party full")

eq(ns.nextAction({ cust("a", "Undercity", "joined"), cust("b", "Orgrimmar", "joined", "paid") }, now, true, ctx()).macro,
    "/cast Portal: Orgrimmar", "cast for the paid customer")
eq(ns.nextAction({ cust("a", "Undercity", "joined") }, now, true, ctx()), nil, "wait while they pay")
local late = cust("a", "Undercity", "joined")
late.t = now - ns.cfg.payTimeout - 1
eq(ns.nextAction({ late }, now, true, ctx()).macro, "/uninvite a", "kick non-payer after timeout")
late.amount = 1
ns.cfg = setmetatable({ minPayment = 100 }, { __index = ns.DEFAULTS })
eq(ns.nextAction({ late }, now, true, ctx()).macro, "/uninvite a", "underpaid portal customer is still kicked")
ns.cfg = ns.DEFAULTS
eq(ns.nextAction({ cust("a", "Undercity", "away") }, now, true, ctx()).label, "Kick a (not here)", "kick players in another zone")
eq(ns.canInvite({ cust("a", "Undercity", "away") }, { pj("Undercity") }, now, ctx()), false, "away player still holds the slot until kicked")
eq(ns.nextAction({ cust("a", "Undercity", "joined", "ported") }, now, true, pu({ Undercity = now + 5 })), nil, "don't kick while portal is up")
eq(ns.nextAction({ cust("a", "Undercity", "joined", "ported") }, now, true, pu({ Undercity = now - 1 })).macro, "/uninvite a", "kick once done")

eq(ns.portal.spell("Horde", "Thunder Bluff"), 11420, "TB portal spell id")
eq(ns.portal.spell("Alliance", "Shattrath"), 33691, "faction-specific Shattrath id")
eq(ns.portal.dest("Horde", 11417), "Orgrimmar", "cast spell id back to a city")
eq(ns.portal.dest("Horde", 133), nil, "non-portal spell")
print("portal id tests passed")

eq(ns.portal.parseRoute("WTB port from uc to org", "Horde", "Undercity"), "Orgrimmar", "from our city")
eq(ns.portal.parseRoute("wtb port to org from uc", "Horde", "Undercity"), "Orgrimmar", "'from' marks the origin even when it's last")
eq(ns.portal.parseRoute("LF port uc to tb", "Horde", "Undercity"), "Thunder Bluff", "our city named first")
eq(ns.portal.parseRoute("wtb port in uc need org", "Horde", "Undercity"), "Orgrimmar", "'in' marks the origin")
eq(ns.portal.parseRoute("WTB port from uc to org", "Horde", "Orgrimmar"), nil, "they're in another city")
eq(ns.portal.parseRoute("wtb port to org", "Horde", "Undercity"), nil, "no origin given")
eq(ns.portal.parseRoute("wtb port to org or uc", "Horde", "Undercity"), nil, "our city only as a second choice")
eq(ns.portal.parseRoute("wtb port from uc to org or tb", "Horde", "Undercity"), nil, "two destinations is ambiguous")
eq(ns.portal.parseRoute("WTS port from uc to org", "Horde", "Undercity"), nil, "other mages selling")
eq(ns.portal.parseRoute("anyone going from uc to org", "Horde", "Undercity"), nil, "no portal word")
eq(ns.portal.parseRoute("WTB Port to UC from ORG", "Horde", "Undercity"), nil, "our city is where they want to go")
eq(ns.portal.parseRoute("wtb port to uc", "Horde", "Undercity"), nil, "our city as the destination")
print("route tests passed")

local d, asked = ns.portal.parse("wtb port", "Horde", false)
eq(d, nil, "no city named")
eq(asked, true, "but it's still a portal request")
eq(select(2, ns.portal.parse("LF mage for strat", "Horde", false)), nil, "'mage' alone isn't a portal request")
eq(select(2, ns.portal.parse("port pls", "Horde", true)), true, "whisper without a city")
eq(ns.portal.parse("ty for the port to org", "Horde", true), nil, "thank-you whisper")
eq(select(2, ns.portal.parse("ty for the port", "Horde", true)), nil, "thank-you whisper without a city")
local unknown = cust("u", nil, "joined")
eq(ns.canInvite({ unknown }, { pj(nil) }, now, ctx()), true, "several buyers can have no city yet")
eq(ns.canInvite({ unknown }, { pj("Orgrimmar") }, now, ctx()), true, "unknown city doesn't block a real one")
local paidUnknown = cust("u", nil, "joined", "paid")
eq(ns.nextAction({ paidUnknown }, now, true, ctx()), nil, "can't cast until they say where")
print("unknown destination tests passed")

eq(ns.portal.runeAlert(6, 5, 5), true, "dropped to the threshold")
eq(ns.portal.runeAlert(5, 4, 5), false, "already low, don't repeat")
eq(ns.portal.runeAlert(nil, 3, 5), false, "first reading at login")
eq(ns.portal.runeAlert(4, 10, 5), false, "restocked")
print("rune tests passed")


eq(ns.canInvite({ cust("a", "Orgrimmar", "pending") }, { pj("Orgrimmar") }, now, ctx()), false, "pending holds its destination")
eq(ns.nextAction({ cust("a", "Undercity", "joined", "ported") }, now, false, pu({ Undercity = now - 1 })).macro, "/leave", "leave their group once done")
eq(ns.nextAction({ cust("a", "Undercity", "joined", "ported") }, now, false, pu({ Undercity = now - 1 })).label, "Leave group (done)", "leave label")
print("pending tests passed")



eq(select(2, ns.portal.parse("is that your port?", "Horde", true)), nil, "question about a portal isn't a request")
eq(select(2, ns.portal.parse("nice port", "Horde", false)), nil, "comment about a portal isn't a request")
eq(select(2, ns.portal.parse("can i get a port", "Horde", true)), true, "asking for a port")
eq(select(2, ns.portal.parse("lf portal", "Horde", false)), true, "lf portal")
eq(select(2, ns.portal.parse("port?", "Horde", true)), true, "bare port whisper")
eq(ns.canInvite({}, { pj(nil) }, now, pu({ Orgrimmar = now + 10 })), false, "no city while a portal is open")
eq(ns.canInvite({}, { pj("Thunder Bluff") }, now, pu({ Orgrimmar = now + 10 })), false, "nobody new while any portal is open")
print("intent tests passed")

ns.cfg = ns.DEFAULTS
local thief = cust("t", "Thunder Bluff", "stole")
eq(ns.payMark(thief), "left", "portal thief gets the red x")
eq(ns.outcome(thief), "unpaid", "portal thief is logged as unpaid")
eq(ns.nextAction({ thief }, now, true, ctx()).label, "Kick t (took portal)", "kick portal thief")
eq(ns.canInvite({ thief }, { pj("Thunder Bluff") }, now, ctx()), false, "thief holds the slot until kicked")
print("portal thief tests passed")

eq(P.jobs("wtb port to org", ctxWith({ zone = "Undercity", nearby = true }))[1].dest, "Orgrimmar", "nearby request makes a portal job")
eq(P.jobs("wtb port", ctxWith({ zone = "Undercity", nearby = true }))[1].dest, nil, "no city still makes a where? job")
eq(P.jobs("wtb port from uc to org", ctxWith({ zone = "Undercity", nearby = false }))[1].dest, "Orgrimmar", "trade route ignores nearby")
eq(P.jobs("wtb port to org", ctxWith({ zone = "Undercity", nearby = false })), nil, "far away without a route")
eq(P.jobs("wtb port to org", ctxWith({ zone = "Undercity", nearby = true, sellable = function() end }))[1].dest, nil, "city we can't sell asks where, as before")
local w = cust("w", nil, "joined")
eq(P.merge(w, "org pls", ctx()), true, "follow-up changes something")
eq(w.jobs[1].dest, "Orgrimmar", "follow-up fills the city")
eq(P.merge(w, "tb pls", ctx()), false, "city already known")
local e = { name = "e", state = "joined", amount = 0, t = now, mats = {}, jobs = {} }
eq(P.merge(e, "can i also get a port to tb", ctx()), false, "store closed: no new job")
P.merge(e, "can i also get a port to tb", ctx(), true)
eq(e.jobs[1] and e.jobs[1].dest, "Thunder Bluff", "adds a portal job when there was none")
local p = cust("p", "Orgrimmar", "joined", "ported")
eq(ns.wanders(p), true, "paid portal customer may leave the zone")
eq(ns.wanders(cust("q", "Orgrimmar", "joined")), false, "unpaid customer may not")
local open = pu({ Orgrimmar = now + 10 })
eq(ns.stole(cust("s", "Undercity", "joined"), open), true, "unpaid while a portal is up")
eq(ns.stole(cust("ok", "Orgrimmar", "joined", "paid"), open), false, "paid customer didn't steal")
eq(ns.stole(cust("s", "Undercity", "joined"), ctx()), false, "no portal up")
local payer = cust("m", "Undercity", "joined")
payer.amount = 500
eq(P.onTrade(payer), "Undercity", "trade marks the job paid")
eq(payer.jobs[1].status, "paid", "status paid")
eq(P.onTrade(payer), nil, "already paid")
local where = cust("n", nil, "joined")
where.amount = 1
eq(P.onTrade(where), "your city", "paid before naming a city")
local casting = { cust("x", "Orgrimmar", "joined", "paid"), cust("y", "Undercity", "joined", "paid") }
eq(P.onCast(casting, 11417, ctx()), "Orgrimmar", "cast maps to a city")
eq(casting[1].jobs[1].status, "ported", "paid job ported")
eq(casting[2].jobs[1].status, "paid", "other city untouched")
eq(P.onCast(casting, 133, ctx()), nil, "not a portal")
eq(P.jobLabel(pj("Orgrimmar")), "Orgrimmar", "label")
eq(P.jobLabel(pj(nil)), "where?", "label without a city")
print("portal module tests passed")
local late = cust("z", "Orgrimmar", "stole")
late.amount = 500
eq(P.onTrade(late), nil, "a portal thief paying later doesn't get marked paid")
eq(late.jobs[1].status, "waiting", "still waiting")
local gone = cust("g", "Orgrimmar", "away")
gone.amount = 500
eq(P.onTrade(gone), nil, "away customer isn't marked paid")
print("late payer tests passed")

eq(P.ask({ { module = "portals" } }), ns.cfg.askMsg, "no city asks where")
eq(P.ask({ { module = "enchanting" }, { module = "portals" } }), ns.cfg.askMsg, "mixed request without a city still asks")
eq(P.ask({ { module = "portals", dest = "Orgrimmar" } }), nil, "city named, no ask")

local q = cust("q", "Orgrimmar", "queued")
eq(P.merge(q, "actually uc", ctxWith({}), true), true, "queued buyer can change city")
eq(q.jobs[1].dest, "Undercity", "new city stored")
local j = cust("j", "Orgrimmar", "joined")
eq(P.merge(j, "uc", ctxWith({}), true), false, "invited buyer's city is fixed")
print("ask and queued merge tests passed")

local paidQueued = cust("pq", "Orgrimmar", "queued")
paidQueued.amount = 100
eq(P.onTrade(paidQueued), "Orgrimmar", "paying while queued counts")
eq(P.OLD_DEFAULTS.askMsg, "Inviting you for a portal. Where would you like to go? Please trade me your payment first.", "old ask text is migrated")
print("queued payment tests passed")
