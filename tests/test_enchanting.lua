local ns = dofile("Core/Logic.lua")
loadfile("Enchanting/Logic.lua")("MageShop", ns)
loadfile("Portals/Logic.lua")("MageShop", ns)

local function eq(got, want, what)
    assert(got == want, ("%s: expected %s, got %s"):format(what, tostring(want), tostring(got)))
end

local E = ns.enchant
local now = 1000
local DUST, ESSENCE, SHARD, ORB, WAND, CORE = 1, 2, 3, 4, 5, 6
local recipes = {
    ["Enchant Bracer - Minor Strength"] = { icon = 1, reagents = { [DUST] = 5 }, names = { [DUST] = "Strange Dust" } },
    ["Enchant Bracer - Superior Strength"] = { icon = 1, reagents = { [DUST] = 6, [CORE] = 6 }, names = { [DUST] = "Strange Dust", [CORE] = "Core" } },
    ["Enchant Boots - Minor Agility"] = { icon = 1, reagents = { [DUST] = 6, [ESSENCE] = 2 }, names = { [DUST] = "Strange Dust", [ESSENCE] = "Essence" } },
    ["Enchant Boots - Lesser Agility"] = { icon = 1, reagents = { [WAND] = 1, [ESSENCE] = 1 }, names = { [WAND] = "Wand", [ESSENCE] = "Essence" } },
    ["Enchant Weapon - Crusader"] = { icon = 1, reagents = { [SHARD] = 4, [ORB] = 2 }, names = { [SHARD] = "Large Brilliant Shard", [ORB] = "Righteous Orb" } },
    ["Enchant 2H Weapon - Major Intellect"] = { icon = 1, reagents = { [SHARD] = 12 }, names = { [SHARD] = "Large Brilliant Shard" } },
}

local function ctxWith(t)
    local x = { now = now, faction = "Horde", portalUntil = {}, sellable = function(d) return d end, tradeItems = {}, recipes = recipes, slotItem = false }
    for k, v in pairs(t) do x[k] = v end
    return x
end
local near = ctxWith({ nearby = true })
local nearWhisper = ctxWith({ nearby = true, whispered = true })
local far = ctxWith({ nearby = false })
local function newCustomer(jobs, name) return { name = name or "c", state = "joined", amount = 0, t = now, jobs = jobs, mats = {} } end

eq(E.jobs("LF enchanter", near), nil, "generic request ignored")
eq(E.jobs("any chanters?", nearWhisper), nil, "generic whisper ignored")
eq(E.jobs("lf chanter crusader", far), nil, "not nearby")
eq(E.jobs("WTS enchants crusader", near), nil, "seller")
eq(E.jobs("ty for the crusader", nearWhisper), nil, "thank you")
eq(E.jobs("crusader", near), nil, "public chat needs an enchanter word")
eq(E.jobs("lf chanter crusader", near)[1].recipe, "Enchant Weapon - Crusader", "nickname")
eq(#E.jobs("ench agi boots", near)[1].candidates, 2, "ambiguous boots")
eq(E.jobs("ench agi boots", near)[1].recipe, nil, "ambiguous has no recipe yet")
eq(E.jobs("ench lesser agi boots", near)[1].recipe, "Enchant Boots - Lesser Agility", "rank narrows")
eq(#E.jobs("ench crusader and agi boots", near), 2, "two enchants, two jobs")
eq(E.jobs("ench weapon int", near), nil, "weapon doesn't match 2H")
eq(E.jobs("ench 2h int", near)[1].recipe, "Enchant 2H Weapon - Major Intellect", "2h")
eq(E.jobs("ench boots", near), nil, "slot without a stat isn't specific")
eq(E.jobs("ench 15 agi gloves", near), nil, "nickname for a recipe we don't know")
eq(E.jobs("crusader pls", nearWhisper)[1].recipe, "Enchant Weapon - Crusader", "whisper needs no enchanter word")
eq(E.jobs("ench crusader", ctxWith({ nearby = true, recipes = {} })), nil, "no recipes scanned")
eq(E.jobs("ench crusader", near)[1].status, "waiting", "new job waits")
print("enchant matching tests passed")

local c = newCustomer(E.jobs("ench crusader", near))
eq(E.merge(c, "crusader pls", near, true), false, "repeat ignored")
eq(#c.jobs, 1, "still one job")
eq(E.merge(c, "and str bracers", near, false), false, "closed store adds nothing")
local b = newCustomer(E.jobs("ench agi boots", near))
eq(E.merge(b, "ench agi boots", near, true), false, "same candidates ignored")
eq(E.merge(b, "lesser agi boots", near, false), true, "follow-up settles candidates")
eq(b.jobs[1].recipe, "Enchant Boots - Lesser Agility", "settled recipe")
eq(b.jobs[1].candidates, nil, "candidates cleared")
eq(E.merge(b, "and crusader", near, true), true, "adds a second enchant")
eq(#b.jobs, 2, "two jobs")
local p = newCustomer(E.jobs("ench agi boots", near))
E.pick(p.jobs[1], "Enchant Boots - Minor Agility")
eq(p.jobs[1].recipe, "Enchant Boots - Minor Agility", "pick")
eq(E.jobLabel(p.jobs[1]), "Minor Agility", "label")
eq(E.jobLabel(E.jobs("ench agi boots", near)[1]), "Boots enchant", "candidate label")
print("enchant merge tests passed")

eq(E.ready(c, c.jobs[1], near), false, "no mats yet")
ns.addMats(c, { [SHARD] = 4, [ORB] = 1 })
eq(E.needs(c, c.jobs[1], near)[ORB], 1, "still missing one orb")
local live = ctxWith({ nearby = true, trader = c.name, tradeItems = { [ORB] = 1 }, slotItem = true })
eq(E.ready(c, c.jobs[1], live), true, "mats in the open trade count")
local other = ctxWith({ nearby = true, trader = "someone", tradeItems = { [ORB] = 1 }, slotItem = true })
eq(E.ready(c, c.jobs[1], other), false, "someone else's trade doesn't count")
eq(ns.nextAction({ c }, now, true, live).macro, E.macro("Enchant Weapon - Crusader"), "big button casts for the trader")
eq(ns.nextAction({ c }, now, true, live).label, "Crusader", "big button label")
local noItem = ctxWith({ nearby = true, trader = c.name, tradeItems = { [ORB] = 1 }, slotItem = false })
eq(ns.nextAction({ c }, now, true, noItem), nil, "no item in the slot yet")
eq(E.macro("Enchant Weapon - Crusader"), "/cast Enchant Weapon - Crusader\n/click TradeRecipientItem7ItemButton", "macro")
ns.addMats(c, { [ORB] = 1, [DUST] = 3 })
eq(E.finish(c, "Enchant Weapon - Crusader").status, "done", "trade completed after cast")
eq(E.finish(c, "Enchant Weapon - Crusader"), nil, "nothing left to finish")
eq(E.ready(c, c.jobs[1], near), false, "done job isn't ready")
eq(E.extra(c, near)[DUST], 3, "surplus shows")
eq(E.extra(c, near)[SHARD], nil, "used mats aren't surplus")
eq(ns.isPaid(c), true, "a done enchant counts as paid")
eq(ns.allDone(c, now, near), false, "not done while surplus is owed")
eq(ns.nextAction({ c }, now, true, near), nil, "no kick while surplus is owed")
ns.removeMats(c, E.owed(c, near))
eq(ns.allDone(c, now, near), true, "all done")
eq(ns.nextAction({ c }, now, true, near).label, "Kick c (done)", "kick when done")
print("enchant mats tests passed")

local two = newCustomer({ { module = "enchanting", recipe = "Enchant Bracer - Minor Strength", status = "waiting" },
    { module = "enchanting", recipe = "Enchant Boots - Minor Agility", status = "waiting" } })
ns.addMats(two, { [DUST] = 6, [ESSENCE] = 2 })
eq(E.ready(two, two.jobs[1], near), true, "bracer covered alone")
eq(E.ready(two, two.jobs[2], near), true, "boots covered alone")
E.finish(two, "Enchant Bracer - Minor Strength")
eq(E.ready(two, two.jobs[2], near), false, "boots gray after bracer used the dust")
eq(E.owed(two, near)[DUST], 1, "owed is traded minus done")
eq(E.owed(two, near)[ESSENCE], 2, "owed essence")
eq(E.owed(two, live)[ORB], nil, "owed ignores the open trade")
ns.removeMats(two, E.owed(two, near))
eq(next(E.owed(two, near)), nil, "nothing owed after returning")
eq(E.ready(two, two.jobs[2], near), false, "returned mats leave the job gray")
local cancel = newCustomer(E.jobs("ench crusader", near))
ns.addMats(cancel, { [SHARD] = 2 })
eq(E.owed(cancel, near)[SHARD], 2, "cancelled order owes everything")
eq(E.canInvite({}, {}, now, near), true, "enchanting never blocks invites")
print("enchant ledger tests passed")

local more = {
    ["Enchant Gloves - Greater Agility"] = { icon = 1, reagents = { [DUST] = 1 }, names = {} },
    ["Enchant Gloves - Superior Agility"] = { icon = 1, reagents = { [DUST] = 1 }, names = {} },
    ["Enchant Weapon - Agility"] = { icon = 1, reagents = { [DUST] = 1 }, names = {} },
    ["Enchant 2H Weapon - Agility"] = { icon = 1, reagents = { [DUST] = 1 }, names = {} },
}
local wide = ctxWith({ nearby = true, recipes = more })
local j = E.jobs("ench 15 agi gloves", wide)
eq(#j, 1, "nickname and slot+stat agree: one job")
eq(j[1].recipe, "Enchant Gloves - Superior Agility", "nickname wins")
j = E.jobs("ench weapon 15 agi", wide)
eq(#j, 1, "nickname for another slot is skipped")
eq(j[1].recipe, "Enchant Weapon - Agility", "weapon agility")
j = E.jobs("enchant 2h weapon agi", wide)
eq(#j, 1, "2h weapon isn't also a 1h weapon")
eq(j[1].recipe, "Enchant 2H Weapon - Agility", "2h agility")
print("enchant overlap tests passed")

local withId = { ["Enchant Weapon - Crusader"] = { id = 20034, icon = 1, reagents = { [SHARD] = 4, [ORB] = 2 }, names = {} } }
local k = newCustomer({ { module = "enchanting", recipe = "Enchant Weapon - Crusader", status = "waiting" } })
ns.addMats(k, { [SHARD] = 4, [ORB] = 2 })
local open = ctxWith({ recipes = withId, trader = k.name, slotItem = true, craftOpen = true })
eq(E.macro("Enchant Weapon - Crusader", 20034), "/run C_TradeSkillUI.CraftRecipe(20034, 1)\n/click TradeRecipientItem7ItemButton", "macro by recipe id")
eq(ns.nextAction({ k }, now, true, open).macro, E.macro("Enchant Weapon - Crusader", 20034), "big button crafts by id")
eq(ns.nextAction({ k }, now, true, ctxWith({ recipes = withId, trader = k.name, slotItem = true, craftOpen = false })), nil, "no cast while the enchanting window is closed")
print("enchant craft window tests passed")
