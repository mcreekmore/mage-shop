# Enchanting and Modular Core Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Split MageShop into a core plus Portals and Enchanting modules, and sell enchants with per-customer job buttons that light up once the customer has traded the mats.

**Architecture:** Every file shares the addon namespace `ns`. Each `Logic.lua` is pure Lua that registers a module table with the core (`ns.register`). The module's WoW file then adds the parts that need the game API (buttons, events, availability) to that same table. Customers hold a list of jobs, and the core asks the modules about each job.

**Tech Stack:** WoW Lua 5.1 addon API, client 1.60.1 (interfaces in `MageShop.toc`). Tests run in plain Lua: `lua tests/test_core.lua && lua tests/test_portals.lua && lua tests/test_enchanting.lua` from the repo root.

**Spec:** `docs/superpowers/specs/2026-12-10-enchanting-and-modules-design.md`

## Global Constraints

- No code comments (user rule).
- Lua 5.1 only in addon files. The local test Lua is 5.5, so don't use `goto`, `//`, `utf8`, or integer-only behavior.
- Protected actions (cast, uninvite, leave) only go through secure buttons with `macrotext`. Never set secure attributes in combat (`InCombatLockdown()`). Create all secure buttons at load time, never later.
- Prefer `C_*` APIs with fallbacks to the old global, as the code does now. `GetSpellInfo` is gone on this client.
- Saved settings keep their key names. `MageShopDB` keeps `cfg`, `log`, `profit`, `banned`, `pos`, `width`, and gains `recipes`.
- Each `Logic.lua` starts with `local _, ns = ...` / `ns = ns or {}` and must not call any WoW API, so tests can load it with `loadfile(path)("MageShop", ns)`.
- Leave `Debug.lua` alone.
- Branch: `enchanting-modules`.

## Review Focus

1. A paid portal customer who zones out through their own portal must not be marked away or stole. The state moves onto the job in Task 2, and this breaks easily. The test is in Task 2.
2. If a trade is cancelled after the enchant was cast on the slot, the job must stay waiting and the mats must stay in the ledger. The test is in Task 4 (`E.finish` is only called on trade completion), and the wiring is checked in Task 5.
3. The same mat split across several trade slots must add up, and the item in slot 7 must never count as mats. The test is in Task 2 (`ns.addMats`), and the wiring is checked in Task 3.
4. Enchanting must stay quiet when recipes haven't been scanned on this character, or when the character has no Enchanting at all. It must not throw errors, invite anyone, or show a store button. The tests are in Task 4, and the in-game check is in Task 5.
5. Opening or closing a store, or picking an enchant candidate, during combat must not touch secure attributes. Today's guard in `updateUI` has to cover the new job buttons. This is checked in game in Tasks 3 and 5.

---

### Task 0: In-game spike (the user runs it)

This checks the three things the spec says must be verified first. If check 1 fails, stop and go back to the design.

**Files:**
- Modify: `docs/superpowers/specs/2026-12-10-enchanting-and-modules-design.md` (record the results under "Must verify on the client")

- [ ] **Step 1: Trade-slot cast.** Open a trade with an alt or a friend, and have them put a bracer in "will not be traded". Run a macro containing:
```
/cast Enchant Bracer - Minor Health
/click TradeRecipientItem7ItemButton
```
Expected: the trade window shows the enchant pending on their item. Use any bracer enchant you know.

- [ ] **Step 2: Craft API.** With the enchanting window open, run:
```
/run print(GetNumCrafts and GetNumCrafts(), GetCraftInfo and GetCraftInfo(1), GetCraftIcon and GetCraftIcon(1), GetCraftNumReagents and GetCraftNumReagents(1), GetCraftReagentInfo and GetCraftReagentInfo(1,1), GetCraftReagentItemLink and GetCraftReagentItemLink(1,1))
```
Expected: a count, an enchant name, an icon, a reagent count, the reagent name and count, and an item link. If this prints nils, run the same calls with `GetNumTradeSkills`/`GetTradeSkillInfo`/`GetTradeSkillIcon`/`GetTradeSkillNumReagents`/`GetTradeSkillReagentInfo`/`GetTradeSkillReagentItemLink`, and record which set works.

- [ ] **Step 3: Mats on cancel.** Note your reagent count, cast onto the trade slot as in Step 1, then cancel the trade. Expected: reagent count unchanged.

- [ ] **Step 4: Spell name lookup.** `/run print(C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(7418))`. Expected: `Enchant Bracer - Minor Health`. Record the result, since Task 5 uses it to map a cast spell ID to a recipe name.

- [ ] **Step 5: Return fill.** In a trade, with a stack of 20 Strange Dust in bag 0 slot 1, run `/run C_Container.SplitContainerItem(0,1,3) ClickTradeButton(1)`. Expected: 3 dust in your trade slot 1. If `C_Container` is missing, try the global `SplitContainerItem`. Record which works; if neither, returns are tracking-only (Task 5 skips the button fill and the row just lists what's owed).

- [ ] **Step 6: Record and commit.** Write the five results into the spec and commit with the message `Record client checks for enchanting`.

---

### Task 1: Move portal logic into `Portals/Logic.lua`

This is a pure move with no behavior change. The addon still works in game afterwards.

**Files:**
- Create: `Core/Logic.lua` (from `Logic.lua`: `DEFAULTS` minus the portal keys, `cfg`, `dayKey`, `addProfit`, `sumDays`, `coins`, `hasPaid`, `payMark`, `outcome`, `nextAction`, `canInvite`, `ACTIVE`)
- Create: `Portals/Logic.lua` (from `Logic.lua`: `DESTS`, the word lists, `parse`, `parseRoute`, `portalSpell`, `portalDest`, `runeAlert`, and portal default keys)
- Delete: `Logic.lua`
- Move: `tests/test_logic.lua` → `tests/test_portals.lua`; create an empty-for-now `tests/test_core.lua` holding the profit, coins, payMark and outcome assertions
- Modify: `MageShop.toc`, `MageShop.lua` (call sites)

**Interfaces:**
- Produces: `ns.portal` table with `DESTS`, `parse(msg, faction, whispered)`, `parseRoute(msg, faction, here)`, `spell(faction, dest)`, `dest(faction, spellID)`, `runeAlert(before, after, threshold)`. Portal keys (`minPayment`, `portalSeconds`, `runeWarn`, `announceCast`, `inviteMsg`, `askMsg`, `partyMsg`, `paidMsg`) are added to `ns.DEFAULTS` by `Portals/Logic.lua`, which loads after `Core/Logic.lua`.
- Test loading: `local ns = dofile("Core/Logic.lua")` then `loadfile("Portals/Logic.lua")("MageShop", ns)`.

- [ ] **Step 1:** Move the code and rename the call sites (`ns.parse` → `ns.portal.parse`, `ns.portalSpell` → `ns.portal.spell`, `ns.portalDest` → `ns.portal.dest`, `ns.runeAlert` → `ns.portal.runeAlert`) in `MageShop.lua` and the tests. Toc order: `Core/Logic.lua`, `Portals/Logic.lua`, `MageShop.lua`, `Options.lua`, `Debug.lua`.
- [ ] **Step 2:** Run `lua tests/test_core.lua && lua tests/test_portals.lua`. Expected: every "... tests passed" line from the old file prints, split across the two files, with no assertion errors.
- [ ] **Step 3:** `/reload` in game. Expected: the panel loads with no Lua errors, and a "wtb port to org" whisper from an alt still invites.
- [ ] **Step 4:** Commit `Move portal logic into Portals/Logic.lua`.

---

### Task 2: Customers with jobs, and the module registry

This is pure logic. The in-game addon is broken between this task and Task 3. That's acceptable on the branch.

**Files:**
- Modify: `Core/Logic.lua`, `Portals/Logic.lua`
- Test: `tests/test_core.lua`, `tests/test_portals.lua`

**Interfaces:**
- Produces in `Core/Logic.lua`:
  - `ns.modules` (ordered list, also indexed by key), `ns.active` (list, defaults to `ns.modules`; Task 3 filters it at login), `ns.register(mod)` (appends, sets `ns.modules[mod.key] = mod`, returns `mod`).
  - Customer shape: `{ name, state, amount, t, msg, inGroup, removed, jobs = {}, mats = {} }`, with `state` in `invited|pending|joined|away|stole|left`.
  - `ns.ACTIVE` = `{ invited, pending, joined, away, stole }`.
  - `ns.addMats(c, items)`: `items` is `{ [itemID] = count }`; adds into `c.mats`.
  - `ns.removeMats(c, items)`: subtracts, never below zero; an entry that reaches zero is removed so `next(c.mats) == nil` means nothing traded.
  - `ns.isPaid(c)`: true if any job's `ns.modules[job.module].paid(c, job)` is true.
  - `ns.anyReady(c, ctx)`: true if any job's module `ready(c, job, ctx)` is true.
  - `ns.allDone(c, now, ctx)`: `#c.jobs > 0` and every job's module `done(c, job, now, ctx)` is true.
  - `ns.canInvite(customers, jobs, now, ctx)`: number of customers in `ACTIVE` states is below `cfg.maxCustomers`, and every module in `ns.active` passes `canInvite(customers, jobs, now, ctx)`.
  - `ns.nextAction(customers, now, isLeader, ctx)`: the first non-nil `mod.cast(customers, now, ctx)` over `ns.active` in order, otherwise the first kick, using today's labels. Kick reasons: `away` "(not here)", `stole` "(took portal)", overdue "(no pay)", `ns.allDone` "(done)". Overdue means `state == "joined"`, `now - c.t > cfg.payTimeout`, not `ns.isPaid(c)`, not `ns.anyReady(c, ctx)`, and `next(c.mats) == nil`. Partial mats never trigger a kick. An underpaid portal customer still does, as today.
  - `ns.payMark(c)` / `ns.outcome(c)` use `ns.isPaid(c)`. `outcome` loses its second parameter.
  - `ns.wanders(c)`: true if any job's module has `wanders` and it returns true. Task 3 skips the away check for these customers.
  - `ns.stole(c, ctx)`: true if any module in `ns.active` has `stole` and `stole(c, ctx)` returns true.
- Produces in `Portals/Logic.lua`: `ns.portal` is registered with `key = "portals"`, `label = "Portals"`, and:
  - `jobs(msg, ctx)`: returns `{ { module = "portals", dest = d, status = "waiting" } }` or nil. Logic moved from `onChat`: try `parseRoute(msg, ctx.faction, ctx.zone)`; if that gives nothing and `ctx.nearby`, try `parse(msg, ctx.faction, ctx.whispered)`; then `dest = ctx.sellable(dest)`. Returns a job when there's a dest, or when `asked` is true.
  - `merge(c, msg, ctx)`: fills a nil `dest` on the customer's portal job from `parse(msg, ctx.faction, true)` through `ctx.sellable`. If the customer has no portal job and the message names a sellable city, adds one. Returns true if anything changed.
  - `canInvite(customers, jobs, now, ctx)`: false while any `ctx.portalUntil[x] > now`, or if a portal job in `jobs` has the same dest as a portal job on an `ACTIVE` customer.
  - `paid(c, job)`: `c.amount > 0 and c.amount >= cfg.minPayment`.
  - `ready(c, job)`: `job.dest ~= nil and job.status == "paid"`.
  - `done(c, job, now, ctx)`: `job.status == "ported" and (ctx.portalUntil[job.dest] or 0) <= now`.
  - `cast(customers, now, ctx)`: the first `ACTIVE` customer with a ready portal job → `{ macro = "/cast Portal: X", label = "Portal: X" }`.
  - `onTrade(c)`: sets `waiting` jobs to `paid` when `paid(c, job)`. Returns the dest of the first newly paid job, or `"your city"` when its dest is nil, so the paid whisper can use it. Returns nil when nothing changed.
  - `onCast(customers, spellID, ctx)`: for `dest = M.dest(ctx.faction, spellID)`, sets `paid` jobs with that dest to `ported`. Returns the dest.
  - `wanders(c, job)`: `job.status ~= "waiting"`.
  - `stole(c, ctx)`: some portal is open (`ctx.portalUntil[x] > ctx.now`) and the customer has no portal job with status `paid` or `ported`.
- `ctx` (built by the core in Task 3; tests build it by hand): `{ now, faction, zone, whispered, nearby, sellable = function(dest) return dest end, portalUntil = {}, trader = nil, tradeItems = {}, slotItem = false, recipes = {} }`.

- [ ] **Step 1: Write the failing tests.** In `tests/test_portals.lua`, add a helper `cust(name, dest, state, status)` that returns `{ name=name, state=state, amount=0, t=now, jobs={{module="portals", dest=dest, status=status or "waiting"}}, mats={} }` a `ctx()` that returns the default ctx above, and `ctxWith(t)` that returns `ctx()` with `t`'s fields copied over it (with `faction = "Horde"` by default). Translate every existing `canInvite` / `nextAction` / `payMark` / `outcome` assertion to the new shapes: old state `paid` → `joined` + status `paid`; old `ported` → `joined` + status `ported`. Add:
```lua
eq(ns.portal.jobs("wtb port to org", ctxWith{ zone = "Undercity", nearby = true })[1].dest, "Orgrimmar", "nearby request makes a portal job")
eq(ns.portal.jobs("wtb port", ctxWith{ zone = "Undercity", nearby = true })[1].dest, nil, "no city still makes a where? job")
eq(ns.portal.jobs("wtb port from uc to org", ctxWith{ zone = "Undercity", nearby = false })[1].dest, "Orgrimmar", "trade route ignores nearby")
eq(ns.portal.jobs("wtb port to org", ctxWith{ zone = "Undercity", nearby = false }), nil, "far away without a route")
local w = cust("w", nil, "joined"); ns.portal.merge(w, "org pls", ctx())
eq(w.jobs[1].dest, "Orgrimmar", "follow-up fills the city")
local p = cust("p", "Orgrimmar", "joined", "ported")
eq(ns.wanders(p), true, "paid portal customer may leave the zone")
local c2 = ctx(); c2.portalUntil = { Orgrimmar = now + 10 }
eq(ns.stole(cust("s", "Undercity", "joined"), c2), true, "unpaid while a portal is up")
eq(ns.stole(cust("ok", "Orgrimmar", "joined", "paid"), c2), false, "paid customer didn't steal")
```
In `tests/test_core.lua`, register a stub module `{ key="stub", paid=function(c,j) return j.paid end, ready=function(c,j) return j.ready end, done=function(c,j) return j.done end, canInvite=function() return true end, cast=function() end }`, and assert:
```lua
local c = { name="a", state="joined", amount=0, t=now-999, jobs={{module="stub"}}, mats={} }
eq(ns.nextAction({c}, now, true, ctx).label, "Kick a (no pay)", "nothing traded after timeout")
ns.addMats(c, { [123] = 2 }); ns.addMats(c, { [123] = 3 })
eq(c.mats[123], 5, "mats add up across trades and slots")
eq(ns.nextAction({c}, now, true, ctx), nil, "partial mats aren't kicked")
c.jobs[1].done = true
eq(ns.nextAction({c}, now, true, ctx).label, "Kick a (done)", "all jobs done")
eq(ns.allDone({ jobs = {} }, now, ctx), false, "no jobs is not done")
ns.removeMats(c, { [123] = 9 })
eq(c.mats[123], nil, "giving back more than they traded clears the entry")
```
- [ ] **Step 2:** Run the three test files. Expected: they fail on the missing `ns.register` / `ns.portal.jobs`.
- [ ] **Step 3:** Implement the interfaces above.
- [ ] **Step 4:** Run the tests. Expected: all pass.
- [ ] **Step 5:** Commit `Customers hold jobs; core asks modules`.

---

### Task 3: Split the WoW code into core and Portals, with store toggles and job buttons

When this task is done, portals work in game exactly as they do today, but with a "Portals: open/closed" button and the cast button on a job line.

**Files:**
- Create: `Core/Core.lua` (events, chat dispatch, trade tracking, lifecycle, log, bans, slash commands; from `MageShop.lua`)
- Create: `Core/Panel.lua` (frame, big button, row pool, sections; from `MageShop.lua`)
- Move: `Options.lua` → `Core/Options.lua`
- Create: `Portals/Portals.lua` (rune count, cast announce, `available`, `button`, `fields`, `checks`)
- Delete: `MageShop.lua`
- Modify: `MageShop.toc`: `Core/Logic.lua`, `Enchanting/Logic.lua` (added in Task 4; list it then), `Portals/Logic.lua`, `Core/Panel.lua`, `Core/Core.lua`, `Portals/Portals.lua`, `Core/Options.lua`, `Debug.lua`

**Interfaces:**
- Consumes: everything in Task 2.
- Produces (WoW-side module fields, set in each module's WoW file):
  - `mod.available()`: Portals returns true if `IsSpellKnown` is true for any `DESTS[faction]` spell.
  - `mod.button(c, job, ctx)` → `{ icon, label, macro, lit }`. Portals: the portal spell icon, `macro = "/cast Portal: X"`, `lit = ns.portal.paid(c, job)`, and a hidden button (nil return) when `dest` is nil or the customer is `left`. This is today's row cast button.
  - `mod.fields`, `mod.checks`: same shape as today's `FIELDS` / `CHECKS` in Options. Portals takes `minPayment`, `portalSeconds`, `runeWarn`, the four message fields, and `announceCast`.
  - `mod.events`: a `{ EVENT = handler }` map. The core registers these and calls them alongside its own. Portals uses `BAG_UPDATE_DELAYED`, `UNIT_SPELLCAST_START`, and `UNIT_SPELLCAST_SUCCEEDED` (which calls `onCast` and sets `ctx.portalUntil`).
  - `mod.status()`: a string or nil for the panel's info lines. Portals returns the rune line.
  - `mod.inviteWhisper(jobs)`: `fmt, ...` for the invite whisper. Portals returns `inviteMsg, dest` or `askMsg`.
- Core:
  - `ns.ctx`: one shared table, refreshed every `refresh()`. `ns.open[key]` holds the session-only store flags.
  - At `PLAYER_LOGIN`, `ns.active` = the modules whose `available()` returns true.
  - `ns.finish(c, outcome)` adds `jobs = { labels }` to the log entry, keeps `dest` (the first portal job's dest), and calls `ns.outcome(c)`.
  - Trade: on `TRADE_SHOW`, `TRADE_TARGET_ITEM_CHANGED`, `TRADE_MONEY_CHANGED`, and `TRADE_ACCEPT_UPDATE`, snapshot money and slots 1 to 6 into `ctx.tradeItems` (`{ [itemID] = count }`, item ID read from `GetTradeTargetItemLink(i):match("item:(%d+)")`), plus `ctx.slotItem = GetTradeTargetItemInfo(7) ~= nil` and `ctx.trader`. Also snapshot your own slots 1 to 6 into `ctx.givenItems` the same way (`GetTradePlayerItemLink`, `GetTradePlayerItemInfo`), refreshed on `TRADE_PLAYER_ITEM_CHANGED` too. On `ERR_TRADE_COMPLETE`: `ns.addMats(c, snapshot)`, `ns.removeMats(c, givenSnapshot)`, add the money to `c.amount` and to profit, call `onTrade(c, ctx)` on every active module, then clear the snapshot. On `TRADE_CLOSED`, clear `ctx.trader`, `ctx.tradeItems`, and `ctx.slotItem` after the complete message has been handled.
  - Away check (today in `refresh`): skip customers where `ns.wanders(c)` is true. Otherwise set `away`, or `stole` when `ns.stole(c, ctx)` is true.
  - Chat: for a new sender, merge the results of `mod.jobs(msg, ctx)` over the modules where `ns.open[key]` is true. If there are any jobs and `ns.canInvite` passes, invite. For an existing customer, call `mod.merge` on every open module. Invite whisper: when all jobs come from one module, use that module's `inviteWhisper`; when they're mixed, use enchanting's.
  - Panel: one toggle button per module in `ns.active`, labelled `"<label>: open"` / `"<label>: closed"`, stacked where `openButton` is now. Row height goes to 46, with a third line holding up to 6 secure job buttons (`SecureActionButtonTemplate`, 20×20, created at load) and a `row.jobText` font string to their right. Job buttons get `macrotext` from `button().macro` when `lit`, otherwise `""`. When not lit they're desaturated. The star prefix and the `starClicked` hook carry over. The whole `updateUI` stays behind the `InCombatLockdown()` guard.
  - `Core/Options.lua`: draws core `FIELDS` and `CHECKS`, then for each module in `ns.modules` a heading with its `label` and its `fields`/`checks`. The two lists from today are split between core and Portals.
  - `/ms unpaid` prints `table.concat(e.jobs, ", ")` when `e.jobs` is set, otherwise `e.dest`.

- [ ] **Step 1:** Do the split and wiring described above.
- [ ] **Step 2:** Run all three test files. Expected: pass, since logic is unchanged.
- [ ] **Step 3:** In-game check, `/reload` first:
  - No Lua errors. The panel shows "Portals: closed".
  - Open Portals, and have an alt whisper "org pls". It gets an invite and the row's portal icon is gray. Trade the minimum, and the icon and big button light up. Cast, and the row turns into a kick once the portal closes.
  - An unpaid alt in the group zones out while a portal is up, and is shown as "took portal".
  - A paid alt goes through their portal, and is not shown as stole or not-here.
  - Click a store toggle in combat: nothing breaks, and the panel updates after combat.
  - `/ms unpaid` still prints old log entries.
- [ ] **Step 4:** Commit `Split core, panel and Portals module; per-store toggles`.

---

### Task 4: Enchanting logic

**Files:**
- Create: `Enchanting/Logic.lua`
- Test: `tests/test_enchanting.lua` (loads Core, then Enchanting, then Portals logic)

**Interfaces:**
- Recipe store (`ctx.recipes`): `{ [recipeName] = { icon, reagents = { [itemID] = count }, names = { [itemID] = itemName } } }`.
- Enchant job: `{ module = "enchanting", recipe = name | nil, candidates = { names } | nil, status = "waiting" | "done" }`.
- Produces `ns.enchant` (registered as `key = "enchanting"`, `label = "Enchants"`, and registered before Portals so its `cast` wins):
  - `WORDS = { "ench", "enchant", "enchants", "enchanter", "chanter", "chant" }`. Skip words: `wts`, `selling`, `ty`, `thx`, `thanks`, `thank`.
  - `SLOTS`: slot name as it appears in recipe names → words. `Bracer = { "bracer", "bracers", "wrist" }`, `Boots = { "boots", "boot", "feet" }`, `Gloves = { "gloves", "glove", "hands" }`, `Chest = { "chest" }`, `Cloak = { "cloak", "back" }`, `Shield = { "shield" }`, `["2H Weapon"] = { "2h" }`, `Weapon = { "weapon", "wep" }`.
  - `STATS`: `Strength = { "strength", "str" }`, `Agility = { "agility", "agi" }`, `Stamina = { "stamina", "stam" }`, `Intellect = { "intellect", "int" }`, `Spirit = { "spirit", "spi" }`, `Health = { "health", "hp" }`, `Mana = { "mana" }`, `Defense = { "defense", "def" }`, `Resistance = { "resistance", "res" }`.
  - `RANKS = { "minor", "lesser", "greater", "superior", "major" }`.
  - `NICKNAMES`: phrase → recipe name. `crusader` → `Enchant Weapon - Crusader`, `fiery` → `Enchant Weapon - Fiery Weapon`, `lifestealing` → `Enchant Weapon - Lifestealing`, `icy` → `Enchant Weapon - Icy Chill`, `unholy` → `Enchant Weapon - Unholy Weapon`, `15 agi` → `Enchant Gloves - Superior Agility`. Multi-word phrases match against the lowercased message with `find(phrase, 1, true)`.
  - `match(msg, recipes)` → a list of groups, each group a list of recipe names. Algorithm: each nickname hit whose recipe is in `recipes` becomes its own one-name group. Then, for each slot named in the message, collect the known recipes whose name is `Enchant <Slot> - ...` and whose effect contains a named stat (by `STATS` words) or a named rank. If a rank is named too, keep only the recipes with that rank. A non-empty result is one group. Drop a group that's equal to an earlier one. A "Weapon" slot word must not match `2H Weapon` recipes, and `2h` must not match plain `Weapon` recipes.
  - `jobs(msg, ctx)` → nil unless the message passes the skip words, and has an enchanter word or `ctx.whispered`, and has `ctx.nearby`. Otherwise one job per group: a single name sets `recipe`, several set `candidates`. Returns nil when there are no groups. Generic requests are never invited.
  - `merge(c, msg, ctx)`: for each group in `match(msg, ctx.recipes)`: if it's a single name that the customer already has as a job recipe, ignore it. If it's a single name that's in exactly one job's `candidates`, set that job's `recipe` and clear its `candidates`. Otherwise add a job. A group with several names that equals an existing job's candidates is ignored. Returns true if anything changed.
  - `pick(job, name)`: sets `recipe` and clears `candidates`. Used by the candidate buttons.
  - `remaining(c, ctx)` → `{ [itemID] = n }`: `c.mats`, plus `ctx.tradeItems` when `ctx.trader == c.name`, minus the reagents of `done` jobs.
  - `needs(c, job, ctx)` → `{ [itemID] = missing }`, empty when covered.
  - `ready(c, job, ctx)`: `job.recipe` is set, `job.status == "waiting"`, and `needs` is empty.
  - `owed(c, ctx)`: `remaining(c, ctx)` without the open-trade items, so `c.mats` minus done reagents. This is what the Return button gives back.
  - `extra(c, ctx)`: `remaining` minus the reagents of every job with a `recipe` that's still waiting, keeping only positive counts.
  - `paid(c, job)` and `done(c, job)`: `job.status == "done"`.
  - `cast(customers, now, ctx)`: when `ctx.slotItem` is true, the customer named `ctx.trader` gets their first ready job → `{ macro = M.macro(job.recipe), label = shortName(job.recipe) }`.
  - `macro(name)` → `"/cast " .. name .. "\n/click TradeRecipientItem7ItemButton"`.
  - `finish(c, name)`: marks that customer's first waiting job with `recipe == name` as done and returns it, or nil.
  - `label(job)`: the text after `" - "` in `recipe`, or `"<Slot> enchant"` for a candidate job (slot taken from the first candidate).
  - `canInvite()`: always true. Invites are already limited to known recipes because `match` only looks at `ctx.recipes`.

- [ ] **Step 1: Write the failing tests.** Build a recipe store with `Enchant Bracer - Minor Strength`, `Enchant Bracer - Superior Strength`, `Enchant Boots - Minor Agility`, `Enchant Boots - Lesser Agility`, `Enchant Weapon - Crusader`, and `Enchant 2H Weapon - Major Intellect`, with made-up item IDs. Assert:
```lua
eq(E.jobs("LF enchanter", near), nil, "generic request ignored")
eq(E.jobs("any chanters?", nearWhisper), nil, "generic whisper ignored")
eq(E.jobs("lf chanter crusader", far), nil, "not nearby")
eq(E.jobs("WTS enchants crusader", near), nil, "seller")
eq(E.jobs("lf chanter crusader", near)[1].recipe, "Enchant Weapon - Crusader", "nickname")
eq(#E.jobs("ench agi boots", near)[1].candidates, 2, "ambiguous boots")
eq(E.jobs("ench lesser agi boots", near)[1].recipe, "Enchant Boots - Lesser Agility", "rank narrows")
eq(#E.jobs("ench crusader and agi boots", near), 2, "two enchants, two jobs")
eq(E.jobs("ench weapon int", near), nil, "weapon doesn't match 2H")
eq(E.jobs("crusader pls", nearWhisper)[1].recipe, "Enchant Weapon - Crusader", "whisper needs no enchanter word")
eq(E.jobs("ench crusader", ctxWith{ nearby = true, recipes = {} }), nil, "no recipes scanned")
local c = newCustomer(E.jobs("ench crusader", near))
eq(E.merge(c, "crusader pls", near), false, "repeat ignored")
local b = newCustomer(E.jobs("ench agi boots", near))
E.merge(b, "lesser agi boots", near)
eq(b.jobs[1].recipe, "Enchant Boots - Lesser Agility", "follow-up settles candidates")
eq(E.ready(c, c.jobs[1], near), false, "no mats yet")
ns.addMats(c, crusaderMatsMinusOne)
eq(next(E.needs(c, c.jobs[1], near)) ~= nil, true, "still missing one")
local live = ctxWith{ trader = c.name, tradeItems = { [shardID] = 1 }, slotItem = true }
eq(E.ready(c, c.jobs[1], live), true, "mats in the open trade count")
eq(ns.nextAction({ c }, now, true, live).macro, E.macro("Enchant Weapon - Crusader"), "big button casts for the trader")
eq(E.finish(c, "Enchant Weapon - Crusader").status, "done", "trade completed after cast")
eq(E.finish(c, "Enchant Weapon - Crusader"), nil, "nothing left to finish")
eq(E.ready(c, c.jobs[1], near), false, "done job isn't ready")
eq(next(E.extra(withExtraMats(c), near)) ~= nil, true, "surplus shows")
eq(ns.isPaid(c), true, "a done enchant counts as paid")
```
Also test `owed`: after `finish` on one enchant, `owed` equals traded minus that recipe; after `ns.removeMats(c, owed)`, `owed` is empty and the job that's still waiting isn't ready. Also test that two jobs whose mats each have enough on their own, but not together, are both `ready`, and that after `finish` on one, the other is not ready.
- [ ] **Step 2:** Run `lua tests/test_enchanting.lua`. Expected: FAIL (no `ns.enchant`).
- [ ] **Step 3:** Implement the interfaces above. Add `Enchanting/Logic.lua` to the toc before `Portals/Logic.lua`, and add the enchant default keys to `ns.DEFAULTS`: `enchantInviteMsg = "Inviting you for %s. Please trade me the mats first, then put your item in the 'will not be traded' slot."` and `enchantDoneMsg = "All done, thanks! Any tip is appreciated."`.
- [ ] **Step 4:** Run all three test files. Expected: pass.
- [ ] **Step 5:** Commit `Enchanting logic: matching, mats ledger, readiness`.

---

### Task 5: Enchanting in game: recipe scan, buttons, done-on-trade, options, README

**Files:**
- Create: `Enchanting/Recipes.lua`, `Enchanting/Enchanting.lua`
- Modify: `MageShop.toc` (after `Portals/Portals.lua`: `Enchanting/Recipes.lua`, `Enchanting/Enchanting.lua`), `README.md`

**Interfaces:**
- Consumes: Tasks 3 and 4.
- `Recipes.lua`: on `CRAFT_SHOW` and `CRAFT_UPDATE` (or the TradeSkill events, if Task 0 found that set), read every craft whose name starts with `"Enchant "` into `MageShopDB.recipes[UnitName("player") .. "-" .. GetRealmName()]`, in the recipe store shape. Set `ns.ctx.recipes` to that table at login and after each scan.
- `Enchanting.lua` adds to `ns.enchant`:
  - `available()`: the player has the Enchanting skill (`IsSpellKnown` on any Enchanting rank spell: 7411, 7412, 7413, 13920, 28029), or this character has saved recipes.
  - `status()`: `"Open your enchanting window once"` when `next(ctx.recipes) == nil`, otherwise nil.
  - `button(c, job, ctx)`: for a job with `recipe`: the recipe icon, `macro = M.macro(recipe)`, `lit = M.ready(c, job, ctx) and ctx.trader == c.name and ctx.slotItem`, and a tooltip with the full name and what's missing. For a job with `candidates`, one button per candidate: an unlit icon, empty macro, and a `PostClick` that calls `M.pick(job, name)` then `refresh()`. `row.jobText` shows `"<label> needs N <item>"` for the first unready job with a recipe, and `"extra: N <item>"` when `extra` isn't empty.
  - `events.UNIT_SPELLCAST_SUCCEEDED`: get the name with `C_Spell.GetSpellName(spellID)` (or what Task 0 found). If it's a known recipe and `ctx.trader` is a customer, set `c.enchantCast = name`.
  - `onTrade(c, ctx)`: if `c.enchantCast` is set, call `M.finish(c, c.enchantCast)`, then clear it. When every enchant job is done, whisper `enchantDoneMsg`. On `TRADE_CLOSED` without completion, the core clears `c.enchantCast` for the trader (add that to Core's `TRADE_CLOSED` handler).
  - Return button (plain `UIPanelButtonTemplate`, created per row at load in `Core/Panel.lua` via a `mod.rowButton` hook: `{ text = "Return", shown = function(c, ctx) end, enabled = function(c, ctx) end, onClick = function(c, ctx) end }`): shown when `next(M.owed(c, ctx))`, enabled when `ctx.trader == c.name`. `onClick` calls `fillTrade(M.owed(c, ctx))`.
  - `fillTrade(items)`: for each itemID and count, walk the bags (`C_Container.GetContainerNumSlots`, `C_Container.GetContainerItemInfo(bag, slot).itemID/.stackCount`) and, for each stack, split `min(stack, left)` with `SplitContainerItem` (or pick up the whole stack when it fits exactly) and `ClickTradeButton(nextFreeSlot)`, where a free slot has no `GetTradePlayerItemInfo(i)`. Stop at 6 slots and print `"MageShop: not enough trade slots, return the rest in another trade"` when items are left. Call `ClearCursor()` first if `CursorHasItem()`, and skip locked stacks (`isLocked`). Plain button, so it works in combat too, but trades can't open in combat anyway.
  - `inviteWhisper(jobs)`: `enchantInviteMsg` with the `label`s of the jobs joined by `", "`.
  - `fields`: `enchantInviteMsg` (`%s = enchants`) and `enchantDoneMsg` (no `%s`, `noArgs = true`).
- README: add enchanting to the feature list and the Use section (store toggles, open the enchanting window once, mats first then item in the "will not be traded" slot), and replace "Open shop" with the per-store buttons.

- [ ] **Step 1:** Implement the above.
- [ ] **Step 2:** Run all three test files. Expected: pass.
- [ ] **Step 3:** In-game check, `/reload` first:
  - On a character without Enchanting, there's no Enchants button and no errors.
  - On the enchanter, before the enchanting window has been opened, the status line asks you to open it. Open it, and the line goes away.
  - Open Enchants. An alt says "lf chanter crusader" in /say and gets invited, with a gray Crusader icon on its row. "LF enchanter" is ignored, and so is a Trade post when "invite from anywhere" is off.
  - The alt trades all the mats except one. The row shows what's still missing.
  - The alt opens a trade with the last mat in slots 1 to 6 and an item in slot 7. The icon and big button light up. Click the button, and the enchant appears on the trade slot.
  - Cancel that trade. The job stays waiting, and the mats are unchanged.
  - Redo the trade and accept it. The job is done, the done whisper is sent, and the row turns into a "(done)" kick.
  - The alt trades mats then asks to cancel. Open a trade, and click Return. Their mats fill your side, split from your stacks. Accept, and the Return button disappears and the enchant goes gray.
  - Trade back only part by hand. The row's Return button stays and the next click fills only what's still owed.
  - "ench agi boots" shows two candidate icons. Clicking one picks it, and nothing gets cast.
  - A Portals customer and an Enchants customer in the group at the same time both work.
- [ ] **Step 4:** Commit `Enchanting module: recipe scan, job buttons, options`.
