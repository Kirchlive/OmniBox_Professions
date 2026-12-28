<h1 align="center"><img src="Docs/media/logo.png" width="96" alt="OmniBox Professions logo"><br>OmniBox Professions</h1>

**One window for all twelve professions in World of Warcraft: Forever, from the recipe through the shopping list to the finished craft.**

It replaces Blizzard's profession window: recipes and their sources, materials across your characters, shopping at the Auction House and at vendors, leveling routes from 1 to 300 and the crafters of your guild.

<p align="center"><img src="Docs/media/00-tour.gif" width="800" alt="A tour through the window: recipes, materials, shopping list, specializations, guild crafters and the leveling guide"></p>

*The pictures show sample characters, a sample guild and loaded market data.*

[CurseForge](https://www.curseforge.com/wow/addons/omnibox-professions) · [Install](#install) · [First craft](#your-first-craft) · [Features](#features) · [In detail](#features-in-detail) · [Prices](#prices-and-profit) · [Settings](#settings) · [Commands](#commands) · [Limits](#limits) · [Questions](#questions) · [License](#license-and-credits)

## Install

**With an addon manager**: install [OmniBox Professions from CurseForge](https://www.curseforge.com/wow/addons/omnibox-professions). Updates come by themselves then.

**By hand**:

1. Download the zip file from the [latest release](https://github.com/Kirchlive/OmniBox_Professions/releases/latest) and unpack it.
2. Place the folder `OmniBox_Professions` in `World of Warcraft/_forever_/Interface/AddOns/`. The file `OmniBox_Professions.toc` must sit directly inside it.
3. Start the game, or type `/reload` if you are already logged in.
4. Press your profession key, click the minimap button or type `/obp`.

> [!NOTE]
> Use the zip of a release, not **Code > Download ZIP**: only the release contains the Auction House prices of all markets for the first start. The source holds one own scan (EU, PvE, Horde).

You need World of Warcraft: Forever (interface 16001). No other addon is required.

<details>
<summary>Switching from Forever Profession Master</summary>

On a fresh installation, OmniBox copies the available settings, recipes, queue and shopping list from Forever Profession Master. If both addons are loaded, OmniBox stays inactive for that session, disables Forever Profession Master for the next load and asks you to type `/reload`. The old addon's saved data is not changed.

</details>

To remove OmniBox, delete the folder. Blizzard's window is back at the next start.

## Your first craft

1. Pick a recipe in **CRAFT** and click **ADD QUE**.
2. Open **SHOP**: the missing materials are already there, with what your bags, bank, mailbox and other characters hold.
3. Visit the Auction House or a vendor. The list opens beside it, each click on **BUY** buys what is needed.
4. Go to the anvil, fire or loom the recipe asks for and click **CRAFT QUE**. One click makes the whole amount of an entry.

## Features

1. **Favorites list** – recipes of all professions in one list
2. **Crafting queue** – one click makes the whole amount of an entry
3. **Shopping list** – your queue writes the list of missing materials
4. **Auction House buying** – one click per material, a changed price waits for a second click
5. **Vendor buying** – one click for everything the vendor has from your list
6. **Leveling guide 1–300** – balanced, by price or by time, with materials and cost
7. **Profit** – material costs and profit in the recipe list, daily sales in the details
8. **Gear upgrades** – gain in % and points for every specialization of your class
9. **Guild crafters** – who can make it, and who is online
10. **Search every recipe** – one search across all twelve professions
11. **Stock everywhere** – bags, bank, mailbox and alts in one number
12. **Buy or craft** – compare buying bars, bolts and parts with making them
13. **Map pins** – the way to the nearest source, then to the next one
14. **Material uses** – every recipe a material is used in
15. **Trade enchanting** – finds the enchant from the materials in the trade window
16. **Trainer window** – what you can learn here, with its price
17. **Recipes to learn** – your wish list with source, price and status
18. **Cooldown tracker** – the profession cooldowns of all your characters
19. **Specializations** – see what you know and own before you switch
20. **Filters** – by skill-ups, materials on hand, source or slot
21. **Sorting** – by profit, quality, level and more, with own options on every page
22. **Known by alts** – your other character may already know the recipe
23. **Missing tools** – know what is missing before you stand at the anvil
24. **Keep for later** – materials a later step of the guide still needs
25. **Detachable queue** – drag it out of the window and keep it in view
26. **The right tooltip** – item, recipe or pattern, depending on where you point
27. **Chat links** – Shift-click links the item, the recipe or the pattern
28. **Arrow keys** – step through the recipes without the mouse
29. **Remembers your place** – every profession opens where you left it
30. **Settings** – decide what opens, shows and is shared
31. **Consumables** – nearly 800 consumables with price, stock, cooldown and source, restocked with one click

## Features in detail

### Recipes

- **All recipes**, including those you have not learned yet
- **Where to get them**: trainer, vendor, quest or drop. One click sets a map pin on the nearest source, the next click shows the next one
- **Search, sort and filter** by skill-ups, materials on hand, profit, quality, slot and more
- **Known by alts** and **missing tools** are shown before you start
- **Crafting queue** that you can drag out of the window and keep in view
- **Recipes to learn**: a wish list with source, price and status
- **Chat links and arrow keys**: Shift-click links the item, the recipe or the pattern, the arrow keys step through the list
- **Remembers your place** in every profession

› Open: **CRAFT**

<details>
<summary>Pictures: map pin, known by alts, missing tools, recipes to learn</summary>

<img src="Docs/media/08-map-pin.gif" width="800" alt="A click on the source of a recipe sets a map pin, the next click moves it to the next source">

<img src="Docs/media/25-known-by-alts.gif" width="800" alt="The recipe details name the other characters who already know the recipe">

<img src="Docs/media/24-missing-tools.gif" width="800" alt="The recipe details name the tool that is missing">

<img src="Docs/media/17-learn-and-recipes.gif" width="800" alt="The wish list shows recipes to learn with source, price and status">

</details>

### Favorites

- **One list** for the starred recipes and materials of all professions
- **Search everything**: here the search covers the recipes of all twelve professions

› Open: **Favorites** at the top of the sidebar

<details>
<summary>Pictures: favorites, search over all professions</summary>

<img src="Docs/media/19-favorites.gif" width="800" alt="Recipes of several professions are starred, then the Favorites list shows them together">

<img src="Docs/media/10-all-professions-search.gif" width="800" alt="One search lists the matching recipes of all twelve professions">

</details>

### Shopping list

- **Writes itself** from the queue
- **Counts what you have** in bags, bank, mailbox and on your other characters
- **Buy or craft**: compares the price of bars, bolts and parts with making them yourself
- **At the Auction House**: each click buys one material. If its price went up, it shows **NEW PRICE** and waits for a second click
- **At a vendor**: one click buys everything they have from your list

> [!IMPORTANT]
> The buy buttons spend your gold. Check amount and total first.

› Open: **SHOP**, or visit the Auction House or a vendor

<details>
<summary>Pictures: shopping list, buy or craft, Auction House, vendor</summary>

<img src="Docs/media/01-recipe-to-shopping-list.gif" width="800" alt="Recipes are added to the crafting queue, then the shopping list shows exactly their missing materials">

<img src="Docs/media/13-buy-or-craft.gif" width="800" alt="The shopping list compares buying an intermediate product with crafting it">

<img src="Docs/media/02-auction-shopping.gif" width="800" alt="Beside the Auction House the BUY button takes one material after the other and stops at a changed price">

<img src="Docs/media/18-vendor-list.gif" width="600" alt="Beside a vendor one click buys all threads and dyes of the shopping list">

</details>

### Consumables

- **Every consumable in one list**: flasks, elixirs, potions, food, weapon oils and poisons, scrolls, bandages, PvP goods, camp items and more
- **Stock amounts**: set how many you want to have, **SHOP ALL** puts what is missing on the shopping list, **SHOW STOCK** lists only what you set
- **Prices** from the Auction House or the vendor. What nobody sells shows what the materials it is traded for cost
- **Details**: where it comes from, which cooldowns it does not share, what it replaces and how many guild members can make it
- **Filters** for your level, your class and the strongest rank for raids

› Open: **CONSUMABLES** in the title bar

### Leveling guide 1–300

- **Your route** from your current skill: balanced, by price or by time
- **All materials and the estimated cost** up front, one click puts them on the shopping list
- **Every step** with its crafts, skill range and trainer visits. You can swap a step for another recipe
- **Keep for later** shows which materials a later step still needs

› Open: **SKILL**

<details>
<summary>Pictures: leveling guide, materials to keep</summary>

<img src="Docs/media/04-skill-guide.gif" width="800" alt="The leveling guide lists all materials, the total cost and every step of the route">

<img src="Docs/media/22-keep-materials.gif" width="800" alt="The guide lists the materials a later step still needs">

</details>

### Gear upgrades

- **Green arrow** on crafted gear that beats what you wear
- **Gain in percent and points** for the specializations of your class, in the tooltip
- **Your priorities**: choose in the settings which specializations it shows and what tanks and healers value

<details>
<summary>Picture: gear upgrades</summary>

<img src="Docs/media/03-gear-upgrades.gif" width="800" alt="The tooltip of a crafted item shows the gain for every specialization of the class">

</details>

### Guild crafters

- **Who can make it**: every known crafter of a recipe, and who is online
- **Click a member** to see all they can craft
- **Whisper**: with a recipe selected, a click on a crafter opens a whisper with its link

› Open: **GUILD**

<details>
<summary>Picture: guild crafters</summary>

<img src="Docs/media/05-guild-directory.gif" width="800" alt="The guild page lists recipes with their crafters and shows who is online">

</details>

### Materials, specializations and cooldowns

- **MATS**: every recipe a material is used in, with your stock and its price
- **SPEC**: the recipes you know and the items you own of each specialization, before you switch
- **CD TRACKER**: the profession cooldowns of all your characters, with an alert when one is ready

<details>
<summary>Pictures: material uses, stock everywhere, specializations, cooldown tracker</summary>

<img src="Docs/media/11-material-uses.gif" width="800" alt="A material with all recipes that use it">

<img src="Docs/media/14-stock-everywhere.gif" width="800" alt="A material with the amounts in bags, bank, mailbox and on other characters">

<img src="Docs/media/15-specializations.gif" width="800" alt="Learned recipes and owned items of a profession specialization">

<img src="Docs/media/12-cooldown-tracker.gif" width="800" alt="Cooldowns of three characters and the alert">

</details>

### Trading and training

- **Trade enchanting** finds the matching enchants from the materials in the trade window
- **Trainer window**: a short list of what you can learn here, with price and **LEARN** button

<details>
<summary>Pictures: trade enchanting, trainer</summary>

<img src="Docs/media/09-trade-enchanting.gif" width="600" alt="The materials in the trade window lead to the matching enchant">

<img src="Docs/media/16-trainer-recipes.gif" width="600" alt="The recipes a trainer offers, each with a LEARN button">

</details>

## Prices and profit

The recipe list shows material costs and profit and can be sorted by profit. The prices come from four places, and the newest one counts:

- **The release**: every release brings Auction House prices for all regions, rulesets and factions, so you have prices from the first start. Source: Blizzard Entertainment, Game Data API. They count for 28 days and are marked "Blizzard data".
- **Your visits**: when you open the Auction House, OmniBox reads the current listings by itself, at most every 15 minutes. No button needed. A full read takes about 45 seconds; if you close earlier, it keeps what it has. The chat tells you when it starts and how many prices were updated. The goblin houses are kept apart.
- **Your searches**: prices you see in your own Auction House searches are picked up as well.
- **Other players**: OmniBox users share their Auction House prices with each other, see [Price sharing](#price-sharing).

Each price shows its age. If a material has no price yet, the details show the known part of the costs and name what is missing.

### Price sharing

Players with OmniBox share the prices of their Auction House scans over a hidden chat channel, only within the same region, ruleset and faction. This is **on** by default. Turn it off with **Share Auction House prices with other players** in the settings, then OmniBox neither sends nor receives prices.

- **What is sent**: item numbers, prices and the time of the scan. No gold, no inventory, no characters, nothing you bought or sold.
- **What others can see**: like every chat message, the game attaches your character name as the sender. OmniBox does not store names.
- **How shared prices are used**: they are marked as "other players", never overwrite your own and expire after 7 days. If the reports contradict each other, OmniBox shows none of them.
- They come from other players and can be wrong. Check the price before you buy.

<details>
<summary>Picture: recipes sorted by profit</summary>

<img src="Docs/media/06-profit.gif" width="800" alt="The recipes of several professions sorted by profit, with loaded market data">

</details>

## Settings

Open them with the gear icon in the title bar, a right-click on the minimap button or `/obp settings`.

| Switch | Default |
|---|---|
| Use OmniBox Professions instead of Blizzard's profession window | on |
| Profession key opens OmniBox Professions | on |
| Minimap button | on |
| Read compatible guild profession data from other addons | on |
| Request profession data when opening Guild | on |
| Share my recipes with my guild (OmniBox Professions users) | **on** |
| Share Auction House prices with other players (OmniBox Professions users) | **on** |
| Open the enchanting window in trades (enchanters) | on |
| Show gear upgrades (arrow and tooltip) | on |

The window scale is there too.

**Prefer Blizzard's window?** The icon beside the gear opens it. To bring it back for good, turn off the first two switches.

## Commands

| Command | Effect |
|---|---|
| `/obp` | Open or close the window |
| `/obp craft` | Browse recipes |
| `/obp shopping` | Open the shopping page |
| `/obp queue` | Open the shopping list for your queue |
| `/obp guide` | Open the leveling guide |
| `/obp settings` | Open the settings |
| `/obp scale 1.1` | Set the window scale, from 0.75 to 1.35 |
| `/obp reset` | Reset window position and scale |
| `/obp errors` | Show the errors recorded in this session |
| `/obp help` | List the common commands |
| `/mappin mapID x y` | Place a map pin at percent coordinates |

`/tb` and `/toolbox` work like `/obp`. You can set a key of your own under **Key Bindings > AddOns**.

## Limits

- The game asks for a click for every craft and every purchase. OmniBox does nothing on its own.
- Trainers, vendors and drops are what players recorded in Forever. What nobody has seen yet reads "Location unknown", what is not in the game yet reads UNAVAILABLE.
- Fishing shows which fish players caught in 18 zones, not the skill a zone needs.
- Daily Sales is an estimate: listings that disappeared, so cancelled ones count too.
- Leveling routes and gear upgrades are calculations, not guarantees. Set bonuses are not counted, and most use and proc effects are not rated.
- OmniBox only knows your other characters after you logged in with them once.

## Questions

**Does it buy or craft by itself?**  
No. Nothing is bought without your click, and every queue entry needs a click of its own.

**Why is another character missing?**  
Log in with it once and open its professions. OmniBox only knows characters it has seen.

**Why does nobody appear as crafter?**  
The guild page shows what members' addons report. An empty result means that nobody has reported the recipe, not that nobody can make it.

**How exact are routes and gear upgrades?**  
They are estimates. Set bonuses are not counted, and most use and proc effects are not rated.

**Why does a recipe read UNAVAILABLE or "Location unknown"?**  
UNAVAILABLE: the content that teaches it is not in the game yet, or nobody can learn it. "Location unknown": no player has recorded where it comes from yet.

**A trainer or vendor is not where the pin says.**  
World of Warcraft: Forever is still changing, so sources can be outdated. Please report it.

**The window is off-screen.**  
Type `/obp reset`.

## Technical details

| | |
|---|---|
| Version | 2.4.1 |
| Game | World of Warcraft: Forever, interface 16001 |
| Languages | English, German |
| Dependencies | none, no embedded libraries |
| Data | more than 2,200 recipes of 12 professions, shipped with the addon |
| Saved data | `OmniBoxProfessionsDB` for the account, `OmniBoxProfessionsCharDB` for each character |
| License | [MIT](LICENSE.txt), sources and credits in [NOTICE.txt](NOTICE.txt) |

**What it changes in the game**

- **Profession window**: while the replacement is on, OmniBox unregisters the event `TRADE_SKILL_SHOW` from Blizzard's dispatcher, so Blizzard's window does not open by itself. Turning the switch off registers it again. Linked and guild recipe lists still open in Blizzard's window.
- **Profession key**: your key gets an override binding to OmniBox. Your saved key bindings stay as they are.
- **Tooltips**: item tooltips get the gear upgrade lines. Tooltips that belong to OmniBox get its look.

**What it does only on your click**

- Every craft, every purchase and every recipe learned from a trainer needs your click. A click on a queue entry makes its whole amount, and one click at a vendor buys all matching materials.

**What it sends**

- With **GUILD** open, it asks compatible addons in your guild for their profession data over the game's addon channel. Reports expire after 30 days.
- The recipes you have learned go to guild members who use OmniBox, with your character name. This is **on** by default, turn it off with **Share my recipes with my guild** in the settings.
- Prices of your Auction House scans go to other OmniBox users over a hidden chat channel. This is **on** by default, see [Price sharing](#price-sharing).

<details>
<summary>Guild addons it can read</summary>

OneForAll, WhoCanForever, AllForOne, GuildOS, GuildY, KinFolk, Profession Master, GuildCraftSync, Recipe Registry, Ultimate Profession Master, ForeverGuild+, GuildUnionChat and Guild Forge. You do not need to install them. What you see depends on their versions and on what the members' addons send.

</details>

<details>
<summary>Folder structure</summary>

| Folder | Content |
|---|---|
| `Core` | namespace, saved data, settings, slash commands |
| `Data` | recipes, trainers, sources, routes and stat weights as Lua tables |
| `Modules` | logic: queue, shopping, Auction House, guide, guild, gear |
| `UI` | window, pages and widgets |
| `Locales` | translations, English is the base |
| `Media`, `Docs/media` | logo, pictures of this page |

</details>

## Help and contributions

- **Something does not work**: type `/obp errors` before you reload and [open an issue](https://github.com/Kirchlive/OmniBox_Professions/issues/new/choose) with its text, the addon version, your client language and what you clicked.
- **A trainer, vendor or drop is wrong or missing**: tell us what you saw in the game and where. Please do not copy from other databases or addons, their licenses often forbid it.
- **Changes**: [CHANGELOG.md](CHANGELOG.md). **What is sent and stored**: [PRIVACY.md](PRIVACY.md).

## License and credits

OmniBox Professions is available under the [MIT License](LICENSE.txt). Keep the copyright and permission notices when you redistribute copies or substantial portions of it. The profession data come from the game client and from projects that allow their use. If you pass the data on, keep the credits of [NOTICE.txt](NOTICE.txt) too.

If you reuse the code, we would also appreciate a credit in your README or project description. This is voluntary. Suggested wording:

> Includes code from OmniBox Professions by the OmniBox Professions contributors.

**Data sources**

- Data from Efficient Games (https://efficient.games), licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/): trainers, vendors, prices, places and loot recorded by players
- [Polestar](https://github.com/Polestar-Guides/polestar) recordings, licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
- [AllTheThings](https://github.com/ATTWoWAddon/AllTheThings), [Tradebook](https://github.com/TankerALane/Tradebook) and [Tylesser - Data](https://github.com/Tylesser/TylesserData), MIT License
- Auction House prices: Blizzard Entertainment, Game Data API

Thanks to everybody who records and shares what Forever is like, and to Forever Profession Master, mythicsim, Sixty Upgrades, Icy Veins and Wowhead.

World of Warcraft is a trademark of Blizzard Entertainment, Inc. This project is not affiliated with or endorsed by Blizzard.
