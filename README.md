# MageShop

A World of Warcraft Forever addon for selling mage portals, pay first.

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

## Install

Copy or symlink this folder into `World of Warcraft\_forever_\Interface\AddOns\MageShop`. The folder must be named `MageShop` to match the `.toc`.

## Use

- **Open shop** on the panel starts taking requests. It starts closed every login.
- Click the big button, or bind it with a macro: `/click MageShopButton`.
- `/ms` (or `/ms toggle`) shows or hides the panel, `/ms show` and `/ms hide` set it, drag the bottom-right corner to make the panel wider, and it keeps its visibility, position and width across reloads, `/ms config` opens the settings, `/ms unpaid` shows who didn't pay, `/ms banned` and `/ms unban Name` manage bans (also in the settings).

Settings are under Esc > Options > AddOns > MageShop: show the panel, invite from anywhere, sound on invite, show profit, star marker, minimum payment, timeouts, portal duration, group size and the whisper and party messages.

## Tests

The matching and invite rules live in `Logic.lua`, which doesn't touch the WoW API. Run `lua tests/test_logic.lua` from the repo root.

## License

MIT. See [LICENSE](LICENSE).
