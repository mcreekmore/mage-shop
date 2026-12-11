# Seller Ad and Customer Queue Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A panel button that posts a customizable ad to chosen channels; whispered requests that are blocked get one "you're next" reply and are invited automatically when there's room; portal requests without a city get the ask whisper instead of an invite.

**Architecture:** The pure rules (ad macro text, queue expiry and promotion, the no-city ask, queued city changes) go in the `Logic.lua` files, where the existing tests can reach them. `Core/Core.lua` wires them into `onChat` and `ns.refresh`. `Core/Panel.lua` adds the ad button and a "Queued" section. `Core/Options.lua` adds the new fields.

**Tech Stack:** WoW addon Lua (Retail/Classic-compatible API as already used), plain-Lua test scripts run with `lua`.

**Spec:** `docs/superpowers/specs/2026-12-11-ad-and-queue-design.md`

## Global Constraints

- New defaults in `ns.DEFAULTS` (Core/Logic.lua): `adMsg = "Portals to all cities! Whisper me your city."`, `adChannels = "y, 1"`, `busyMsg = "Busy right now. You're next in line, I'll invite you in a minute or so."`, `queueTimeout = 180`.
- `busyMsg` and `adMsg` take no `%s` arguments.
- `queued` is NOT added to `ns.ACTIVE`.
- Only whispered requests are queued or get `busyMsg`/`askMsg`. Public requests that are blocked or have no city get no whisper and no invite.
- Queue expiry writes nothing to `MageShopDB.log` and sends no whisper.
- Run all tests from the repo root: `lua tests/test_core.lua && lua tests/test_portals.lua && lua tests/test_enchanting.lua`.

## Review Focus

- A queued buyer whispers a different city: their job's city should change (today `M.merge` refuses once a city is set). Test in Task 2.
- Two queued buyers for the same city: only the oldest is promoted, and the second waits until the first's job no longer blocks. Test in Task 1.
- A queued buyer whose spot has expired while a portal is still open should be dropped, not promoted later. Test in Task 1.
- The X or Ban button on a queued row should drop them without a "removed" log entry (`ns.removeCustomer` would log one today). Covered in Task 3 Step 1.
- A request mixing an enchant and a portal with no city gets the ask whisper and no invite, not an invite with a "where?" job. Test in Task 2.

---

### Task 1: Ad macro and queue rules in Core/Logic.lua

**Files:**
- Modify: `Core/Logic.lua` (DEFAULTS at 4-13; new functions after `ns.canInvite`)
- Test: `tests/test_core.lua`

**Interfaces:**
- Produces: `ns.adMacro(msg: string, channels: string) -> string`. It splits `channels` on commas and whitespace and returns one `/<entry> <msg>` line per entry, joined with `\n`. Empty `channels` gives `""`.
- Produces: `ns.promote(customers, now, ctx) -> customer|nil`. It first removes (in place) every `queued` customer with `now - c.t > ns.cfg.queueTimeout`, then returns the first remaining `queued` customer (list order = arrival order) for which `ns.canInvite(customers, c.jobs, now, ctx)` is true. It doesn't change the returned customer's state.

- [ ] **Step 1: Write the failing tests** (append to `tests/test_core.lua`, reusing its `stub` module, `cust` and `eq`)

```lua
eq(ns.adMacro("hi", "y, 1"), "/y hi\n/1 hi", "one line per channel")
eq(ns.adMacro("hi", "y,1  2"), "/y hi\n/1 hi\n/2 hi", "commas or spaces")
eq(ns.adMacro("hi", ""), "", "no channels")

local function queued(name, t, blocked)
    return { name = name, state = "queued", amount = 0, t = t, mats = {}, jobs = { { module = "stub", blocked = blocked } } }
end
local list = { queued("old", now - 181), queued("a", now - 10, true), queued("b", now - 5) }
eq(ns.promote(list, now, ctx).name, "b", "skips expired and blocked, takes the next in line")
eq(#list, 2, "expired spot removed")
eq(list[1].name, "a", "blocked buyer keeps their spot")
eq(ns.promote({ queued("x", now - 181) }, now, ctx), nil, "expired buyer is never promoted")
local full = { cust("joined"), cust("joined"), cust("joined"), cust("joined"), queued("q", now) }
eq(ns.promote(full, now, ctx), nil, "full shop holds the queue")
eq(ns.canInvite({ queued("q", now), queued("r", now), queued("s", now), queued("t", now) }, { { module = "stub" } }, now, ctx), true, "queued buyers don't count toward the cap")
print("queue tests passed")
```

- [ ] **Step 2: Run to verify it fails**

Run: `lua tests/test_core.lua`
Expected: FAIL with "attempt to call a nil value (field 'adMacro')"

- [ ] **Step 3: Add the four defaults from Global Constraints and implement `ns.adMacro` and `ns.promote`**

- [ ] **Step 4: Run all tests to verify they pass**

Run: `lua tests/test_core.lua && lua tests/test_portals.lua && lua tests/test_enchanting.lua`
Expected: every "... tests passed" line, no errors

- [ ] **Step 5: Commit**

```bash
git add Core/Logic.lua tests/test_core.lua
git commit -m "Ad macro text and queue promotion rules"
```

---

### Task 2: No-city ask and queued city changes in Portals/Logic.lua

**Files:**
- Modify: `Portals/Logic.lua` (defaults at 12-15, `M.merge` at 117-129, new `M.ask`)
- Modify: `Portals/Portals.lua:86` (askMsg label)
- Test: `tests/test_portals.lua`

**Interfaces:**
- Produces: `M.ask(jobs) -> string|nil`. It returns `ns.cfg.askMsg` when any job in `jobs` has `module == "portals"` and `dest == nil`, otherwise nil. Modules without `ask` are skipped by the core.
- Changes: `M.merge(c, msg, ctx, canAdd)` also replaces an existing `job.dest` when `c.state == "queued"`.

- [ ] **Step 1: Write the failing tests** (append to `tests/test_portals.lua`, using its existing `P`, `cust`, `ctxWith`, `eq` helpers; adjust the helper call shapes to match the file)

```lua
eq(P.ask({ { module = "portals" } }), ns.cfg.askMsg, "no city asks where")
eq(P.ask({ { module = "enchanting" }, { module = "portals" } }), ns.cfg.askMsg, "mixed request without a city still asks")
eq(P.ask({ { module = "portals", dest = "Orgrimmar" } }), nil, "city named, no ask")

local q = cust("q", "Orgrimmar", "queued")
eq(P.merge(q, "actually uc", ctxWith({}), true), true, "queued buyer can change city")
eq(q.jobs[1].dest, "Undercity", "new city stored")
local j = cust("j", "Orgrimmar", "joined")
eq(P.merge(j, "uc", ctxWith({}), true), false, "invited buyer's city is fixed")
```

- [ ] **Step 2: Run to verify it fails**

Run: `lua tests/test_portals.lua`
Expected: FAIL with "attempt to call a nil value (field 'ask')"

- [ ] **Step 3: Implement `M.ask` and the `M.merge` change. Set the `askMsg` default to `"Which city would you like a portal to? Whisper me the name and I'll invite you."` and the `Portals/Portals.lua:86` label to `"Whisper when they didn't name a city (no %s)"`.**

Note for the user, not code: a saved `askMsg` in `MageShopDB.cfg` keeps the old "Inviting you..." text, so it has to be edited once in options.

- [ ] **Step 4: Run all tests**

Run: `lua tests/test_core.lua && lua tests/test_portals.lua && lua tests/test_enchanting.lua`
Expected: all pass. The existing line 116 test ("no city still makes a where? job") stays: `M.jobs` is unchanged and the ask happens in the core.

- [ ] **Step 5: Commit**

```bash
git add Portals/Logic.lua Portals/Portals.lua tests/test_portals.lua
git commit -m "Ask where instead of inviting; queued buyers can change city"
```

---

### Task 3: Wire the ask and the queue into Core/Core.lua, panel section, options

**Files:**
- Modify: `Core/Core.lua` (`ns.removeCustomer` 47-53, `ns.refresh` 55-85, `onChat` 103-130)
- Modify: `Core/Panel.lua` (`SECTIONS` at 190-194)
- Modify: `Core/Options.lua` (`FIELDS` at 3-7)

**Interfaces:**
- Consumes: `ns.promote` (Task 1), `mod.ask` (Task 2).

This task is WoW API glue with no unit-testable logic. Verify with `luac -p`, the test suite, and in game.

- [ ] **Step 1: `ns.removeCustomer`: treat `queued` like `left` (call `dismiss(c)`), so X and Ban on a queued row log nothing.**

- [ ] **Step 2: Move the invite side effects in `onChat` (lines 122-128: add customer, `InviteUnit`, `inviteWhisper`, sound/flash) into `local function invite(c)`, which takes an already-built customer, sets `state = "invited"` and `t = time()`, appends it if it isn't in `customers` yet, and does the rest. It must not call `ns.refresh` itself, because `ns.refresh` calls it. `onChat` keeps its own `ns.refresh()` after the call. Define it before `ns.refresh` so both can call it.**

- [ ] **Step 3: In `onChat`, after `jobs` is built and is non-empty, in this order:**
  1. Ask: for each module in `ns.active` with an `ask` function, take the first non-nil `mod.ask(jobs)`. If there is one, whisper it to `sender` only when `whispered`, then return.
  2. Blocked: if `not ns.canInvite(...)`, then when `whispered`, append `{ name = sender, state = "queued", amount = 0, t = now, msg = msg, jobs = jobs, mats = {} }`, whisper `ns.cfg.busyMsg`, and `ns.refresh()`. Return either way.
  3. Otherwise build the customer and call `invite(c)`.

- [ ] **Step 4: In `ns.refresh`, before `ns.updateUI(now)`: `local q = ns.promote(customers, now, ctx); if q then invite(q) end`.**

- [ ] **Step 5: Panel: add `{ title = "Queued", states = { queued = true } }` as the last entry of `SECTIONS`.**

- [ ] **Step 6: Options: add to core `FIELDS`: `{ key = "queueTimeout", label = "Drop queued buyers after (seconds)" }`, `{ key = "busyMsg", label = "Whisper when they're queued (no %s)", text = true, noArgs = true }`, `{ key = "adMsg", label = "Ad message (no %s)", text = true, noArgs = true }`, `{ key = "adChannels", label = "Ad channels (e.g. y, 1, 2)", text = true, noArgs = true }`.**

- [ ] **Step 7: Verify**

Run: `luac -p Core/Core.lua Core/Panel.lua Core/Options.lua && lua tests/test_core.lua && lua tests/test_portals.lua && lua tests/test_enchanting.lua`
Expected: no output from luac, all tests pass.

In game, with Portals open, check these on an alt or with a friend:
- "port?" by whisper gets the ask whisper and no invite.
- "org" by whisper during an open portal gets `busyMsg`, appears under Queued, and is invited within about 5s after the portal ends.
- A second "uc" whisper while queued changes the row's city and sends no second reply.
- X on a queued row removes it, and `/ms unpaid` doesn't show them.

- [ ] **Step 8: Commit**

```bash
git add Core/Core.lua Core/Panel.lua Core/Options.lua
git commit -m "Queue blocked whispers and invite them when there's room; ask where before inviting"
```

---

### Task 4: Ad button on the panel

**Files:**
- Modify: `Core/Panel.lua` (main button inset at line 38, star button block at 42-49, `ns.updateUI`)

**Interfaces:**
- Consumes: `ns.adMacro(ns.cfg.adMsg, ns.cfg.adChannels)` (Task 1).

- [ ] **Step 1: Add `adButton`, a 24x24 `SecureActionButtonTemplate` button placed just left of the star (`TOPRIGHT`, -38, -10). It has `type = "macro"`, `RegisterForClicks("AnyUp", "AnyDown")`, normal texture `"Interface\\ChatFrame\\UI-ChatIcon-Chat-Up"`, the same highlight as the star, and an `OnEnter` tooltip "Send ad". Move the main button's `TOPRIGHT` inset from -40 to -68.**

- [ ] **Step 2: In `ns.updateUI` (it already returns early in combat), `adButton:SetAttribute("macrotext", ns.adMacro(ns.cfg.adMsg, ns.cfg.adChannels))`.**

- [ ] **Step 3: Verify**

Run: `luac -p Core/Panel.lua`
Expected: no output.
In game: one click posts the ad to /y and /1. After `adChannels` is changed in options, the next click uses the new channels.

- [ ] **Step 4: Commit**

```bash
git add Core/Panel.lua
git commit -m "Ad button on the panel"
```
