# GryphonCraft

A World of Warcraft addon that improves the default profession window.

## Features

- **Shopping list:** a bag icon with a plus next to "Create" in the profession window adds the
  selected recipe with the amount next to "Create" to a list. Its own window, styled like the
  profession window, free or docked to its right or below it (option), shows all reagents the recipes
  need in total, how many you have (bags and, where crafting may use it, the bank) and how many are
  missing. The number of crafts can be changed in the list. A bag icon next to the chat link button
  opens or closes the list, as does a button next to the search box of the auction house (option).
  The number of crafts changes with "+" and "-" (Shift: 10). A click on a reagent searches it in
  the open auction house. The list is shared by all characters of the account (reagents can be
  gathered or crafted on several of them) and opens on login when it is not empty (option). A click
  on a recipe opens or selects it in the profession window, a second click crafts it; with the
  profession window open, a click on a reagent selects its recipe. Finished crafts are taken off
  the list.
- **Own characters' professions:** every character is remembered account-wide with its
  professions; the recipes of a profession are read when its window is opened. A reagent on the
  shopping list that one of your characters of the same faction and ruleset (PvE, PvP, RP, ...)
  can craft shows that profession's icon: e.g. bars for an engineer that your miner can smelt. A
  click adds that recipe, marked with the character's name, and what it crafts counts towards the
  reagent.
- **Who can craft it:** item tooltips name your characters that can craft the item, with the
  profession; characters of another faction or ruleset are gray (option). On login, a message names
  the recipes on the shopping list that this character crafts.
- **Crafting log:** an own tab on the right of the profession window, above the
  [WhatsTraining](https://www.curseforge.com/wow/addons/whatstraining) tab if that is installed,
  lists what your characters crafted, newest first: item and amount, character, profession and
  time. Repeated crafts of a recipe within two minutes are one entry. A search box (item or
  character) and a filter (character, profession, period) narrow it down. Entries are kept for 30
  days (option). The amount is the recipe's normal output; extra items from procs are not seen.
- **Trade log:** completed trades of your characters appear in the same log: trade partner, items
  and gold received and given, and enchantments in the "will not be traded" slot. A filter shows
  only crafts or only trades; the search also finds partners and traded items. Cancelled trades are
  not logged.
- **Orders:** the "Orders" tab of the log page lists orders for customers (other players or own
  characters) with their recipes and progress. Create one and add the selected recipe with the
  note button next to the amount in the profession window, from a trade with a right-click in the
  log, or with the "Order" button in the trade window (option), which also picks the order the
  trade counts for. Crafts count for the oldest open order that needs the recipe, trades for the
  partner's only open order; a right-click on a log entry changes it. A click on a recipe of an
  order selects and crafts the rest; its number of crafts is changed with the box and "+"/"-" on
  its row. Orders are closed by hand ("ready to close" once all is
  crafted and something was given); closed orders are kept as long as the log. The customer field
  suggests group members, friends, recent allies, guild members, GryphonMail's favorites (if
  installed) and your characters. A right-click on an order or a recipe of it adds the crafts still
  needed to the shopping list.
- **Syndicator (optional):** with [Syndicator](https://www.curseforge.com/wow/addons/syndicator)
  installed, a reagent on the shopping list shows in blue how many are elsewhere: in the bank and
  mail of the logged-in character and in the bags, bank and mail of your other characters of the
  same faction and ruleset. Syndicator's own item tooltip lists where they are.
- **Auctionator (optional):** with [Auctionator](https://www.curseforge.com/wow/addons/auctionator)
  installed, the bottom line of the shopping list shows what the missing reagents cost at the
  auction house, from Auctionator's last scanned prices. Reagents elsewhere (Syndicator) are not
  counted; "+ ?" marks reagents without a price (option). Auctionator's own item tooltip shows the
  prices. The Auctionator icon next to "Clear" exports the reagents to buy, with their amounts, as
  the Auctionator shopping list "GryphonCraft" (replaced by the next export, option).
- **Options:** automatic messages, how long the crafting log keeps entries, crafters in item tooltips, prices in the shopping list, Auctionator export, where the shopping list docks and the auction house button, on an
  own page in the game options
  (Esc > Options > AddOns > GryphonCraft), built from own controls; the settings search does not
  find it.

The full description for CurseForge and Wago is in [docs/addon-description.md](docs/addon-description.md).

## Supported clients

| Client  | Interface | Status    |
| ------- | --------- | --------- |
| Forever | 16001     | Supported |

Other clients are not supported.

## Installation

Copy (or symlink) the `GryphonCraft` folder into the client's AddOns folder:

```
World of Warcraft\_forever_\Interface\AddOns\GryphonCraft
```

## Releasing

1. Move the `[Unreleased]` entries in `CHANGELOG.md` to a new version section and bump
   `## Version` in `GryphonCraft.toc`, then merge that into `main`.
2. Tag the merge commit on `main` and push the tag:

   ```
   git tag v0.1.0
   git push origin v0.1.0
   ```

3. The `Release` workflow runs luacheck, builds the package with the
   [BigWigs packager](https://github.com/BigWigsMods/packager) and uploads it to CurseForge (project
   ID from `X-Curse-Project-ID` in the TOC), Wago Addons (`X-Wago-ID`), WoWInterface
   (`X-WoWI-ID`) and as a GitHub release. Game versions come from `## Interface`. It needs the
   repository secrets `CF_API_KEY`, `WAGO_API_TOKEN` and `WOWI_API_TOKEN`. The project IDs are not
   in the TOC yet; until they are, the packager only creates the GitHub release.

## Structure

```
GryphonCraft/
├── .github/workflows/
│   ├── luacheck.yml       # luacheck on pushes to main and on pull requests
│   └── release.yml        # Builds and uploads a release on version tags (BigWigs packager)
├── .pkgmeta               # Packager config: changelog and files left out of the package
├── GryphonCraft.toc       # Addon manifest, defines load order
├── LICENSE                # MIT license
├── docs/
│   └── addon-description.md  # Description text for CurseForge / Wago, Markdown (not shipped)
├── Locales/
│   ├── enUS.lua           # Base locale (fallback, all keys)
│   ├── deDE.lua           # German translation
│   └── frFR.lua           # French translation
├── Core/
│   ├── Init.lua           # Namespace, module registry, event dispatcher, defaults
│   ├── Util.lua           # Print/Notify/Debug helpers, debug memory output, defaults merge
│   ├── Compat.lua         # Client differences: names with or without realm, ruleset
│   ├── Names.lua          # Character names, shared with the other Gryphon addons
│   ├── Suggestions.lua    # Name suggestions below an edit box, shared with the other Gryphon addons
│   ├── OptionsPanel.lua   # Options page with own controls on a canvas (shared with the Gryphon addons)
│   ├── Menu.lua           # Own dropdown and context menus (shared with the Gryphon addons, no Blizzard menus)
│   └── Main.lua           # Bootstrap: saved variables, module lifecycle, slash commands
└── Modules/
    ├── Characters.lua     # Own characters account-wide: faction, ruleset ("/gryphoncraft chars")
    ├── Contacts.lua       # Group members, friends, recent allies, guild, GryphonMail favorites
    ├── Professions.lua    # Professions of the own characters and the items they can craft
    ├── ItemTooltip.lua    # Item tooltip line naming the own characters that can craft the item
    ├── ShoppingList.lua   # Shopping list data: recipes with counts, reagents added up ("/gryphoncraft list")
    ├── ShoppingListFrame.lua # Shopping list window: recipes with editable counts, reagents owned/needed, docking
    ├── CraftLog.lua       # Crafting and trade log data: what the own characters crafted, account-wide
    ├── Orders.lua         # Orders for customers: recipes, status, linking crafts and trades
    ├── TradeLog.lua       # Records completed trades into the log
    ├── OrderDialog.lua    # Dialog for the customer and note of an order
    ├── CraftLogFrame.lua  # Crafting log tab and page in the profession window, search and filters
    ├── OrdersFrame.lua    # Orders view of the log page and the order menus
    ├── TradeOrderButton.lua # "Order" button in the trade window
    ├── AuctionHouseButton.lua # Button next to the auction house search box that opens the shopping list
    ├── ProfessionsButton.lua # Profession window buttons: add, add to order, open (next to chat link)
    └── Options.lua        # Options page in the game settings ("/gryphoncraft options")
```

## Adding a module

1. Create `Modules/MyModule.lua`:

   ```lua
   local _, ns = ...
   local MyModule = ns:RegisterModule("MyModule")

   function MyModule:OnInitialize() end -- saved variables available
   function MyModule:OnEnable() end     -- PLAYER_LOGIN
   ```

2. Add it to `GryphonCraft.toc` above `Core\Main.lua`.

## Localization

All strings live in `Locales/`. Add new keys to `enUS.lua` first; other locales
only override what they translate. Missing keys fall back to English.

## Development

Lint with [luacheck](https://github.com/lunarmodules/luacheck). Place `luacheck.exe` in `.tools/`
(ignored by git) and run from the repo root:

```
./.tools/luacheck.exe .
```

## Slash commands

- `/gryphoncraft` – help
- `/gryphoncraft version` – show version
- `/gryphoncraft options` – open the options page
- `/gryphoncraft list` – open or close the shopping list
- `/gryphoncraft list clear` – empty the shopping list
- `/gryphoncraft chars` – list your characters with their professions; characters that can send
  items to the current one are marked with a mailbox icon
- `/gryphoncraft chars remove <number|name>` – forget a character
- `/gryphoncraft notify on|off` – automatic messages (login, hints) of the current character,
  default on
- `/gryphoncraft debug` – toggle debug output (after a `/reload`, also the memory each module keeps)

Modules add subcommands with `ns:RegisterCommand(name, handler, helpLines)`.

## License

[MIT](LICENSE)
