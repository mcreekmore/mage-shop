# Seller ad and customer queue

## Why

Matt wants to advertise his shop in local channels and turn the replies into customers through the existing auto-invite flow, without opening a way to ride a portal for free. Buyers who whisper while he's busy should hear back and get invited once there's room, instead of getting silence.

## Goals

- A customizable ad, sent to chosen channels with one click on the panel.
- Buyers reply by whispering their destination. A whisper that names a city already becomes a portal job today, so this flow needs no new parsing.
- A whisper that gets blocked (portal open, that city already taken, shop full) gets one reply and a place in line. When there's room, the buyer is invited automatically.

## Non-goals

- Replies to the ad in /say, General, or other public channels. Public requests keep working as they do now. When one is blocked, nobody gets a reply and it isn't queued.
- New reply parsing (bare "inv", "1", "me").

## Anti-goals

- No path into the group without a destination. A buyer who hasn't paid and has no city named can sit in the group and step into someone else's portal.
- A queued buyer gets around `canInvite`.

## Approaches considered for busy whispers

1. Reply only and ask them to whisper again. Small, but the buyer does the work.
2. Queue silently and invite later. Friendlier, but the buyer doesn't know they're in line.
3. Silence (today). Buyers think they were ignored.

**Picked: 1 and 2 together.** One reply that says they're in line, followed by an automatic invite.

## Design

**Ad.** New core options: `adMsg` (default "Portals to all cities! Whisper me your city.") and `adChannels` (default `y, 1`; each entry becomes a `/<entry> <adMsg>` macro line). There's a secure macro button on the panel, like the star button. It is plain text with no `%s` placeholders. Trade (`/2`) is left out of the default because it only works in cities.

**No invite without a city (Claude's call, from "they whisper me their destination").** When a portal request has no city ("port?"), send `askMsg` as a whisper and don't invite. The buyer is invited once they whisper a city. Enchanting jobs are unchanged.

**Queue.**
- The customer list gets a new state, `queued`. It isn't in `ns.ACTIVE`, so it doesn't count toward `maxCustomers` and doesn't block its city in `M.canInvite`.
- In `onChat`, a whispered request that fails `ns.canInvite` is added as `queued`, and the buyer gets `busyMsg` (no args; default "Busy right now. You're next in line, I'll invite you in a minute or so."). Requests that weren't whispers keep today's behavior.
- A queued buyer who whispers again goes through the normal `merge` path and gets no second reply. Naming a new city updates their job.
- `ns.refresh` takes the oldest `queued` customer that passes `ns.canInvite` and invites them the usual way (`InviteUnit` and invite whisper, state `invited`, `t = now`). At most one per refresh.
- A queued buyer is dropped after `queueTimeout` (180s) with no whisper and no log entry. Whispering again puts them back in line.
- A "Queued" section on the panel. The X button removes them.
- A banned buyer is never queued, the same check `onChat` already does.

## Left to the builder

The panel placement of the ad button, how the options page lays out the two new fields, and test coverage in `tests/test_core.lua` for queue promotion, expiry, and no-city requests.
