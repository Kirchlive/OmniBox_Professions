# Changelog

## 2.4.1 (2026-12-28)

**Prices**
- Fresh prices for the first start: all 24 markets, evening of 28 December (source: Blizzard Entertainment), merged with own Auction House scans. For every item the price seen last counts.
- The source code now holds the prices of one market (EU, PvE, Horde) from an own scan. The prices of all markets are in the release.

## 2.4.0 (2026-12-28)

**New: Consumables**
- A page of its own for nearly 800 consumables of every class, in 13 groups from flasks to reagents. Open it with **CONSUMABLES** in the title bar.
- Set how many you want in stock. **SHOP ALL** puts what is missing on the shopping list, **SHOW STOCK** lists only what you set.
- Prices from the Auction House or the vendor. What nobody sells shows a converted price: one Juju Might costs what one Frostmaul E'ko costs.
- The details say where an item comes from, which cooldowns it does not share, what it replaces and how many guild members can make it.
- Filters for your level, your class and the strongest rank for raids. What cannot be had now, like holiday food out of season, reads "not available now".

**Prices**
- The prices for the first start now hold Daily Sales and the consumables.
- The Auction House scan keeps the prices of consumables too.

**Window**
- In the lists the status colour of a row stays visible while it is selected.
- The line below the title reads "Forever Craft Companion".

## 2.3.0 (2026-12-27)

First public release. Toolbox, the private beta, is now OmniBox Professions.

**Data**
- The whole profession database is built anew. All data come from the game client and from projects that allow their use, see [NOTICE.txt](NOTICE.txt).
- Learn ranks, trainer fees and vendor prices as players saw them in Forever.
- Recipes whose content is not in the game yet read UNAVAILABLE instead of naming a place.
- Leveling routes calculated from these data.

**Prices**
- Auction House prices of all regions, rulesets and factions for the first start (source: Blizzard Entertainment).
- Prices refresh by themselves when you open the Auction House, at most every 15 minutes, and from your own searches.
- OmniBox users share the prices of their scans. On by default, switch in the settings.
- Every price shows its age and source, recipe details name the materials without a price.
- Daily Sales, an estimate from listings that disappeared.

**Window**
- Gear upgrades: a green arrow on crafted gear that beats yours, percent and points for every specialization in the tooltip.
- New pages for materials, specializations and the cooldowns of all characters. New logo and title bar.
- Sharing your recipes with guild members who use OmniBox is on by default.
- Switch for the enchanting window that opens in a trade.

**Coming from the Toolbox beta**
- Delete the folder `Toolbox`. Your settings are not lost: they stay in Toolbox's file, OmniBox starts with new ones.
- `/obp` opens the window, `/tb` and `/toolbox` still work. A key you bound to Toolbox has to be bound again.
