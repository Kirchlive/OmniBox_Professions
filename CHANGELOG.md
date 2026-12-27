# Changelog

## 2.3.0 (2026-12-27)

New version number. The addon itself is the same as 2.1.0.

## 2.1.0 (2026-12-27)

First public release. Toolbox, the private beta, is now OmniBox Professions.

**Data**
- All profession data come from the game client and from projects that allow their use, see [NOTICE.txt](NOTICE.txt).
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
