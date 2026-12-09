# MageShop Feature Batch Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rune count with low-stock alert, per-row message and remove button, tracking for buyers who invite us into their group, and daily/total profit.

**Architecture:** Decisions that can be tested (thresholds, state changes, profit math) go in `Logic.lua` as pure functions and get tests in `tests/test_logic.lua`. WoW calls and frames stay in `MageShop.lua` and `Options.lua`. New settings go in `ns.DEFAULTS` and appear on the options page.

**Tech Stack:** WoW Lua 5.1 addon API (client 1.60.1, interface 16001). Plain Lua for tests.

**Spec:** The user's request of 2026-12-09 (in conversation). No separate spec file.

## Global Constraints

- No code comments (user request).
- Client is missing some old global functions (`GetSpellInfo`, `GetCoinTextureString` are gone). Prefer `C_*` APIs, fall back to the old name only where both may exist.
- Protected actions (uninvite, cast) go through secure buttons with `macrotext`. Never call them directly.
- Every new setting is stored in `MageShopDB.cfg` through `ns.DEFAULTS` and can be edited on the options page.

## Review Focus

- Rune count changes while in combat: the panel updates text only and never touches secure attributes in combat.
- A buyer invites us while we already lead a group: we can't join theirs, so the request stays pending until it times out.
- We're in someone else's group: kick actions become `/leave`, because only the leader can `/uninvite`.
- A trade from someone who isn't a customer must not count as profit.
- The day rolls over at midnight during a session: profit goes under the new day's key.

---

### Task 1: Rune of Portals count and low-stock alert

**Files:** Modify `Logic.lua`, `MageShop.lua`, `Options.lua`. Test `tests/test_logic.lua`.

**Interfaces:**
- Produces: `ns.runeAlert(before, after, threshold) -> boolean`, true only when the count drops from above `threshold` to at or below it. Setting `ns.cfg.runeWarn` (default 5).

- [ ] Tests: `runeAlert(6, 5, 5) == true`, `runeAlert(5, 4, 5) == false` (already low), `runeAlert(nil, 3, 5) == false` (first reading at login), `runeAlert(4, 10, 5) == false` (restocked).
- [ ] Implement `ns.runeAlert` and add `runeWarn = 5` to the defaults.
- [ ] Panel: a "Runes: N" line under Open shop, red when at or below `runeWarn`. Count comes from item 17032 via `C_Item.GetItemCount` or `GetItemCount`, refreshed on `BAG_UPDATE_DELAYED`. When `runeAlert` fires, play sound 8960 once.
- [ ] Options: a "Warn when Runes of Portals are at or below" field (min 0).
- [ ] Run the tests and syntax-check, then commit.

### Task 2: Customer rows with their message and a remove button

**Files:** Modify `MageShop.lua`, `Logic.lua`. Test `tests/test_logic.lua`.

**Interfaces:**
- Produces: `c.msg` (original chat text) on every customer. `ns.outcome(c, paid) -> "removed" | "not-here" | "paid" | "unpaid"`.

- [ ] Tests: `outcome` returns "removed" for `c.removed` when unpaid, "paid" even when removed after paying, "not-here" for away, and otherwise "paid" or "unpaid".
- [ ] Store `msg` when the customer is created.
- [ ] Replace the single status text with a pool of 8 row frames. Each row has "name - city - state - paid" on one line and the message in gray below it, cut to one line.
- [ ] Each row gets an "x" `SecureActionButtonTemplate` button. Its `macrotext` is `/uninvite <name>` when the customer is in the group, otherwise empty. In PostClick, set `c.removed = true` and finish right away if they're not in the group. Attributes are set out of combat only.
- [ ] The roster finish uses `ns.outcome`.
- [ ] Tests, syntax check, commit.

### Task 3: Pending requests and buyers who invite us

**Files:** Modify `Logic.lua`, `MageShop.lua`. Test `tests/test_logic.lua`.

**Interfaces:**
- Consumes: the row pool from Task 2.
- Produces: new state `"pending"` (they were already in a group when we invited). `ns.nextAction(customers, now, portalUntil, isLeader)` returns `/leave` / "Leave group" for kick actions when `isLeader` is false.

- [ ] Tests: `canInvite` counts "pending" as holding its destination. `nextAction` with `isLeader=false` and a done customer returns macro `/leave`.
- [ ] `ERR_ALREADY_IN_GROUP_S` moves the customer to "pending" instead of finishing them. Pending expires after `inviteTimeout` like invited.
- [ ] When the roster shows a pending customer in our party (we accepted their invite), they become "joined", same as invited.
- [ ] The panel shows two headers, "Pending" (invited and pending) and "In group" (everyone else).
- [ ] Pass `UnitIsGroupLeader("player") or not IsInGroup()` as `isLeader`.
- [ ] Tests, syntax check, commit.

### Task 4: Daily and total profit

**Files:** Modify `Logic.lua`, `MageShop.lua`, `Options.lua`. Test `tests/test_logic.lua`.

**Interfaces:**
- Produces: `ns.addProfit(profit, day, copper)` updates `profit.days[day]` and `profit.total`. `ns.recentDays(profit, today, n) -> { {day, copper}, ... }`, newest first, missing days count as 0. Data lives in `MageShopDB.profit = { days = {}, total = 0 }`. Setting `ns.cfg.showProfit` (default true).

- [ ] Tests: two adds on the same day sum up, the total covers every day, `recentDays` fills gaps with 0, and adding 0 copper changes nothing.
- [ ] On a finished trade with a customer, call `addProfit(MageShopDB.profit, date("%Y-%m-%d"), tradeMoney)`. Non-customers aren't counted.
- [ ] Panel: a "Today: X  Total: Y" line when `showProfit` is on.
- [ ] Options: a "Show profit on the panel" checkbox, plus a profit block that's always visible with today, the last 7 days and the total, refreshed OnShow.
- [ ] Tests, syntax check, commit.
