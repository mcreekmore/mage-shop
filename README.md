# MageShop

A World of Warcraft Classic addon for selling mage portals, pay first.

- Watches chat for portal requests and invites the buyer right away.
- "WTB port" with no city still gets an invite from nearby channels, with a whisper asking where to; their answer by whisper or party chat sets the destination.
- Takes one customer per destination at a time. If someone in the group already wants that city, or any portal is still up, the request is skipped, so nobody can hop through your portal without paying. A request with no city needs a buying word ("wtb", "lf", "can", "pls" and so on), so a whisper like "is that your port?" doesn't get an invite.
- A single button does the next step: casts the portal once the customer has traded you gold, or kicks someone who hasn't paid or is done.
- Only sells to people near you: listens to whispers, /say, /yell and General. Trade and global channels reach every city, so a request there only counts when it names your city as the start ("WTB port from uc to org" while you're in Undercity), unless you turn on "Invite from anywhere". Anyone who still joins from another zone gets a "Kick (not here)" button.
- If the buyer is already in a group, they show as "pending" until they invite you. Accept and they're tracked like anyone else. In their group, kick buttons become "Leave group".
- Doesn't print to chat. Customers show in a small panel with their status, what they paid and the message they sent (hover for the full text). The x on a row kicks or removes them.
- Tracks what customers pay you per day and in total. The panel shows today and the total (can be turned off), and the settings page shows today, the last 7 days and the total.
- Each row starts with a payment mark: a gray dash until they pay, a green check once they have, and a red x if they left without paying. Anyone who hasn't paid gets a Ban button that kicks and bans them. Someone who takes a portal they didn't pay for is marked "took portal" and moves to "Didn't pay" right away. Those who left stay on the panel until you dismiss them with the x or click Ban. Banned players are never invited. You can see and unban them in the settings, or with `/ms banned` and `/ms unban Name`.
- Logs every customer. `/ms unpaid` lists the ones who never paid.

## Install

Copy or symlink this folder into `World of Warcraft\<client>\Interface\AddOns\MageShop`. The folder must be named `MageShop` to match the `.toc`.

## Use

- **Open shop** on the panel starts taking requests. It starts closed every login.
- Click the big button, or bind it with a macro: `/click MageShopButton`.
- `/ms` shows or hides the panel, `/ms config` opens the settings, `/ms unpaid` shows who didn't pay.

Settings are under Esc > Options > AddOns > MageShop: invite from anywhere, sound on invite, show profit, star marker, minimum payment, timeouts, portal duration, group size and the whisper and party messages.

## Tests

The matching and invite rules live in `Logic.lua`, which doesn't touch the WoW API. Run `lua tests/test_logic.lua` from the repo root.

## License

MIT. See [LICENSE](LICENSE).
