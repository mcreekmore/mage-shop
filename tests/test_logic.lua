-- Run from the addon folder: lua tests/test_logic.lua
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
