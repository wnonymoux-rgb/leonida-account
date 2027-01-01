OPTIONAL BUCKME (Leonida BuckMe Limit 1.2)
An optional extra for Leonida Account

WHAT IT DOES
The game limits how much money you can hold. This plugin raises those limits:
- BuckMe: $40,000,000
- Cash in your pocket: $1,000,000 (the game allows $20,000)
You can change both numbers. Leonida Account works just the same without this plugin.

READ THIS FIRST
!! Before you remove this plugin, move the extra money from BuckMe and your pocket to your Leonida account and save.
   Without the plugin, the game cuts everything above its own limits the next time your save is loaded.
!! After a game update, don't load a save that holds more than the game allows until this plugin supports the new version.
   On a version it doesn't know, the plugin changes nothing and shows a warning when the game starts.
!! Use only one mod that raises the BuckMe or cash limit.

WHAT YOU NEED
- GTA VI 1.0.2.1, offline story mode. Native builds of a port are new in 1.2 and not tried in the game yet
- VISE 1.1.0 or newer: https://github.com/letilav0/VISE
- Leonida Account, to have a place for the extra money: https://github.com/wnonymoux-rgb/leonida-account

INSTALL
1. Close the game and back up your save.
2. Copy the plugins folder from this folder into your game folder, where VISE's own plugins folder is.
3. Start the game and load your story. A few seconds later "Higher limits active" appears at the top right.
   A notice with an orange bar means something is wrong: read it before you move any money.
New story? The BuckMe limit waits until the story has opened BuckMe and you have some money in it.

SETTINGS
plugins\LeonidaBuckMeLimit\LeonidaBuckMeLimit.ini appears after the first start. Changes work while the game runs.
- buckme = auto     auto: waits for the story. on: from the start. off: the game's own limit.
- buckme_limit      how much BuckMe can hold, up to 990,000,000
- pocket = on       off: the game's own $20,000
- pocket_limit      how much cash you can carry, up to 990,000,000
- put_back = on     if the game still cuts money while loading, the same amount is given back
- backup = on       copies your saves when the game starts, if they changed
- backup_keep = 5   how many copies are kept (the very first one always stays)
- notices = on      the green notices; warnings are always shown
The copies are in plugins\LeonidaBuckMeLimit\backups.

REMOVE
1. In the game, move the extra money to your Leonida account: leave $20,000 or less in your pocket, and in BuckMe
   no more than the game's own limit. That limit grows with the story, from $15,000 at the start. Not sure? Leave $15,000 or less.
2. Save and close the game.
3. Delete plugins\LeonidaBuckMeLimit.asi. The LeonidaBuckMeLimit folder holds your save copies; delete it when you don't need them.

Found a problem? Please report it with your vise.log: https://github.com/wnonymoux-rgb/leonida-account/issues

Free and open source (MIT), see LICENSE.txt. Thanks to letilav0 for VISE.
