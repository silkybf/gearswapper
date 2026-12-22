# GearSwapper

GearSwapper switches equipment sets when you change talent groups. It also equips your riding gear when you mount in **World of Warcraft: Forever** and restores what you were wearing when you dismount. You only need one riding set in Equipment Manager.

The addon remembers individual items before each swap, including which copy of an item you wore and which slots were empty. Switch between raid gear, PvP gear, or an unsaved mix between rides without updating a return set.

**Version 1.8.0** · WoW Forever 1.60.1 · Settings are saved per character.

## Installation

1. [Download the latest build](https://github.com/silkybf/gearswapper/archive/refs/heads/main.zip) and extract the ZIP.
2. Rename the extracted folder containing `GearSwapper.toc` and `GearSwapper.lua` to `GearSwapper`.
3. Move that folder into `World of Warcraft/_forever_/Interface/AddOns/`.
4. Restart WoW and enable GearSwapper in the AddOns menu.

## First ride

1. Put on your riding gear and save it in Equipment Manager as **Mount**. If you already have a set called **Riding Gear**, for example, type `/gswap mount Riding Gear` instead.
2. Equip your everyday gear. Keep your riding items in your bags.
3. Mount to equip the riding set. Dismount to restore your previous gear one slot at a time.

Flight paths do not trigger riding gear. Pending swaps resume after landing. If you already have the riding set equipped when you mount, GearSwapper skips the swap.

You can change riding sets while mounted. GearSwapper keeps the original items for slots already saved and records newly affected slots before switching sets.

## Gear for each spec

1. Activate your first spec and type `/gswap list` to check your saved set names.
2. Use `/gswap spec Tank Gear` to bind **Tank Gear** to the active talent group.
3. Switch to your other spec and use `/gswap spec Heal` to bind **Heal**.

Use your own set names. Binding a set equips it immediately when enabled and safe.
Switching to an unassigned group leaves your gear alone. A spec change while
mounted waits until dismount, when GearSwapper restores your previous items
before applying the new spec set. Avoid enabling another addon's automatic
spec swaps at the same time.

## Settings

Open **Settings → AddOns → GearSwapper**. Changes apply immediately to this
character. Upgrading keeps your existing assignments and dungeon preference.
New switches default to on.

- **Enable GearSwapper** controls all automatic swaps. Disable mount or talent
  swaps separately if you only want one feature.
- **Riding set** lists your Equipment Manager sets. If a set is marked missing,
  choose its replacement after renaming or deleting it.
- **Primary spec** and **Secondary spec** let you configure either talent group
  without switching specs. Choose **Unassigned** to remove a binding.
- **Dungeons** and **Raids** independently allow both kinds of swaps. Skipped
  spec changes are not replayed when you leave.
- **Retry** resumes pending work after you resolve a problem. GearSwapper still
  restores your previous items when you turn off riding swaps. While mounted,
  a pending restore is normal.

### Notifications and minimap

Both options start off. **Chat notifications** shows confirmed swaps in chat.
Enable **Minimap button** to open settings with a left-click, toggle GearSwapper
with a right-click, or drag the button around the map.

## Fishing and crafting

Save a fishing set including your pole. **Before equipping the pole**, run
`/gswap fish Fishing Gear` with your set name. Wait for the swap before casting.
Use `/gswap stop` to restore both weapons and your other items. Mounting,
changing zones through a loading screen or reloading ends the session.

Open your own crafting window and type `/gswap profession Workshop` to assign
a set. Opening that profession equips it and closing it restores your gear.
This requires a window that exposes a profession ID. Keep bag space for weapons.
All activity assignments are optional and respect your instance preferences.

## Dungeon and raid outfits

Inside a dungeon or raid, run `/gswap instance Fire Resist` with a saved set name.
GearSwapper remembers that instance ID across visits and difficulties sharing
the same ID. The corresponding Dungeons or Raids checkbox must be enabled.
Leaving restores your previous gear. Mounting or crafting temporarily replaces
the instance outfit. Switching to an assigned spec takes priority for the rest
of the visit. Assign the instance set again to reactivate it.

## Chat commands

| Command | Action |
| --- | --- |
| `/gswap` | Show your current settings and available commands. |
| `/gswap list` | List available Equipment Manager sets. |
| `/gswap mount NAME` | Choose an existing riding set. Names can contain spaces. |
| `/gswap spec` | Show the active talent group and assigned set. |
| `/gswap spec NAME` | Assign a saved set to the active group. |
| `/gswap unspec` | Remove the active group's assignment. |
| `/gswap fish [NAME]` | Start fishing with a saved or previously assigned set. |
| `/gswap stop` | End fishing. |
| `/gswap profession [NAME]` | View or assign the open profession�s set. |
| `/gswap unprofession` | Clear the open profession�s assignment. |
| `/gswap instance [NAME]` | View or assign the current dungeon or raid outfit. |
| `/gswap uninstance` | Remove the current instance assignment. |
| `/gswap off` | Disable automatic swaps and restore any pending gear. |
| `/gswap on` | Enable automatic swaps. |
| `/gswap retry` | Retry a swap or restore after fixing a problem. |
| `/gswap cancel` | Show how to abandon a pending restore. |

## Troubleshooting

- **Dismounted in combat?** GearSwapper waits until combat ends. You may spend the fight in riding gear.
- **Missing set?** Run `/gswap list` and use the exact set name with `/gswap mount NAME`.
- **Incomplete restore?** Clear your cursor, make sure the original items are in your bags, free up bag space, then type `/gswap retry`.
- **Original item permanently gone?** Dismount, leave combat and run `/gswap cancel confirm` while alive and off a flight path. This permanently discards the remaining restore for this character. It leaves your settings intact. A queued spec set may equip immediately.

### Upgrading from 1.1

Version 1.2 stores your previous gear in the addon's per-character data. Once you have dismounted and confirmed your gear is back, you can delete the old **GS Return** set from Equipment Manager.

## Offline regression tests

From the repository root, run `lua5.1 tests/run.lua`. The suite loads
GearSwapper.lua with simulated game events, equipment, inventory and timers.
It stops at the first failed assertion. To run only the restoration checks,
use `lua5.1 tests/restore.lua`. GitHub Actions runs the full suite on pushes
and pull requests.

Each named scenario starts with a fresh simulated character. Use `fire(event)`
to deliver a registered event and `drain(seconds)` to advance the clock.
Calling `drain()` without an argument processes all pending callbacks.

These checks exercise the add-on logic. Verify actual inventory permissions,
event timing and saved-variable persistence in WoW Forever before release.
