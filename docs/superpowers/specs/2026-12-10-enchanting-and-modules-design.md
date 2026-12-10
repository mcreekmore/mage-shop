# Enchanting and a modular MageShop

Date: 2026-12-10. Status: draft for approval.

## Why

MageShop sells portals well. The same character also sells enchants from the same spot in a city, and the user wants one addon that handles both the way it handles portals today: watch local chat, guess what the buyer wants, auto-invite, give them a row on the panel, and press one button on that row to do the job once they've held up their end. The user also wants the code split into a shared core and one module per service, so it stays readable as it grows.

## Goals

- Sell enchants with the portal workflow: chat detection, auto-invite, a row per customer, one-click cast from the row.
- An enchant button is gray until the customer has traded you the mats for that enchant. Gold is a tip and never gates anything.
- A customer can want several enchants and a portal. One row per person, one button per job.
- Split the code into a core plus a Portals module and an Enchanting module. Portals keep working exactly as they do now.

## Non-goals

- Tailoring or any other profession. The module layout leaves room for one, but nothing is built for it.
- A minimum fee for enchants.
- Selling mats, or tracking mats you supply yourself.
- Separate installable addons per service.
- Hooks or options for services that don't exist yet.

## Anti-goals

- Enchanting the wrong item or the wrong enchant. An ambiguous request must never be resolved by a silent guess.
- Breaking any portal behavior that works today, including the "took a portal they didn't pay for" detection and the one-customer-per-city rule.

## Constraints

- WoW Lua 5.1, client 1.60.1 (interfaces in `MageShop.toc`). Some old globals are gone; prefer `C_*` APIs with fallbacks, as the code does now.
- Protected actions (cast, uninvite, leave) only go through secure buttons with `macrotext`. Secure attributes are never changed in combat.
- No code comments (user rule, see `docs/superpowers/plans/2026-12-09-mageshop-features.md`).
- Decisions live in WoW-free `Logic.lua` files with plain-Lua tests, as now.
- `MageShopDB` already holds `cfg`, `log`, `profit`, `banned`, `pos`, `width`, `shown`. Existing saved data must load without loss.
- `Debug.lua` is a temporary trace; leave it alone.

## Approaches considered

1. **Shared core plus one module per service.** Picked by the user. The core owns everything both services share; each module hands the core a small table describing its rules. Clean seam, and the tests split by module.
2. **Keep `MageShop.lua`, add `Enchant.lua`, branch on `c.kind`.** Smallest diff today, but portal rules stay tangled in the core and every new service adds branches. Rejected: it's the mess the user wants to avoid.
3. **Separate addons per service.** Rejected: install and load-order cost for one character's needs.

## Design

### File layout

```
MageShop.toc
Core/Logic.lua        customers, jobs, invite cap, next action, profit, outcome (pure)
Core/Core.lua         events, trade tracking, chat dispatch, customer lifecycle, log, bans, slash commands
Core/Panel.lua        main frame, big button, rows with per-job buttons
Core/Options.lua      settings page; modules add their own fields and checkboxes
Portals/Logic.lua     city table, parse, parseRoute, portal invite rules (pure)
Portals/Portals.lua   rune count, spell events, registers the Portals module
Enchanting/Logic.lua  keyword building, request matching, mats ledger math (pure)
Enchanting/Recipes.lua  recipe scan from the enchanting window, saved per character
Enchanting/Enchanting.lua  registers the Enchanting module
Debug.lua             unchanged
tests/                test_core.lua, test_portals.lua, test_enchanting.lua; existing tests move into test_portals.lua
```

The builder may merge or split files if a boundary turns out wrong, as long as each Logic file stays WoW-free.

### Customers and jobs

A customer is one person: `name`, `state`, `amount` (gold traded), `t`, `msg`, `inGroup`, `removed`, and a list `jobs`.

The customer `state` keeps the group lifecycle that exists today: `invited`, `pending`, `joined`, `away`, `stole`, `left`. Today's `paid` and `ported` move down onto the portal job.

A job is `{ module = "portals" | "enchanting", ... }` plus the module's own fields:

- Portal job: `dest` (nil means "where?"), `status` = `waiting` | `paid` | `ported`.
- Enchant job: `candidates` (list of recipe ids when the request was ambiguous) or `recipe` (one chosen recipe), `status` = `waiting` | `done`.

Every customer has at least one job. A portal job with no city shows "where?". There is no "what?" for enchants: a request that doesn't name an enchant is ignored (user decision).

### The module table

Each module registers itself with the core:

- `parse(msg, ctx)`: from a chat message, return a list of new jobs, or nil if the message isn't for this module. `ctx` carries faction, zone, whether it was a whisper, and whether the sender is nearby.
- `canInvite(customers, jobs, now)`: module-specific invite rules. Portals: one customer per city and no invites while a portal is up. Enchanting: you know the recipe.
- `ready(customer, job)`: whether this job's button is lit.
- `button(customer, job)`: icon, label, and macrotext for the job's button.
- `onTrade(customer, items, money)`: called when a trade with this customer completes.
- `onCast(spellID)`: called on the player's successful casts.
- `nextAction(customers, now)`: what this module wants on the big button, if anything.
- Options: a list of settings fields and checkboxes the options page shows under a heading for the module.

The core keeps the overall invite cap (`maxCustomers`, max 4 in the party) and calls every module's `canInvite`.

A module only registers when the player can use it: Portals if the player knows at least one portal spell, Enchanting if the player has Enchanting.

### Chat and invites

The core gets the chat events and applies what is shared today: not yourself, not banned, the nearby check, the zone rules. Then it asks each module whose store is open to `parse`. If any module returns jobs and every module's `canInvite` passes, the core invites and whispers.

If the sender is already a customer, their whispers and party chat go to the modules to fill in missing details: a city for a "where?" portal job, a pick among enchant candidates, or more jobs. Follow-ups from existing customers are read even if that module's store is closed, so a portal customer who also asks for an enchant only gets the job when the enchanting store is open (builder's call: closed means closed). This is what `learnDest` does today. Merge rules for enchants (builder's call): an enchant the customer already has a job for is ignored, so "crusader pls" after "need crusader" adds nothing. A follow-up that matches exactly one of a job's candidates settles that job, because the buyer said it, not a guess. Anything else that matches adds a new job. Counts like "2x crusader" aren't parsed; the user adds the second one by asking again.

Invite whisper: the core uses the module's message when every job comes from one module. A mixed first message (rare) uses the enchanting message. Enchanting gets its own configurable messages:

- `enchantInviteMsg`: "Inviting you for %s. Please trade me the mats first, then put your item in the 'will not be traded' slot."

### Matching enchant requests

A message counts as an enchant request only if it has an enchanter word (`ench`, `enchant`, `enchants`, `enchanter`, `chanter`, `chant`) and isn't someone selling (`wts`, `selling`, or the skip words portals already use). Whispers don't need the enchanter word, the same way portal whispers don't need a portal word.

Keywords for each known recipe are built from its name, for example "Enchant Bracer - Superior Strength":

- slot words: `bracer`, `bracers`, `wrist`; and similar for boots, gloves, chest, cloak, shield, 2h, weapon.
- stat words: the stat and its short form (`strength`/`str`, `agility`/`agi`, `stamina`/`stam`, `intellect`/`int`, `spirit`/`spi`, `health`, `mana`, `defense`, `resistance`/`res`), plus the rank word (`minor`, `lesser`, `greater`, `superior`, `major`).

A hand-written nickname table in `Enchanting/Logic.lua` adds the names buyers use (`crusader`, `fiery`, `lifestealing`, `icy`, `unholy`, and stat numbers like `15 agi` → Gloves Superior Agility). It's a plain table the user edits.

Matching: a recipe matches when the message names its nickname, or names its slot and its stat. Ranks narrow it further when present. Every recipe you know that matches becomes a candidate:

- One candidate: the job gets that recipe.
- Several: the job keeps the candidates and the row shows one small button per candidate. Clicking one picks it. Nothing is cast by that click.
- None: no invite, even with an enchanter word. "LF enchanter" or "any chanters?" is too generic and the user doesn't want those buyers (user decision). This applies to whispers too.

### Recipes

When the user opens their enchanting window (`CRAFT_SHOW` / `CRAFT_UPDATE` on Classic), `Recipes.lua` reads every craft: its name, spell, and reagents (`GetCraftReagentInfo`, item ids by link). The result is saved under `MageShopDB.recipes[characterName]`. Only enchants (names starting with "Enchant ") are kept. Until the window has been opened once, the Enchanting module has no recipes, doesn't parse, and the panel says "Open your enchanting window once".

### Mats ledger

Every completed trade with a customer adds the items they put in slots 1 to 6 (`GetTradeTargetItemInfo`, by item id) to `customer.mats`. Gold goes to `customer.amount` and to profit as it does now.

An enchant job is ready when the customer's remaining mats (traded, plus what they've put in slots 1 to 6 of the trade that's open right now, minus the recipes of their done enchants) cover its recipe and the job has a single recipe. Counting the open trade lets a buyer put mats and item in one trade, which many do despite the whisper (builder's call, kept here so the user can check it). When that trade completes, the mats are added and the done recipe is subtracted in the same step, so the order doesn't matter. Two jobs can both look ready when the mats cover each one but not both together. That's on purpose: the user picks which goes first, and the other goes gray again once the first is done.

The row shows what a waiting enchant still needs, for example `Crusader  needs 2 Large Brilliant Shard`. Any surplus after all of their enchants are done shows as `extra: 3 Illusion Dust`, so the user knows to hand it back.

The ledger is separate from the user's bags on purpose, since the user carries their own enchanting mats.

### Returning mats

Added 2026-12-10 at the user's request: a customer who cancels, or has mats left over, can get them back.

- Tracking: when a trade with a customer completes, any items the user put in their own slots 1 to 6 are subtracted from that customer's mats (never below zero). The ledger stays right whether mats go back by hand or by the button.
- Owed: the customer's remaining mats (traded, minus the recipes of done enchants). The row shows a "Return" button while anything is owed.
- The button works while a trade with that customer is open. One click puts the owed mats into the user's side of the trade, splitting stacks from the bags as needed, up to the 6 trade slots. The user still accepts the trade by hand. Returning doesn't cancel jobs; the user removes the customer with X as usual, and any waiting enchant simply goes gray once its mats are gone.
- Gold refunds aren't handled.

### The enchant button

Macro: `/cast <enchant name>` then `/click TradeRecipientItem7ItemButton`, with the star marker prefix that portal buttons use. It's active only when the job is ready and a trade with this customer is open with an item in their "will not be traded" slot. Otherwise the icon is gray and the macrotext is empty. The icon is the recipe's spell icon.

An enchant job is marked `done` when the trade with that customer completes after a successful cast of that enchant spell during the trade. A cast followed by a cancelled trade doesn't count, because the enchant isn't applied and the mats aren't used up.

### The big button

Order of priority:

1. A ready enchant for the customer you're trading with right now, with their item in the slot. They're waiting at the window.
2. A paid portal (as today).
3. Kicks (as today), plus a kick for a customer whose jobs are all done.

### Lifecycle and outcomes

- Not here: anyone who's in the group and not in your zone goes to `away`, as now.
- Stole: only if a portal is up and the customer hadn't paid for a portal to that city (rule unchanged).
- No pay: a customer still in the group after `payTimeout` with nothing traded (no gold and no mats) and no job ready gets a kick offer, the same as today's non-payers.
- Done: all jobs done → kick offer. For portal jobs this still waits for the portal to close.
- Gold counts toward a portal job's `minPayment`. For a customer with portal and enchant jobs, all their gold counts toward the portal.
- Outcomes in the log stay `paid`, `unpaid`, `not-here`, `removed`, `no-show`. An enchant customer counts as `paid` if any enchant was done. Log entries gain a `jobs` field (short labels). `/ms unpaid` prints the labels for new entries and `dest` for old ones.

### Store toggles

Each module has its own open/closed toggle (user decision), replacing today's single "Open shop" button. The panel shows one button per registered module, for example "Portals: open" and "Enchants: closed". Both start closed every login, as the shop does now. A closed store doesn't invite anyone new for that module. Customers already in the list carry on as normal, so closing a store mid-session never strands someone who already traded you.

The core keeps an `open` flag per module, session-only like today's `isOpen`.

### Panel

Rows grow taller with the number of jobs: the name line, the original message line, then one line of job buttons (portal icon, enchant icons, or candidate buttons). The existing sections (Pending, In group, Didn't pay), the Ban and X buttons, the tooltip, the drag and resize grip, and position saving are unchanged. The panel keeps an 8-row pool; with taller rows the builder may reduce the pool to whatever fits, as long as at most `maxCustomers` customers plus the "Didn't pay" rows still show.

### Settings

- Core: everything that exists today stays.
- Portals: `minPayment`, `portalSeconds`, `runeWarn`, `inviteMsg`, `askMsg`, `partyMsg`, `paidMsg`, `announceCast`.
- Enchanting: `enchantInviteMsg`, `enchantDoneMsg` ("All done, thanks! Any tip is appreciated." whispered when all of a customer's enchants are done).
- Existing keys keep their names so saved settings carry over.

### Saved data migration

On load, old customers aren't saved (they're session-only), so nothing to migrate there. `cfg`, `profit`, `banned`, `log`, `pos`, `width` load as they are. `recipes` is new.

### Where enchant requests are read

Enchanting only invites people near you (user decision): whispers, /say, /yell and General. Trade and other global channels count only when the existing "invite from anywhere" setting is on, the same setting portals use. Portals' Trade exception for messages that name your city as the start ("from uc to org") stays portal-only.

## Must verify on the client before building on it

1. `/cast <enchant>` followed by `/click TradeRecipientItem7ItemButton` in one secure macro applies the enchant to the trade slot.
2. The Classic Craft API (`GetNumCrafts`, `GetCraftInfo`, `GetCraftReagentInfo`, `GetCraftReagentItemLink`) exists on client 1.60.1 and lists enchants. If enchanting uses the TradeSkill API there instead, read it through that.
3. Whether a cast enchant on the trade slot uses up the reagents only on trade completion.

4. A normal (non-secure) button can fill the player's trade slots with `C_Container.SplitContainerItem` / `PickupContainerItem` and `ClickTradeButton`. If not, returns fall back to tracking only, with the row listing what's owed.

The first task of the plan should be a small in-game spike that checks these.

## Left to the builder

- Exact file boundaries inside each module.
- Row layout details and the pool size.
- Exact keyword and nickname lists beyond the examples above; the user will tune them.
- How the module table is stored and iterated in the core.
