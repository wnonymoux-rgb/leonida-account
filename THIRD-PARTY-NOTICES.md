# Third-party notices

Leonida Account includes code from **VISE** (https://github.com/letilav0/VISE):

- `scripts/lib/leonida_list_menu.luau` is a modified copy of VISE's `scripts/lib/list_menu_helpers.luau` (only `QUIET_AFTER_PRESS` changed).
- The list of game controls turned off while the bank menu is open comes from VISE's `scripts/lib/ui_kit_game.luau`.

The way the phone app puts its page on the handset's screen (`Phone` in `scripts/leonida_account.luau`, with its list of phone controls) follows **Vice Living**'s phone script by pictoe (https://github.com/pictoe/vice-living), a fork of **phone-kit** (https://github.com/dazacode/phone-kit, MIT License, Copyright (c) 2026 dazacode, same license text as below). Vice Living credits vise-trailer (bagelshootingvertigo) and Palmshift (Piixell) for working out the method.

The bank positions in `BANKS` (`scripts/leonida_account.luau`) come from **"GTA VI Landmarks Data"** by gtadb.org and contributors (https://map.gtadb.org), under the Creative Commons Attribution 4.0 license (https://creativecommons.org/licenses/by/4.0/), as listed in Kerosene's `data/locations.txt` (https://github.com/ACDevkit/Kerosene). Changes: only bank branches kept, one position corrected in game, names shortened.

VISE is under the MIT License:

```
MIT License

Copyright (c) 2026 letilav0

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
