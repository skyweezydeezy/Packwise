# Packwise

**All your bags in one window, sorted for you.** Packwise replaces the separate bag windows with one big bag that keeps itself in order. With [Coinwise](https://github.com/skyweezydeezy/Coinwise) installed, it splits your items into **Auction**, **Vendor** and **Keep**, with the most valuable items first.

Made for World of Warcraft: Forever (interface 16001). Works on its own; Coinwise is optional.

## Install

1. Exit WoW Forever.
2. Extract [`Packwise-0.1.0.zip`](https://github.com/skyweezydeezy/Packwise/raw/refs/heads/main/downloads/Packwise-0.1.0.zip) and copy the inner `Packwise` folder into `World of Warcraft\_forever_\Interface\AddOns`.
3. Check that `AddOns\Packwise\Packwise.toc` exists, start the game, and enable **Packwise** in the character screen's **AddOns** menu if needed.

## How to use it

Press **B** or click your backpack as usual. Packwise opens instead of the game's bags, and it also opens and closes with vendors, mailboxes and the bank.

| Section | What's in it | Order |
| --- | --- | --- |
| **Auction** | Items Coinwise would list on the auction house | Highest expected sale first |
| **Vendor** | Items worth more at a vendor, and gray junk | Highest vendor price first |
| **Keep** | Everything else | Hearthstone, quest items, food and potions, gear, trade goods, then the rest; best quality first |

Each section header shows how much its items should bring in. The bag re-sorts itself whenever your bags change, so there's nothing to click. Items aren't moved around inside your real bags, so sorting is instant and works in combat.

- **Right-click** an item to use it, or to sell it when a vendor is open. **Shift-click** links it, and dragging works as usual.
- **Alt-click** an item to change what Coinwise does with it (Keep, Vendor, Auction). **Alt-right-click** goes back to Coinwise's settings.
- Drop an item on the **empty slot** at the end to put it in your first free slot. Its number is how many slots are free.
- **Search** dims everything that doesn't match.
- **Restack** merges partial stacks of the same item to free up slots.
- **Sections** switches to a single list sorted by kind, if you'd rather not split by value.
- **Coinwise** opens Coinwise, for its settings or to start selling.

### Without Coinwise

Packwise still combines and sorts your bags. Gray items with a vendor price go to **Vendor** (highest price first) and everything else to **Keep**. Install Coinwise 0.2.0 or newer to get the **Auction** section and value-based decisions for everything else.

## Commands

- `/pack`: open or close the bag
- `/pack restack`: merge partial stacks
- `/pack split`: switch between sections and one list
- `/pack columns 8-20`: slots per row (default 10)
- `/pack scale 0.6-1.6`: window size
- `/pack off`: go back to the game's own bags (`/pack on` to switch back)
- `/pack reset`: move the window back

Bank bags and the keyring still open in the game's own windows.

## Part of the Forever Addons family

Packwise works on its own and also comes in the [Forever Addons](https://github.com/skyweezydeezy/ForeverAddons) bundle with:

- [Coinwise](https://github.com/skyweezydeezy/Coinwise): decides what to vendor, auction or keep, then sells it
- [Wayflare](https://github.com/skyweezydeezy/Wayflare): search NPCs on the World Map
- [RealmPulse](https://github.com/skyweezydeezy/RealmPulse): a movable latency light

Packwise has no minimap button, so it can't collide with the others: it opens wherever your bags do.

## Development

- `python scripts/package.py` builds `downloads/Packwise-<version>.zip`.
- `lua5.1 tests/test_sort.lua` tests the sorting and restacking logic.
- `lua5.1 tests/smoke.lua ../Coinwise/Coinwise` loads Packwise, and optionally Coinwise, into a fake client and checks the bag end to end. Leave out the path to test without Coinwise.

## License

Packwise is free software under the [GNU General Public License v3](LICENSE.md). A copy of the license ships inside the addon folder.
