# Leonida Account v0.1.0-beta (test build)

**A personal bank account for Jason and Lucia, at the bank teller's counter.**

> **Test build.** This mod has been played and tested through part of the story only. How it behaves in later chapters, especially when the game raises your BuckMe limit, isn't known yet. Back up your save before installing, and please report anything odd with your `vise.log`.

The game limits how much money you can hold: $20,000 in your pocket, and a BuckMe balance that grows with the story. Leonida Account gives each character their own account with no upper limit, so the money you make doesn't go to waste. You use it only at real bank tellers, and it never breaks the game's own limits.

## Features

- **Separate accounts for Jason and Lucia,** stored in your story save. They go wherever your save goes.
- **Teller-only banking.** Walk up to any bank teller and press the game's own **[F] BANK ACCOUNT** prompt. No phone apps and no menus anywhere else.
- **Four actions:** deposit cash, withdraw cash, move money from BuckMe, move money to BuckMe.
- **Respects the game's limits.** It never puts more than $20,000 in your pocket, and never pushes BuckMe over your story limit (going over the limit stops ATMs from paying out).
- **Game-style UI.** It uses the game's own list menu and world prompt. A panel under your money shows your balance and the result of each transaction.
- **Safe transactions.** The game's balance is checked after every move. If the game takes or gives less than asked, only the real amount is booked.
- **Rules:** not available during missions, while wanted, or with a weapon drawn.
- Works with **keyboard and controller.**

## Status

- **Tested:** early and mid story, as Jason and Lucia, at several banks, with keyboard and controller, on VISE 0.8.0 and 0.9.0.
- **Not tested yet:** later chapters, and the higher BuckMe limits the story unlocks.

## Requirements

- GTA VI **1.0.2.1**, offline story mode.
- **VISE 0.8.0 or newer** (tested on 0.8.0 and 0.9.0), with its `scripts\lib` files (`prompt_helpers`, `ui_kit`). These come with VISE.

## Install

1. Copy `scripts\leonida_account.luau` into your game's `scripts` folder.
2. Copy `scripts\lib\leonida_list_menu.luau` into your game's `scripts\lib` folder.
3. Start the game. Your `vise.log` should show `[leonida] Leonida Account 0.1.0-beta loaded`.
4. Walk up to a bank teller.

To uninstall, delete the two files. Your balances stay in your save and come back if you install the mod again.

## Settings

Open `leonida_account.luau` in a text editor. The settings are at the top. Saving the file applies them in game.

- `BUCKME_LIMIT`: your current story BuckMe limit, for example `100000`. **Set this to your limit** and raise it when the game raises yours. With `0` (the default) the mod learns the limit by itself, per save: it starts at $5,000 and goes up whenever the game puts BuckMe higher, for example when you deposit at an ATM.
- `PROMPT_HEIGHT`: height of the [F] prompt on the teller.
- `TELLER_RANGE`, `NOTICE_SECONDS`, `MENU_SWITCH_DELAY`, `USE_TEXT_KEYS`: see the notes next to each.

## Known limits

- **ATMs are not supported,** only tellers.
- **The mod always leaves $1 in BuckMe.** The game deletes an empty BuckMe and VISE can't add to it again until you deposit at an ATM.
- If BuckMe is full and the game is holding a payment for you, the money display may update late. The money itself is booked correctly.

## Compatibility

Works alongside Vice Living, but doesn't need it.

## Troubleshooting

- No [F] prompt at a teller: press **CTRL + ALT + K** next to the teller and send the `[leonida] SCAN` lines from `vise.log`.
- Menu rows look blank or wrong: set `USE_TEXT_KEYS = false`.
- Menus look mixed up after switching: set `MENU_SWITCH_DELAY = 0.4`.

## Credits & license

MIT License, see `LICENSE`. `leonida_list_menu.luau` is a modified copy of VISE's `list_menu_helpers.luau`, and the panel uses VISE's `ui_kit` (VISE: MIT License, © 2026 letilav0). See `THIRD-PARTY-NOTICES.md`.

**Contains no game files.** Offline single player only.

portwatch-verify-23rgp97bzq4a
