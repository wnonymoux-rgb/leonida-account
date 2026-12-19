# Native parts (work in progress: Vice Living link)

Not part of a release yet. This branch adds a way for Vice Living to pay from a Leonida Account.

## leonida-link/

`leonida-link.asi`, a small VISE plugin (goes in `plugins\`). Vice Living, a ViceHook plugin, can't reach
Luau scripts. This plugin passes its questions to the Leonida Account script over VISE's event bus and
returns the answer in the same tick:

- `LeonidaLink_Ask(op, amount, label, *balance)`: op 1 balance, op 2 pay. Returns 1 done, 0 refused,
  -1 no answer (Leonida Account not running, or not called on the script thread).
- Events: `leonida.link.ask` / `leonida.link.answer` / `leonida.link.giveback` (a payment answered too
  late is put back into the account).

`sdk/vise.h` is VISE's public header from VISE v0.9.0 (MIT, letilav0).

Build (Windows, Visual Studio): `cl /O2 /LD /EHsc leonida_link.cpp /Fe:leonida-link.asi`
Build (Linux, llvm-mingw): `x86_64-w64-mingw32-clang++ -std=c++17 -O2 -shared -static -s -Wl,--exclude-all-symbols leonida_link.cpp -o leonida-link.asi`

## vice-living-patch/

The change to Vice Living 1.12 (github.com/pictoe/vice-living) that uses the link: a new header
`src/leonida_link.h` and a few lines in `src/homes.cpp` (`pay()` and `cantAfford()`). Vice Living pays
as before (pocket cash, then BuckMe); only when neither covers the price, the playing character's
Leonida account pays. Without `leonida-link.asi`, nothing changes. Meant to be sent to Vice Living as
a pull request.

Tested in game 2026-12-19 (GTA VI 1.0.2.1, VODKA, VISE 0.9.0, Vice Living 1.12): a $41,500 trailer
paid from the Leonida account.
