# Leonida Account 1.1.1

![Leonida Account: bank accounts for Jason and Lucia](images/01-cover.png)

**A personal bank account for Jason and Lucia, at the bank teller's counter and on the phone.**

| | |
|---|---|
| **Version** | 1.1.1 |
| **Game** | GTA VI 1.0.2.1, offline story mode |
| **Tested on** | Vodka Continued 1.1.3 to 1.1.5 (Legacy), VISE 1.2.1 to 1.2.5, Vice Living 1.25 to 1.28, Xbox controller |
| **Needs** | VISE 0.9.8 or newer, with its `scripts\lib` files |
| **Optional** | OPTIONAL BUCKME (in the zip): higher BuckMe and cash limits |
| **Works with** | Vice Living 1.13 or newer (pays from your account), Kerosene (not needed) |

Back up your save before installing, and please report anything odd with your `vise.log`.

The game limits how much money you can hold: $20,000 in your pocket, and a BuckMe balance that grows with the story. Leonida Account gives each character their own account with no upper limit, so the money you make doesn't go to waste. You use it at real bank tellers and in an app on the phone, and it never breaks the game's own limits.

![New in 1.0: interest, loans, donations and messages](images/02-what-it-does.png)

## Features

![The phone app](images/03-phone-app.png)

- **Separate accounts for Jason and Lucia,** stored in your story save. They go wherever your save goes.
- **Banking at the teller.** Walk up to any bank teller and press the game's own **[F] BANK ACCOUNT** prompt. Cash only moves at a teller.
- **A short, tidy menu:** five headings open their own lists.
  - **QUICK:** one press, no amounts to pick: DEPOSIT ALL CASH, DEPOSIT ALL BUCKME (leaves $1), FILL POCKET (up to $20,000, the game's limit), FILL BUCKME (up to the limit). The list stays open, so you can press again.
  - **CASH AND BUCKME:** CASH TO ACCOUNT, ACCOUNT TO CASH, BUCKME TO ACCOUNT, ACCOUNT TO BUCKME, with amounts to pick. Each name says where the money goes.
  - **LOAN** and **DONATE:** each asks before anything happens.
  - **ACCOUNT:** SEND TO LUCIA / SEND TO JASON, HISTORY, START FRESH, and BUCKME LIMIT (older VISE only).
  - B always goes back one step.
- **HISTORY:** your last 10 transactions, newest first, right in the teller menu, under a BACK row. Transactions are greyed and cannot be picked.
- **Banks on the map:** a pin at the door of each bank branch (12 of them), with its own colours and building for each of the six banks. Like the game's own shops, a pin shows when you come near and stays out of the quick navigation. They have their own **Leonida Banks** filter row on the pause map.

![A pin for every bank](images/06-bank-pins.png)

- **Notices:** the first time you use the mod, a phone notification says the bank is there. Deposits, withdrawals, transfers, donations, loans and what Vice Living takes from your account get one too, several in a row in one notification. They come one after the other and wait while the phone is in your hand, during missions and on a black screen. A few hints (no teller here, for example) come as a small box at the top right. None of them takes your controls.
- **Waypoint to an open branch:** at a bank with no teller inside (closed, or no counter), a notice names the nearest branch that has one and puts your map waypoint (with its GPS route) there. It is taken off when you arrive. A waypoint you set yourself is never replaced.
- **"Lucia sent you $500":** 20 seconds after you switch to the character who got the money, a phone notification with the bank's icon says so.
- **Phone app:** the Leonida Account tile on the phone. *Balances* (both accounts, your pocket, BuckMe and its room left), *BuckMe* (move money between your account and BuckMe), *Send* (Jason to Lucia and back), *History* (the last 10 transactions, Left / Right switches the character) and the **nearest open bank**: press A (Space on the keyboard) for a GPS route, again to turn it off. The page names the buttons of what you play with: on the keyboard the arrows move, Space or Enter selects and Ctrl or Backspace goes back. No cash on the phone: that stays at the tellers. Transfers don't work during missions or while wanted. A red dot shows when money was sent to you (VISE 0.9.8). `PHONE_APP = false` in the script turns the app off.
![The phone app's sky follows the game's clock](images/05-sky.png)

- **Interest:** every game day at 23:30 your account earns 2%, and up to 6% with donor titles (see below). On the part above $10,000,000 the rate is 1% lower. One payout for a new day, however many days a mission or a nap skipped, and at least 15 minutes of play between two. `INTEREST = false` in the script turns it off.
- **Loans:** from $50,000 up to twice the money in your account, $5,000,000 at most, one at a time. The fee is 25%, paid back in 10 daily payments (at 23:30) from your bank account only, never from your pocket or BuckMe. Pay early whenever you like. If the account is short, interest stops and money coming in pays the overdue part first. No late fee, no visitors at night.
- **Donations:** 24 very serious charities, from $5,000 to $10,000,000. What you give in all earns one of 40 titles, and each title raises your interest (4% at title 39, 6% at title 40).
- **Messages:** charities write back, and every payout has a short summary. The last 20 are in the phone app, with a red dot for new ones.
- **START FRESH** (under ACCOUNT): empties the bank in this save. For a new story that still shows the accounts of the one before it. It asks twice.
- **KEEP IN POCKET** (under QUICK): pick how much stays in your pocket, the rest goes to your account.
- **Vice Living link:** with Vice Living 1.13 or newer, what your pocket cash and BuckMe can't pay for is paid from your account, and business income BuckMe can't hold goes into it. See *With Vice Living* below.
- **The game's own BuckMe limit:** with VISE 0.9.1 or newer, ACCOUNT TO BUCKME (and FILL BUCKME) asks the game how much more BuckMe holds and puts in exactly that. No limit to pick.
- **BuckMe limit per save (older VISE):** pick your story limit at the teller under **BUCKME LIMIT** ($15,000 / $100,000 / $500,000 / $2,000,000, chapters 1 to 4), or leave it on automatic.
- **Respects the game's limits.** It never puts more than $20,000 in your pocket (or the higher limit of OPTIONAL BUCKME), and never pushes BuckMe over your story limit (going over the limit stops ATMs from paying out).
- **Game-style UI.** It uses the game's own list menu and world prompt. A panel under your money shows your balance and the result of each transaction.
- **Safe transactions.** The game's balance is checked after every move. If the game takes or gives less than asked, only the real amount is booked. If writing to the save fails after money has moved, the mod keeps trying until it works, so no money is lost.
- **Clear messages.** When something goes wrong, the panel says why (balance unreadable, game refused, save failed) and that nothing moved.
- **Rules:** not available during missions, while wanted, or with a weapon drawn. During missions and cutscenes the [F] prompt and the notices stay away.
- Works with **keyboard and controller.**

## Tested

- **Port:** VODKA 0.9.2 and Vodka Continued up to 1.1.5 (Legacy renderer), game build 1.0.2.1.
- **VISE:** 0.9.10 to 1.2.5 (earlier versions of the mod: 0.8.0 to 0.9.9).
- **Vice Living:** 1.21 to 1.28 (with its `ViceLivingLink.asi`).
- **Story:** chapter 1 (before BuckMe opens) and chapter 2, as Jason and Lucia, at several banks.
- **Controls:** keyboard and Xbox controller.
- **Not tested in the game yet:** what is new in 1.1.1 (so far checked with offline tests only), OPTIONAL BUCKME, native ports, chapters 3 and 4 and the higher BuckMe limits they unlock, START FRESH, and paying a loan early.

## Which ports does it work on?

**Only tested and supported on Vodka Continued.** Other ports may work, but I can't help with them.

- The mod talks to the game through VISE, so it should run wherever VISE can read story saves. Use the latest VISE: newer versions know more ports.
- If the phone app says VISE can't read story saves, VISE doesn't know your port's save system yet. As far as I know that is the case for victory-bogdy's new engine (VISE 1.2.6). Only an update of VISE can change it.
- **OPTIONAL BUCKME** switched itself off on native builds before 1.1.1. It now accepts the same game version in a file of another size, and still raises nothing when the game's code doesn't match. Native builds have not been tried in the game yet: reports with your `vise.log` are welcome in [issue #4](https://github.com/wnonymoux-rgb/leonida-account/issues/4).

## Requirements

![What you need and how to install](images/04-what-you-need.png)

- GTA VI **1.0.2.1**, offline story mode.
- **VISE 0.9.8 or newer,** with its `scripts\lib` files (`prompt_helpers`, `ui_kit`, `game_ui`). These come with VISE. Older versions may load the mod, but without the phone notification, the red dot and the safer BUCKME TO ACCOUNT.
- **Optional: Vice Living 1.13 or newer** for the Vice Living link.

## Language

The script checks the game language once a second during gameplay, including after a save loads. Reopen the teller menu if it closes during a language change. English is the fallback. Translation drafts cover Brazilian and European Portuguese, European and Latin American Spanish, French, German, Italian, Polish, Russian, Japanese, Korean, and Simplified and Traditional Chinese. Leonida Exchange is optional.

For contributors, the English text is the lookup key in each `scripts/lib/leonida_lang_*.luau` file. Keep numbered fields such as `{1}` and `{2}` with the right values when changing word order. Preserve printf fields in order. Run `python tests/localization.py` with the Luau CLI on PATH. Please also check glyphs, wrapping, teller labels and notifications in game.

## Install

1. Copy `scripts\leonida_account.luau` into your game's `scripts` folder.
2. Copy all the `leonida_*.luau` files from `scripts\lib` into your game's `scripts\lib` folder. Keep the VISE libraries already there.
3. Copy the `scripts\leonida_account` folder (the pictures for the map signs, the map row and the phone app) into your game's `scripts` folder.
4. Start the game. Your `vise.log` should show `[leonida] Leonida Account 1.1.1 loaded`.
5. Walk up to a bank teller, or open the app on your phone.

Updating: copy the whole `scripts` folder over the old one. Your balances stay. If Vice Living's installer had added its link block to your old `leonida_account.luau`, the new file replaces it: since 0.4.0 the mod answers Vice Living by itself, and Vice Living's installer leaves it alone.

To uninstall, delete the two files and the `leonida_account` folder. Your balances stay in your save and come back if you install the mod again.

## Optional: higher BuckMe and cash limits

The **OPTIONAL BUCKME** folder in the zip holds a small extra plugin. It raises how much money you can hold: **$40,000,000 in BuckMe and $1,000,000 in cash** (you can change both numbers). Leonida Account works just the same without it. It needs VISE 1.1.0 or newer and GTA VI 1.0.2.1. See *Which ports does it work on?* for native builds.

To install it, copy the `plugins` folder from inside **OPTIONAL BUCKME** into your game folder. FILL POCKET and the cash amounts at the teller then go up to the new limit by themselves.

> [!WARNING]
> **Before you remove it, move the extra money from BuckMe and your pocket to your Leonida account and save.** Without the plugin, the game cuts everything above its own limits the next time your save is loaded. The same goes for a game update: don't load a save with extra money until the plugin supports the new version.
>
> Use only one mod that raises these limits.

It waits until the story has opened BuckMe, copies your saves when the game starts, and changes nothing on a game version it doesn't know. Settings and removal are explained in the README in its folder.

## With Vice Living

With [Vice Living](https://github.com/pictoe/vice-living) 1.13 or newer (and its `plugins\ViceLivingLink.asi`, which its Install.cmd puts in), the two mods work together over VISE's event bus. Nothing extra to install on this side.

- **Paying:** when neither your pocket cash nor BuckMe can pay for something on its own (a home, a car, a business...), Vice Living takes what it can from them and your account pays the rest. A phone notification shows what was paid and your new balance.
- **Income:** business income that BuckMe can't hold goes into your account instead of waiting. Set `income=bank` in Vice Living's `bank.ini` to send all of it there.
- **Whose account:** always the character you are playing.
- **HISTORY** shows these as *Vice Living -$...* and *Vice Living +$...*.
- Vice Living's phone apps show your account's balance beside BuckMe.

Without Vice Living nothing changes. Thanks to pictoe for building the link on both sides (Vice Living, and this mod's pull request #1).

## Settings

Open `leonida_account.luau` in a text editor. The settings are at the top. Saving the file applies them in game.

- `BUCKME_LIMIT` (only used with VISE older than 0.9.1, or if the game doesn't answer): leave it at `0` (the default) and pick your limit at the teller under **BUCKME LIMIT**. The story's limits are $15,000 (chapter 1), $100,000 (chapter 2), $500,000 (chapter 3) and $2,000,000 (chapter 4). If you don't pick one, the mod learns it per save: it starts at $15,000 and moves up a step whenever the game itself puts BuckMe over the current step, for example after an ATM deposit. A number here (for example `100000`) is used for every save instead, and hides BUCKME LIMIT.
- `PROMPT_HEIGHT`: height of the [F] prompt on the teller.
- `SHOW_BANKS_ON_MAP`: set to `false` to hide the bank signs on the map.
- `BANKS`: the bank branches (map signs, the no-teller notice and the waypoint). Add one with its position.
- `GPS_TO_OPEN_BANK`: set to `false` for the notice only, with no waypoint. `GPS_MINUTES`: how long the waypoint stays at most.
- `NOTICE_SIZE`: size of the small notices at the top right (`0.75` by default).
- `TELLER_RANGE`, `NOTICE_SECONDS`, `HINT_SECONDS`, `MENU_SWITCH_DELAY`, `MENU_BACK_DELAY`, `USE_TEXT_KEYS`: see the notes next to each.

## Known limits

- **ATMs are not supported,** only tellers.
- **BuckMe opens at $0,** and the mod can't pay into it until you deposit some cash at an ATM.
- **A bank you set as your destination leaves the Leonida Banks list on the map** until the destination is gone. The GPS route works. The list is drawn by VISE, so this can't be fixed in the mod.
- **Some branches have no teller** early in the story (Key Lento Fleeca and both Leonida National Bank branches in chapter 1). At the National Bank branches the notice puts your waypoint on the nearest open branch. At Key Lento Fleeca, where a story mission starts, the mod stays silent. It doesn't send you to those three until you have seen a teller inside.
- **Don't pick a limit higher than your story's** (older VISE only). The mod would then fill BuckMe over the real limit and ATMs stop paying out until you bring it back down (BUCKME TO ACCOUNT).
- **Trainers that set BuckMe** (for example a "BuckMe Amount" option) can make the automatic limit step up too far. Pick your limit under BUCKME LIMIT instead.
- **The mod always leaves $1 in BuckMe.** The game deletes an empty BuckMe and VISE can't add to it again until you deposit at an ATM.
- **B can feel a little slow** when going back: press it once and wait for the list. Presses while the list is changing are not seen by the game.
- If BuckMe is full and the game is holding a payment for you, the money display may update late. The money itself is booked correctly.

## Compatibility

Works with Vice Living 1.13 or newer (see *With Vice Living*), but doesn't need it.

**Mods that raise the BuckMe limit:** use the plugin in **OPTIONAL BUCKME**. Other ones are expected to work, but are not tested. Use only one of them.

## Troubleshooting

- No [F] prompt at a teller: press **CTRL + ALT + K** next to the teller and send the `[leonida] SCAN` lines from `vise.log`.
- The phone app says it can't read story saves: look for `save blob` lines in `vise.log`. They say whether VISE could connect to the saves on your PC port.
- Menu rows look blank or wrong: set `USE_TEXT_KEYS = false`.
- Menus look mixed up after switching: set `MENU_SWITCH_DELAY = 0.25` (or `0.4`).

## Changes

### 1.1.1
- Fix: a dead teller no longer shows the [F] BANK ACCOUNT prompt, and the bank closes if the teller dies while you are using it.
- **OPTIONAL BUCKME 1.2:** no longer switches itself off only because a native build's game file has another size. `vise.log` now says which game file it found.
- README: which ports the mod works on.

### 1.1
- New: **every bank has its own map pin,** each with its own colours and building, and the Leonida Banks row has a colour icon.
- New: **OPTIONAL BUCKME,** a separate folder with an extra plugin that raises BuckMe to $40,000,000 and the cash you carry to $1,000,000. Not needed for the mod.
- New: a donation gets a phone notification with what is left in your account, like every other payment.
- The "open the bank app" notification at the start is now only for first-time users, and shows once. Updating from an earlier version? You won't see it again.
- Phone notifications now wait for the one before to go away. Two in a row could overlap, and one could stay on the screen.
- When the story save can't be read, the phone app now says why and closes by itself after a few seconds. Before, it said "Load a story save first" and could keep you in the app.
- Balances, history, loans and titles carry over.

### 1.0
- New: **interest** every game day at 23:30, **loans**, **donations** with 40 titles, and **messages**, at the teller and in the phone app.
- New: **START FRESH** at the teller empties the bank in this save, for a new story.
- New: phone notifications for deposits, withdrawals, transfers, loans and Vice Living payments, and at the start instead of the box at the top right. They wait until the phone is put away.
- New: the phone app's sky follows the game's clock, with a picture for every hour.
- New: faint drawings behind the phone app's pages, and your title under the balance.
- Phone notifications stay 2 seconds longer.
- New look: a new icon, and the phone app and the teller panel in its sunset colours.
- Safer: the phone app gives its picture back only while the game is running, not while it is paused.
- Accounts from earlier versions carry over. Interest starts at the first 23:30 after the update.

### 0.5.0
- New: **the Leonida Account app on the phone:** balances, BuckMe transfers, sending money to the other character, the last 10 transactions, a one-press GPS route to the nearest open bank, and a red dot when money was sent to you. Cash stays at the tellers.
- New: **KEEP IN POCKET** under QUICK.
- The "Lucia sent you $500" notification now comes 20 seconds after you switch character.

### 0.4.9
- Safer: **BUCKME TO ACCOUNT (and DEPOSIT ALL BUCKME) goes through the game's own BuckMe transaction** with VISE 0.9.7 or newer. The money is added to your account only once BuckMe has really gone down, usually well under a second. If the game refuses, nothing moves and the next try uses the way from before.

### 0.4.8
- New: **"Lucia sent you $500."** After SEND, the other character gets a phone notification the next time you play them (a small notice with VISE older than 0.9.7).

### 0.4.7
- Fix: the mod no longer replaces a map waypoint you set yourself.
- Fix: no "No bank teller here" notice at Key Lento Fleeca before its story mission.
- The map signs and the Leonida Banks list now show the area too, for example *Fleeca, Ocean Beach*.
- Clearer messages when BuckMe is at $0 (deposit some cash at an ATM first) or has only its last $1.
- `vise.log` says whether money came from or went to your pocket or BuckMe.

### 0.4.6
- Safer: money that went back on your account because the game didn't pay it out is watched for a minute. If the game pays it out late after all, it comes off the account again, so it is never counted twice. You never wait for this; it runs in the background.
- Safer: the bank closes by itself if the character changes (Jason / Lucia), dies or is being arrested while it is open.
- Safer: when a save loads, anything in the account data that can't be read is reported in `vise.log` and kept as it is.
- New: in QUICK the panel shows what each row would move right now (all cash, all BuckMe, fill pocket, fill BuckMe).

### 0.4.5
- Fix: **ACCOUNT TO BUCKME (and FILL BUCKME) could lose money.** The game's own BuckMe payment could report success and then hold the money back, so it left the account but never showed up in BuckMe. The mod now books BuckMe like cash and checks it: money that doesn't show up in BuckMe (or your pocket) within a few seconds goes back on your account, with a notice. The game's BuckMe limit is still used.

### 0.4.4
- New: **the teller menu is grouped** under three headings (QUICK, CASH AND BUCKME, ACCOUNT), so it no longer opens as one long list. B goes back one step.
- The money rows now say where the money goes: CASH TO ACCOUNT, ACCOUNT TO CASH, BUCKME TO ACCOUNT, ACCOUNT TO BUCKME (were DEPOSIT CASH, WITHDRAW CASH, FROM BUCKME, TO BUCKME).
- Faster menus: the pause between two lists is shorter (0.15 s), and B goes back with its own short pause (0.1 s, setting `MENU_BACK_DELAY`).
- New: **QUICK** actions with one press: DEPOSIT ALL CASH, DEPOSIT ALL BUCKME, FILL POCKET, FILL BUCKME. They respect the same limits as before ($20,000 pocket, the BuckMe limit, $1 left in BuckMe).
- Saves and balances from earlier versions work as before (no save change).

### 0.4.1
- During missions and cutscenes the mod stays out of the way: no [F] BANK ACCOUNT prompt on tellers, and notices wait until it's over.
- The small notices at the top right are smaller (setting `NOTICE_SIZE`). The teller panel keeps its size.

### 0.4.0
- New: **Vice Living link.** With Vice Living 1.13 or newer, what your cash and BuckMe can't pay for is paid from your account, and business income BuckMe can't hold goes into it. Built in, from pictoe's pull request #1 (protocol 1), with a notice for each payment.
- New: **TO BUCKME uses the game's own limit** with VISE 0.9.1 or newer: it puts in exactly what BuckMe still holds. BUCKME LIMIT is then not needed and hidden. With an older VISE it works as before.
- New: **Waypoint to an open branch.** At a bank with no teller, the notice names the nearest branch that has one and puts your map waypoint there (it replaces a waypoint you had set).
- HISTORY shows Vice Living payments and income.

### 0.3.0
- New: **HISTORY** at the teller lists your last 10 transactions in the menu (deposits, withdrawals, BuckMe moves, money sent and received), greyed under a BACK row.
- New: **$ signs on the map** at the doors of 12 bank branches (every door checked in game), shown when you come near like the game's shops, under their own **Leonida Banks** filter row on the pause map.
- New: small notices at the top right, one at a time: "Leonida Account 0.3.0 loaded" when a save loads, and "No bank teller here right now" at a bank with no teller (on foot or in a stopped car, at most once every 45 seconds).
- New: the panel's side stripe is green in the cash lists and purple in the BuckMe lists.
- New: the TO BUCKME list shows how much room is left in BuckMe.
- SEND TO LUCIA / SEND TO JASON now shows only once the other character has been played in that save.
- Clearer message when BuckMe is empty or not open yet.
- The panel's limit lines now show as soon as you open a list.

### 0.2.0
- New: **SEND TO LUCIA / SEND TO JASON** moves money between the two accounts. It shows up once the other character has been played in that save (so not while the story hasn't introduced them yet).
- Fix: if a save failed after money had already moved (a short withdrawal, or a deposit whose refund didn't fully go back), money could be lost. Now the account keeps the right amount and the mod retries the save every second.
- Better error messages instead of a plain "Transaction failed."
- New: **BUCKME LIMIT** at the teller: pick your story limit for this save (chapters 1 to 4) or AUTOMATIC.
- Automatic limit now follows the story's steps ($15,000 / $100,000 / $500,000 / $2,000,000) instead of the highest balance it saw. Saves that learned an in-between amount move up to the next step.
- In the TO BUCKME and BUCKME LIMIT lists the panel shows the limit in use and where it comes from. Long messages wrap onto more lines instead of being cut off.
- When a payment lands late (cash into an empty pocket), the balance is checked again 3 seconds later and the result goes to `vise.log`.
- Your accounts from 0.1.0 (and the older "Banka Modu") carry over unchanged.

## Support

The mod is free and stays free. If you like my work and want to buy me a coffee: [buymeacoffee.com/wnonymoux](https://buymeacoffee.com/wnonymoux). It is never needed and unlocks nothing. Thank you!

## Credits & license

MIT License, see `LICENSE`. `leonida_list_menu.luau` is a modified copy of VISE's `list_menu_helpers.luau`, and the panel and map signs use VISE's `ui_kit` and `game_ui` (VISE: MIT License, © 2026 letilav0). Bank positions: "GTA VI Landmarks Data" by gtadb.org and contributors (CC BY 4.0), as listed by Kerosene. See `THIRD-PARTY-NOTICES.md`.

**Contains no game files.** Offline single player only.

portwatch-verify-23rgp97bzq4a
