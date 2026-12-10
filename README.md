# MageShop

A World of Warcraft Forever addon for selling mage portals and enchants. Portal buyers pay first; enchant buyers trade the mats first.

- Invites buyers from portal requests in chat. "WTB port" with no city gets a whisper asking where to.
- Only invites people in your city: whispers, /say, /yell and General, or Trade when they name your city as the start ("wtb port from uc to org").
- One customer per city at a time, and no new invites while a portal is up, so nobody hops through for free.
- One button does the next step: cast once they've paid, or kick when they're done or didn't pay. Each row also has its own portal button.
- Tracks buyers who are already in a group until they invite you.
- Marks each customer as not paid yet, paid, or didn't pay (including anyone who takes a portal they didn't pay for).
- Ban button for non-payers. Banned players are never invited.
- Tells the party which portal you're casting, and can put a star marker on you.
- Shows your Runes of Portals and warns when you're low.
- Tracks profit per day and in total.
- Stays quiet in chat. `/ms unpaid` lists everyone who didn't pay.
- Enchants: invites people nearby who name a specific enchant ("lf chanter crusader", "ench agi boots"). "LF enchanter" on its own is ignored. When a request fits several enchants you know, the row shows each one and you click the right one.
- Each enchant gets its own button on the row. It lights up once their mats (from earlier trades plus what's in the open trade) cover it and their item is in the "will not be traded" slot. One click casts it onto the item.
- The row says which mats are still missing, and any extra they traded. A Return button puts what they're owed back into the trade window, for a cancelled order or leftovers.

## Install

Copy or symlink this folder into `World of Warcraft\_forever_\Interface\AddOns\MageShop`. The folder must be named `MageShop` to match the `.toc`.

## Use

- **Portals: closed** and **Enchants: closed** on the panel open each store separately. Both start closed every login. Closing a store only stops new invites.
- Open your enchanting window once on each enchanter so MageShop learns your recipes and their mats.
- Enchant buyers trade you the mats, then put their item in "will not be traded". Gold is a tip.
- Click the big button, or bind it with a macro: `/click MageShopButton`.
- `/ms` (or `/ms toggle`) shows or hides the panel, `/ms show` and `/ms hide` set it, drag the bottom-right corner to make the panel wider, and it keeps its visibility, position and width across reloads, `/ms config` opens the settings, `/ms unpaid` shows who didn't pay, `/ms banned` and `/ms unban Name` manage bans (also in the settings).

Settings are under Esc > Options > AddOns > MageShop: show the panel, invite from anywhere, sound on invite, show profit, star marker, timeouts and group size, then a section per store: minimum payment, portal duration and messages for portals, and the invite and done whispers for enchants.

## Tests

The matching, invite and mats rules live in `Core/Logic.lua`, `Portals/Logic.lua` and `Enchanting/Logic.lua`, which don't touch the WoW API. Run `lua tests/test_core.lua && lua tests/test_portals.lua && lua tests/test_enchanting.lua` from the repo root.

Buyer nicknames for enchants ("crusader", "15 agi") are in the `NICKNAMES` list in `Enchanting/Logic.lua`.

## License

MIT. See [LICENSE](LICENSE).
