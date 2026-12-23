# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.2.1] - 2026-12-23

### Fixed

- Blizzard menus (e.g. the damage meter dropdowns) could fail in combat with a secret value error
  after a GryphonCraft menu had been opened. The filter menu of the craft log and the order menus
  are now own menus.

## [0.2.0] - 2026-12-05

### Added

- Orders: keep track of what you craft for other players (or your own characters). A new
  "Orders" tab on the log page lists each order with its customer, recipes and progress. Add the
  selected recipe to an order with the new note button next to the amount in the profession
  window, create an order from a trade with a right-click in the log, or with the new "Order"
  button in the trade window (option). Crafts count for the oldest open order that needs the
  recipe; a trade counts for the order picked at the trade window, else for the partner's only
  open order. A right-click on a log entry links it to another order. An order is "ready to close"
  once everything is crafted and something was given to the customer; you close it yourself.
  Entries of open orders stay in the log beyond its retention. While typing the customer, group
  members, friends, recent allies, guild members, GryphonMail's favorites and your characters are
  suggested. A right-click on an order or one of its recipes adds the crafts still needed to the
  shopping list. The number of crafts of a recipe can be changed in the order list (the amount in
  the profession window is locked while reagents are missing).

- Trade log: completed trades of your characters appear in the log of the profession window, with
  the trade partner, the items and gold received and given, and enchantments in the "will not be
  traded" slot. The tooltip lists everything; a new filter shows only crafts or only trades, and
  the search also finds trade partners and traded items. The log tab is now the "Crafting & Trade
  Log".

### Added

- Crafting log: a new tab on the right of the profession window (above the WhatsTraining tab, if
  installed) lists what your characters crafted, newest first, with character, profession and
  time. Repeated crafts of a recipe are one entry with the total. A search box and a filter for
  character, profession and period narrow the list. Entries are kept for 30 days (option).

### Added

- With Auctionator installed, the Auctionator icon next to "Clear" in the shopping list exports the
  reagents you still need to buy (missing and not on your other characters) with their amounts as
  the Auctionator shopping list "GryphonCraft". A new export replaces the old one (option).

### Added

- With Auctionator installed, the bottom line of the shopping list shows what the missing reagents
  cost at the auction house, from Auctionator's last scanned prices (cheapest quality of a
  reagent). Reagents on your other characters, in the bank or mail are not counted; "+ ?" marks
  reagents without a price (option).

### Added

- Item tooltips name your characters that can craft the item, with the profession ("Craftable
  by"). Characters of another faction or ruleset, who cannot mail it to you, are gray (option).
- On login, a message names the recipes on the shopping list that this character crafts (turned
  off with "/gryphoncraft notify off").

### Changed

- Shopping list: a recipe crafted by another character shows "Crafted by <name>" on its own line
  below the recipe, instead of after its name, where long names cut it off.

## [0.1.1] - 2026-11-28

### Fixed

- Options: after the GryphonCraft options page was shown, changing a Blizzard setting such as an
  action bar could taint Edit Mode (blocked actions, errors in the party frames). The page now uses
  own controls instead of Blizzard's settings list; the settings search no longer finds it.

## [0.1.0] - 2026-11-23

First release, for WoW Forever.

### Added

- Shopping list: the bag icon with a plus next to "Create" in the profession window adds the
  selected recipe with the amount next to "Create". A window in the style of the profession window
  lists the recipes, whose number of crafts can be changed ("+" and "-"), and all reagents they
  need with how many you have and how many are missing ("/gryphoncraft list"). It can dock to the
  right of or below the profession window, or stays free (option). The bag icon next to the chat
  link button opens it, as does a button next to the search box of the auction house (option). A
  click on a reagent searches it in the open auction house. Recipes and reagents show the item
  tooltip. The list is shared by all your characters, so reagents can be gathered or crafted on
  several of them, and opens on login when it is not empty (option). A click on a recipe opens
  or selects it in the profession window, a second click crafts it; in the profession window a
  click on a reagent selects its recipe. Finished crafts are taken off the list.
- Own characters and their professions are remembered account-wide ("/gryphoncraft chars"). A
  reagent that one of your characters of the same faction and ruleset can craft shows its
  profession icon in the shopping list; a click adds that character's recipe, and what it crafts
  counts towards the reagent. A profession's recipes are read when its window is opened.
- With Syndicator installed, a reagent in the shopping list shows in blue how many are elsewhere:
  in the bank and mail of the logged-in character (Blizzard counts the bank only while it is open)
  and in the bags, bank and mail of your other characters you can send items to. The tooltip
  repeats the sum; Syndicator's own tooltip lines list where the items are.
- Addon structure: slash command `/gryphoncraft` (version, debug, notify, options) and an options
  page in the game settings (Esc > Options > AddOns > GryphonCraft).
