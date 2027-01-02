--!strict
-- Leonida Account v1.1.2 - banking at the bank teller's counter.
-- Jason and Lucia each have their own account; balances live inside the story save.
-- Walk up to a bank teller and the game's own prompt shows: [F] BANK ACCOUNT.
-- Pressing it opens the game's list menu; a panel under your money (top right) shows
-- the balance and each transaction's result (VISE's ui_kit; it doesn't take controls).
-- Interest every day at 23:30, loans, donations and messages: at the teller and in the phone app.
-- Needs: scripts\lib\leonida_list_menu.luau (comes with this mod),
-- scripts\lib\prompt_helpers.luau and scripts\lib\ui_kit*.luau (come with VISE).
-- With Vice Living 1.13 or newer (optional): its purchases can be paid from the account
-- and business income BuckMe can't hold goes into it (see "link" below).
-- MIT License, see LICENSE.
--
-- Troubleshooting: CTRL + ALT + K writes the people nearby to vise.log.

------------------------------------------------------------------ settings
-- Your BuckMe limit in the story. The mod never puts BuckMe over this limit: with BuckMe
-- over its limit the game's ATMs stop paying out cash. The story's limits are
-- $15,000 (chapter 1), $100,000 (chapter 2), $500,000 (chapter 3), $2,000,000 (chapter 4).
-- 0 (best) = per save: the limit picked at the teller under BUCKME LIMIT, or if none was
-- picked, learned automatically: it starts at $15,000 and moves up a step whenever the
-- game itself puts BuckMe over the current step (for example after an ATM deposit).
-- A number here (for example 100000) is used for every save and hides BUCKME LIMIT.
local BUCKME_LIMIT = 0
-- The story's BuckMe limits, lowest first
local BUCKME_TIERS = { 15000, 100000, 500000, 2000000 }
local BUCKME_START = BUCKME_TIERS[1] -- automatic mode: start for a save with no limit yet
local WALLET_CAP = 20000     -- the game's pocket cash limit (raised by itself with OPTIONAL BUCKME, see "limits" below)
local TELLER_RANGE = 2.6     -- metres to the teller (behind the counter)
-- Height of the [F] prompt on the teller (metres). Negative moves it down.
-- Too high: try -0.4; too low: try -0.1 (saving the file applies it in game).
local PROMPT_HEIGHT = -0.2
local NOTICE_SECONDS = 3     -- seconds a result or error stays on the panel
local HISTORY_ROWS = 10      -- transactions shown in the HISTORY list
local VERSION = "1.1.2"
local ACCENT_CASH = { 126, 240, 176, 1 }   -- panel stripe in the cash lists (r, g, b, a)
local ACCENT = { 255, 210, 77, 1 }           -- panel stripe everywhere else: the icon's gold
local ACCENT_BUCKME = { 200, 160, 255, 1 } -- ... and in the BuckMe lists
local HINT_SECONDS = 6       -- seconds a small notice stays up (one at a time, in turn)
local NOTICE_SIZE = 0.75     -- size of the small notices (0.75 = 404 x 74 on a 1080 high screen)
-- Bank branches: a bank sign on the map for each, and near one with no teller inside
-- (closed, or no counter) a small notice says to try another branch.
-- bank(x, y, z, name, metres, area, closedEarly): the door, as CTRL + ALT + K logs it
-- there; z 0 = the height is not known (only x and y count). closedEarly: no teller in
-- the first chapter (the GPS doesn't send you there until you've seen a teller inside).
-- silent: no notice there either until then (a story mission starts at that door).
-- Bank list: "GTA VI Landmarks Data" (CC BY 4.0) by gtadb.org and contributors,
-- https://map.gtadb.org, as listed by Kerosene; every door checked in game (GTA VI
-- 1.0.2.1, chapter 1 save). Add more the same way.
type Bank = { x: number, y: number, z: number, name: string, range: number, area: string, closedEarly: boolean, silent: boolean }
local function bank(x: number, y: number, z: number, name: string, range: number, area: string, closedEarly: boolean?, silent: boolean?): Bank
    return { x = x, y = y, z = z, name = name, range = range, area = area, closedEarly = closedEarly == true,
        silent = silent == true }
end
local BANKS: { Bank } = {
    bank(-2688.4, -6149.6, 4.9, "Fleeca", 6, "Key Lento", true, true),
    bank(-2235.1, -3262.1, 10.4, "Payline Loans", 10, "Hamlet"), -- MoneyShift
    bank(1680.7, 57.7, 3.2, "Fleeca", 10, "Ocean Beach"),
    bank(1501.0, 1812.7, 5.9, "Fleeca", 10, "Vice Beach"), -- SW 4th St
    bank(-942.6, -1102.9, 2.7, "Fleeca", 10, "Tequesta"),
    bank(1747.4, 1315.1, 3.9, "Lombank", 10, "Ocean Beach"),
    bank(1652.0, 32.3, 3.2, "Lombank", 10, "Vice Beach"),
    bank(-1134.9, -1452.4, 3.0, "Lombank", 10, "Tequesta"),
    bank(1712.4, 1347.6, 3.7, "Leonida National Bank", 10, "Ocean Beach", true),
    bank(-543.2, -293.6, 3.2, "Leonida National Bank", 10, "Downtown Vice City", true),
    bank(-6934.2, 269.9, 14.3, "Gibson Brothers Bank", 10, "Capri"),
    bank(-1392.9, 2803.7, 10.8, "Druthers State Bank", 10, "Belville"),
}
-- Names on the map signs and in the map's Leonida Banks list: the bank, then the area. Long
-- names are shortened here so that they fit the list.
local SHORT_NAMES: { [string]: string } = {
    ["Leonida National Bank"] = "National Bank", ["Gibson Brothers Bank"] = "Gibson Brothers",
    ["Druthers State Bank"] = "Druthers Bank",
}
local SHORT_AREAS: { [string]: string } = { ["Downtown Vice City"] = "Downtown" }
local SHOW_BANKS_ON_MAP = true   -- false: no bank signs on the map
local BANK_ICON_SIZE = 1.0        -- bank sign size on the map and radar (0.5 .. 2.0)
local TELLER_FROM_DOOR = 20      -- metres from the door: a teller nearer means the branch is open
local CLOSED_HINT_DELAY = 1      -- seconds near the door before the notice
local CLOSED_HINT_GAP = 45       -- seconds at least between two notices
local CLOSED_HINT_CAR_SPEED = 2.8 -- in a car only below this (metres a second, about 10 km/h)
-- With the no-teller notice, the map waypoint (and its GPS route) goes on the nearest
-- branch that has a teller (as far as the mod knows). It is taken off when you get there,
-- or after GPS_MINUTES, unless you have put your own waypoint somewhere else meanwhile.
-- A waypoint you have set yourself is never replaced: then the notice only names the branch.
local GPS_TO_OPEN_BANK = true    -- false: no waypoint, only the notice
local GPS_MINUTES = 10
-- Pause (seconds) between closing one list and opening the next, so the game has
-- time to take the old list down. If menus ever look mixed up, try 0.25 or 0.4.
local MENU_SWITCH_DELAY = 0.15
-- The same pause when B goes back: the game has already taken its list down then,
-- so only a very short one. If going back ever shows a mixed-up list, try 0.15.
local MENU_BACK_DELAY = 0.1
-- Menu rows get their words through VISE text keys: each text has its own key whose
-- words never change, so the game can't show a previous list's words in a new list.
-- If rows ever look blank or wrong, set this to false to use plain strings instead.
local USE_TEXT_KEYS = true
local INTEREST = true         -- false: the accounts earn no interest (loans and donations still work)
local PHONE_APP = true        -- false: no Leonida Account app on the phone
local NEWS_DELAY = 20         -- seconds after a character change (or a save load) before "Lucia sent you $500"

------------------------------------------------------------------ constants
local ListMenu = require("leonida_list_menu")
local Prompt = require("prompt_helpers")
-- VISE's UI kit, for the panel. If it can't load, the mod still works and shows subtitles.
local UI: any = nil
do
    local ok, kit = pcall(require, "ui_kit")
    if ok then
        UI = kit
        -- the panel's side notes lighter, for the sunset box (this script's own copy of the
        -- kit: other mods keep theirs)
        kit.look.colors.footer = { 226, 206, 230, 1 }
    else
        vise.log("[leonida] ui_kit not loaded, using subtitles instead of the panel: " .. tostring(kit))
    end
end

-- Name of the mod's data in the story save. Never change it: accounts saved under
-- another name would not be found. (The mod's first name was "Banka Modu".)
local SAVE_NAME = "Banka Modu"
local WALLET = 0x96F2DE61    -- PATHSET_PLAYER_CURRENCY
local BANK = 0x545AA73A      -- PATHSET_PLAYER_CURRENCY_BANK
local NAMES: { [string]: string } = {
    ["0xFBF1DAE41545B75D"] = "Jason",
    ["0x6B13B6B43F959856"] = "Lucia",
}
local TELLER_MODELS = {
    "s_f_x_aa_banktellerhigh_00", "s_f_x_aa_banktellerlow_00", "s_f_x_aa_banktellermid_00",
    "s_f_x_aa_fleecabankteller_00", "s_m_x_aa_banktellerhigh_00", "s_m_x_aa_banktellerlow_00",
    "s_m_x_aa_banktellermid_00", "s_m_x_aa_fleecabankteller_00",
}

local N = vise.native
local tellerKey: { [string]: boolean } = {}
for _, name in TELLER_MODELS do tellerKey[vise.mm3_64(name)] = true end

local function call(name: string, sig: string, ...: any): any
    local ok, a, b, c = pcall(N.call, name, sig, ...)
    if ok then return a, b, c end
    vise.log("[leonida] " .. name .. " error: " .. tostring(a))
    return nil
end

local function money(v: number): string
    local s = tostring(math.floor(v))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    if out:sub(1, 1) == "," then out = out:sub(2) end
    return "$" .. out
end

------------------------------------------------------------------ money
local function balance(bucket: number): number?
    local v = call("VISE::_ADD_CASH", "u32,i64->i64", bucket, 0)
    if type(v) == "number" and v >= 0 then return v end
    return nil
end

-- Late payments to check again: when VISE reports success but the balance hasn't changed
-- yet, the balance is read again a few seconds later and anything odd goes to vise.log.
local LATE_CHECK_SECONDS = 3
local lateChecks: { { bucket: number, expect: number, delta: number, at: number, who: string? } } = {}
-- Set further down (the account and its save): gives money that never reached the game
-- back to the account.
local giveBack: ((who: string, amount: number, bucket: number) -> ())? = nil
local takeBack: ((who: string, amount: number, bucket: number) -> ())? = nil
-- After money went back on the account, the game might still pay it out late. For a
-- minute the balance is watched: if the money shows up after all, it is taken off the
-- account again, so it is never counted twice. base: the balance when it went back,
-- moved along with the mod's own bookings.
local WATCH_SECONDS = 60
local watches: { { who: string, bucket: number, amount: number, base: number, untilAt: number } } = {}
local nextWatch = 0
local Phone: any = { shown = false, dots = {} } -- the phone app, filled in further down
local Grow: any = {}  -- interest, donations, loans and messages, filled in further down
local pendingNotice: string? = nil -- shown on the panel (or as a notice) on the next tick

local function checkWatches(now: number)
    if #watches == 0 or now < nextWatch then return end
    nextWatch = now + 1
    for i = #watches, 1, -1 do
        local w = watches[i]
        local v = balance(w.bucket)
        if v and v - w.base >= w.amount then
            table.remove(watches, i)
            local take = takeBack
            if take then take(w.who, w.amount, w.bucket) end
        elseif now >= w.untilAt then
            table.remove(watches, i)
            vise.log(string.format("[leonida] watch over: %d never showed up (bucket %08X), it stays on the account", w.amount, w.bucket))
        end
    end
end

local function checkLatePayments()
    local now = vise.time.clock()
    checkWatches(now)
    if #lateChecks == 0 then return end
    for i = #lateChecks, 1, -1 do
        local c = lateChecks[i]
        if now >= c.at then
            table.remove(lateChecks, i)
            local v = balance(c.bucket)
            if v == nil then
                vise.log(string.format("[leonida] late check: balance unreadable (bucket %08X, asked %d)", c.bucket, c.delta))
            elseif (c.delta > 0 and v < c.expect) or (c.delta < 0 and v > c.expect) then
                vise.log(string.format("[leonida] WARNING late check: payment of %d did not land (bucket %08X, expected %d, now %d). Please report this with vise.log.",
                    c.delta, c.bucket, c.expect, v))
                -- Money from the account that never reached the game goes back on the account
                local missing = math.min(c.expect - v, c.delta)
                local give = giveBack
                if c.who and c.delta > 0 and missing > 0 and give then
                    give(c.who, missing, c.bucket)
                    table.insert(watches, { who = c.who, bucket = c.bucket, amount = missing, base = v,
                        untilAt = now + WATCH_SECONDS })
                end
            else
                vise.log(string.format("[leonida] late check ok (bucket %08X, now %d)", c.bucket, v))
            end
        end
    end
end

-- Books money in the game and returns how much really changed: the balance is read
-- again afterwards. If it doesn't look changed yet but VISE reported success, VISE is
-- trusted (cash into an empty $0 pocket lands a moment later) and the balance is checked
-- again a few seconds later. Second result: why nothing moved ("unreadable" or "refused").
local function book(bucket: number, delta: number, who: string?): (number, string?)
    local before = balance(bucket)
    if before == nil then
        vise.log(string.format("[leonida] balance unreadable (bucket %08X)", bucket))
        return 0, "unreadable"
    end
    local answer = call("VISE::_ADD_CASH", "u32,i64->i64", bucket, delta)
    local after = balance(bucket)
    if after == nil then
        vise.log(string.format("[leonida] balance unreadable after booking (bucket %08X, asked %d, answer %s)",
            bucket, delta, tostring(answer)))
        return 0, "unreadable"
    end
    local moved = after - before
    -- the mod's own bookings don't count as late money showing up
    for _, w in watches do
        if w.bucket == bucket then w.base += moved end
    end
    if moved == delta then return moved, nil end
    -- VISE reported success: trust it. Cash into an empty ($0) pocket goes through the
    -- game's own payment and lands a moment later, so the balance read now is still old.
    if answer == before + delta then
        vise.log(string.format("[leonida] balance not changed yet, trusting VISE's answer (bucket %08X, asked %d, answer %s)",
            bucket, delta, tostring(answer)))
        for _, w in watches do
            if w.bucket == bucket then w.base += delta end
        end
        table.insert(lateChecks, { bucket = bucket, expect = before + delta, delta = delta,
            at = vise.time.clock() + LATE_CHECK_SECONDS, who = who })
        return delta, nil
    end
    vise.log(string.format("[leonida] asked %d, really %d (bucket %08X, before %d, after %d, answer %s)",
        delta, moved, bucket, before, after, tostring(answer)))
    return moved, if moved == 0 then "refused" else nil
end

-- BuckMe room from the game (VISE 0.9.1 and newer): the game says how much more BuckMe
-- holds, so no limit has to be guessed. With an older VISE (or if the game refuses it)
-- the mod uses its own limit (BUCKME LIMIT) instead. How the money itself goes to BuckMe:
-- see "Grow.toBuckMe".
local bankNative = true -- false once VISE says it doesn't have it (until the game restarts)
local function bankNativeCall(name: string, sig: string, ...: any): number?
    if not bankNative then return nil end
    local ok, v = pcall(N.call, name, sig, ...)
    if not ok then
        bankNative = false
        vise.log("[leonida] " .. name .. " not available (VISE 0.9.1 or newer has it), using the BuckMe limit instead: " .. tostring(v))
        return nil
    end
    if type(v) ~= "number" or v < 0 then return nil end
    return v
end
-- How much more BuckMe holds, as the game says (nil: not known this way).
local function gameBankRoom(): number?
    return bankNativeCall("VISE::_BANK_ROOM", "->i64")
end

------------------------------------------------------------------ accounts (in the save)
local accounts: { [string]: number } = {}
local extra: { string } = {} -- save items this version doesn't know: written back unchanged
local learnedLimit: number? = nil -- BuckMe limit learned for this save ("L=" in the save)
local chosenLimit: number? = nil -- BuckMe limit picked at the teller for this save ("C=")
-- Last transactions, newest first ("T=" items): who.kind.amount[.other]
-- Money sent to a character who hasn't been told yet ("N=" items: who.amount). Shown as a
-- phone notification when that character is played next. Older versions keep it unchanged.
local news: { [string]: number } = {}
local HISTORY_MAX = 40
local history: { string } = {}
local generation = -1
local ready = false

local function encode(): string
    local parts = { "B2" }
    for who, amount in accounts do table.insert(parts, who .. "=" .. tostring(amount)) end
    if learnedLimit then table.insert(parts, "L=" .. tostring(learnedLimit)) end
    if chosenLimit then table.insert(parts, "C=" .. tostring(chosenLimit)) end
    for who, amount in news do table.insert(parts, "N=" .. who .. "." .. tostring(amount)) end
    for _, entry in history do table.insert(parts, "T=" .. entry) end
    Grow.encode(parts)
    for _, item in extra do table.insert(parts, item) end
    return table.concat(parts, ";")
end

local function decode(payload: string?)
    table.clear(accounts)
    table.clear(extra)
    learnedLimit = nil
    chosenLimit = nil
    table.clear(history)
    table.clear(news)
    Grow.clear()
    if payload == nil then return end
    local tag = payload:sub(1, 2)
    if tag ~= "B1" and tag ~= "B2" then return end
    for item in payload:gmatch("[^;]+") do
        local who, amount = item:match("^(0x%x+)=(%d+)$")
        local limit = item:match("^L=(%d+)$")
        local chosen = item:match("^C=(%d+)$")
        local entry = item:match("^T=(.+)$")
        local newsWho, newsAmount = item:match("^N=(0x%x+)%.(%d+)$")
        if who then
            accounts[who] = tonumber(amount) or 0
        elseif limit then
            learnedLimit = tonumber(limit)
        elseif chosen then
            chosenLimit = tonumber(chosen)
        elseif newsWho then
            news[newsWho] = tonumber(newsAmount) or 0
        elseif entry then
            if #history < HISTORY_MAX then table.insert(history, entry) end
        elseif Grow.decode(item) then
            continue
        elseif item ~= "B1" and item ~= "B2" and item:sub(1, 1) ~= "@"
            and not item:match("^H=%d+$") and item ~= "I=1" then
            -- dropped: "@" old ATM data, "H=" and "I=1" (hint counts of 0.3.0 test builds)
            table.insert(extra, item)
            -- Load check: something that looks like an account but can't be read is kept
            -- as it is (written back unchanged) and reported; nothing is changed.
            if item:match("^0x") then
                vise.log("[leonida] WARNING save check: unreadable account item kept as is: " .. item:sub(1, 60))
            end
        end
    end
    for who, amount in accounts do
        if amount > 999999999999 then
            vise.log(string.format("[leonida] WARNING save check: very large balance for %s: %d", who, amount))
        end
    end
    for _, entry in history do
        if not entry:match("^[^.]+%.%a%.%d+") then
            vise.log("[leonida] WARNING save check: unreadable history item kept as is: " .. entry:sub(1, 60))
        end
    end
end

-- true when the accounts in memory are newer than the save (a save failed after money had
-- already moved in the game). The mod then tries to save again every second.
local unsaved = false
local nextSaveRetry = 0

local function save(): boolean
    local ok = vise.gameui.save_set(SAVE_NAME, generation, encode()) == true
    if ok then
        if unsaved then vise.log("[leonida] accounts saved after an earlier failed save") end
        unsaved = false
    end
    return ok
end

-- For when money has already moved in the game and the account must follow it: never
-- undo the account, keep it in memory and keep trying to save it.
local function saveOrRetry(why: string)
    if save() then return end
    unsaved = true
    nextSaveRetry = vise.time.clock() + 1
    vise.log("[leonida] save failed (" .. why .. "), will try again: " .. encode())
end

-- The BuckMe limit in use: the setting if it is a number, else the one picked at the
-- teller for this save, else the one learned for this save.
local function buckmeLimit(): number
    if BUCKME_LIMIT > 0 then return BUCKME_LIMIT end
    return chosenLimit or learnedLimit or BUCKME_START
end

-- The story's limit step that holds this amount (the lowest step at or above it).
local function tierFor(amount: number): number
    for _, tier in BUCKME_TIERS do
        if amount <= tier then return tier end
    end
    return amount
end

-- Automatic learning: the mod never puts BuckMe over the limit, so if BuckMe is over it,
-- the game did that, which means the game's limit is at least the next step. (A trainer
-- that sets BuckMe can fool this: then pick the limit under BUCKME LIMIT.)
local function learnLimit(bank: number?)
    if BUCKME_LIMIT > 0 or not ready or bank == nil then return end
    local newLimit = tierFor(math.max(learnedLimit or BUCKME_START, bank))
    if newLimit == learnedLimit then return end
    local old = learnedLimit
    learnedLimit = newLimit
    if save() then
        vise.log("[leonida] BuckMe limit " .. (if old then "raised" else "set") .. ": " .. money(newLimit))
    else
        learnedLimit = old
    end
end

local function me(): string?
    local h = call("PLAYER::PLAYER_PED_ID", "->h")
    if type(h) == "string" and N.handle_valid(h) then return h end
    return nil
end

local function whoAmI(): string?
    local ped = me()
    if ped == nil then return nil end
    local model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", ped)
    if model == nil then return nil end
    return tostring(model)
end

-- Remembers that this character has been played in this save: they get an account
-- (at $0), which is what lets the other character send them money.
local function noteCharacter()
    if not ready then return end
    local who = whoAmI()
    if who == nil or NAMES[who] == nil or accounts[who] ~= nil then return end
    accounts[who] = 0
    if save() then
        vise.log("[leonida] " .. NAMES[who] .. " played in this save: account opened")
    else
        accounts[who] = nil
    end
end

------------------------------------------------------------------ history
-- Short codes for the two main characters keep the save small.
local function shortWho(who: string): string
    local name = NAMES[who]
    return if name then name:sub(1, 1) else who
end
local function longWho(code: string): string
    for key, name in NAMES do
        if name:sub(1, 1) == code then return key end
    end
    return code
end

-- kind: D cash in, W cash out, F from BuckMe, B to BuckMe, S sent, R received,
-- P paid to Vice Living, I income from Vice Living (V: paid, from a 0.4.0 trial build),
-- G donation, E interest, O loan taken, Q loan payment
local function addHistory(who: string, kind: string, amount: number, other: string?)
    if amount <= 0 then return end
    local entry = shortWho(who) .. "." .. kind .. "." .. tostring(math.floor(amount))
        .. (if other then "." .. shortWho(other) else "")
    table.insert(history, 1, entry)
    while #history > HISTORY_MAX do table.remove(history) end
    saveOrRetry("history")
end

-- This character's last transactions as panel lines, newest first.
local function historyLines(who: string, count: number): { string }
    local out: { string } = {}
    for _, entry in history do
        local w, kind, amount, other = entry:match("^([^.]+)%.(%a)%.(%d+)%.?([^.]*)$")
        if w and longWho(w) == who then
            local a = money(tonumber(amount) or 0)
            local otherName = NAMES[longWho(other or "")] or "?"
            -- One menu row each: what happened, then the amount (+ in, - out)
            local line = if kind == "D" then "Cash in +" .. a
                elseif kind == "W" then "Cash out -" .. a
                elseif kind == "F" then "From BuckMe +" .. a
                elseif kind == "B" then "To BuckMe -" .. a
                elseif kind == "S" then "Sent to " .. otherName .. " -" .. a
                elseif kind == "R" then "From " .. otherName .. " +" .. a
                elseif kind == "P" or kind == "V" then "Vice Living -" .. a
                elseif kind == "I" then "Vice Living +" .. a
                elseif kind == "G" then "Donation -" .. a
                elseif kind == "E" then "Interest +" .. a
                elseif kind == "O" then "Loan +" .. a
                elseif kind == "Q" then "Loan payment -" .. a
                else a
            table.insert(out, line)
            if #out >= count then break end
        end
    end
    return out
end

------------------------------------------------------------------ rules
-- If something stands in the way, returns the text to show on the panel.
local function blocked(onPhone: boolean?): string?
    if not ready then return "The bank is unavailable right now." end
    if call("VISE::_IS_MISSION_ACTIVE", "->b") ~= false then return "Not available during a mission." end
    local ped = me()
    if ped == nil then return "The bank is unavailable right now." end
    local wanted = call("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", ped)
    if type(wanted) == "number" and wanted > 0 then return "Not available while wanted." end
    if not onPhone and call("WEAPON::IS_PED_ARMED", "h,i32->b", ped, 6) == true then return "Put your weapon away." end
    return nil
end

------------------------------------------------------------------ transactions
-- All return (error text, amount booked); on success the error is nil. The amount can be
-- less than asked (pocket, limit or balance too small); the message shows the real amount.

local MSG_UNREADABLE = "Couldn't read your balance. Nothing moved."
local MSG_REFUSED = "The game didn't accept the transaction. Nothing moved."
local MSG_SAVE = "Couldn't write to your save. Nothing moved."
-- The game deletes a BuckMe at $0 (it also opens at $0) and only an ATM deposit brings it back.
local MSG_BUCKME_EMPTY = "Your BuckMe is empty. Deposit some cash at an ATM first."
local MSG_BUCKME_NOTHING = "Your BuckMe is empty. Nothing to move."
local MSG_BUCKME_LAST = "Only $1 is left in BuckMe. It has to stay there."

local function placeName(bucket: number): string
    return if bucket == WALLET then "pocket" else "BuckMe"
end

local function bookError(reason: string?): string
    return if reason == "unreadable" then MSG_UNREADABLE
        elseif reason == "full" then "BuckMe limit reached."
        else MSG_REFUSED
end

-- From the game into the account: take it from the game first, then write the save;
-- if that fails, give the money back. BuckMe always keeps $1: the game deletes a BuckMe
-- that reaches $0 and VISE can't add to it again (an ATM deposit brings it back).
local function deposit(who: string, bucket: number, amount: number): (string?, number)
    local have = balance(bucket)
    if have == nil then return MSG_UNREADABLE, 0 end
    local usable = if bucket == BANK then have - 1 else have
    amount = math.min(amount, usable)
    if amount <= 0 then
        return (if bucket == WALLET then "You have no cash to deposit."
            elseif have <= 0 then MSG_BUCKME_NOTHING else MSG_BUCKME_LAST), 0
    end
    local moved, reason = book(bucket, -amount)
    local taken = -moved
    if taken <= 0 then return bookError(reason), 0 end
    local old = accounts[who] or 0
    accounts[who] = old + taken
    if not save() then
        -- Give the money back. Whatever the game doesn't take back stays on the account,
        -- so no money is ever lost.
        local returned = math.clamp(book(bucket, taken), 0, taken)
        if returned < taken then
            accounts[who] = old + (taken - returned)
            saveOrRetry("deposit refund short by " .. tostring(taken - returned))
            vise.log(string.format("[leonida] deposit: save failed and only %s of %s went back; the rest stays on the account",
                money(returned), money(taken)))
            addHistory(who, if bucket == WALLET then "D" else "F", taken - returned)
            Grow.did(who, "in", taken - returned)
            return nil, taken - returned
        end
        accounts[who] = old
        return MSG_SAVE, 0
    end
    vise.log(string.format("[leonida] deposited %s from %s, account %s", money(taken), placeName(bucket), money(accounts[who] or 0)))
    addHistory(who, if bucket == WALLET then "D" else "F", taken)
    Grow.did(who, "in", taken)
    return nil, taken
end

-- From BuckMe into the account, through the game's own transaction (VISE 0.9.7 and newer), so
-- BuckMe's books stay right for ATMs and purchases. The game books it a moment later, so the
-- account gets the money only once BuckMe has really gone down (see debitTick). One at a time.
local DEBIT_WAIT = 3        -- seconds BuckMe normally has to go down
local DEBIT_LATE = 60       -- seconds it is still watched after that
local debitNative = true    -- false: the way before 0.4.9 (until the script loads again)
local debit: { who: string, amount: number, before: number, waited: number, last: number, told: boolean }? = nil
local MSG_DEBIT_WAIT = "One moment, BuckMe is still busy with the last transfer."
local debitDone: ((who: string, text: string, isError: boolean) -> ())? = nil -- shows the result

local function fromBuckMe(who: string, amount: number): (string?, number, ...string)
    if debit or Grow.credit then return MSG_DEBIT_WAIT, 0 end
    if not debitNative then return deposit(who, BANK, amount) end
    local have = balance(BANK)
    if have == nil then return MSG_UNREADABLE, 0 end
    amount = math.min(amount, have - 1)
    if amount <= 0 then return (if have <= 0 then MSG_BUCKME_NOTHING else MSG_BUCKME_LAST), 0 end
    local ok, took = pcall(N.call, "VISE::_BANK_DEBIT", "i64->i64", amount)
    if not ok then
        -- older VISE: nothing was asked of the game
        debitNative = false
        vise.log("[leonida] VISE::_BANK_DEBIT not available (VISE 0.9.7 or newer has it), booking BuckMe the old way: " .. tostring(took))
        return deposit(who, BANK, amount)
    end
    if took ~= amount then
        -- Refused: nothing is booked now. Not tried the old way in the same press, in case the
        -- game is only slow; the next press uses the old way.
        debitNative = false
        vise.log(string.format("[leonida] BuckMe transaction refused (asked %d, answer %s, BuckMe %d), the old way from now on",
            amount, tostring(took), have))
        return "The game didn't accept it. Nothing moved, please try again.", 0
    end
    debit = { who = who, amount = amount, before = have, waited = 0, last = vise.time.clock(), told = false }
    return nil, 0, "Moving " .. money(amount) .. " from BuckMe..."
end

-- Every tick while a BuckMe transaction is open.
local function debitTick(now: number)
    local d = debit
    if d == nil or not ready then return end
    local step = math.clamp(now - d.last, 0, 1)
    d.last = now
    -- BuckMe is the played character's: only look (and count time) while it is the same one
    if whoAmI() ~= d.who then return end
    d.waited += step
    local have = balance(BANK)
    local gone = if have then d.before - have else 0
    -- Late, only the exact amount counts, so a purchase isn't taken for this transfer
    if gone == d.amount or (gone > d.amount and not d.told) then
        debit = nil
        for _, w in watches do
            if w.bucket == BANK then w.base -= d.amount end
        end
        accounts[d.who] = (accounts[d.who] or 0) + d.amount
        saveOrRetry("from BuckMe " .. tostring(d.amount))
        vise.log(string.format("[leonida] deposited %s from BuckMe (game transaction, booked after %.2f s), account %s",
            money(d.amount), d.waited, money(accounts[d.who] or 0)))
        addHistory(d.who, "F", d.amount)
        Grow.did(d.who, "in", d.amount)
        local done = debitDone
        if done then done(d.who, "Moved " .. money(d.amount) .. " from BuckMe.", false) end
        return
    end
    if d.waited >= DEBIT_WAIT and not d.told then
        d.told = true
        debitNative = false
        vise.log(string.format("[leonida] WARNING BuckMe didn't go down by %d (before %d, now %s): nothing added to the account, still watching",
            d.amount, d.before, tostring(have)))
        local done = debitDone
        if done then done(d.who, "The game didn't move the money. Your account is unchanged.", true) end
    elseif d.waited >= DEBIT_WAIT + DEBIT_LATE then
        debit = nil
        vise.log(string.format("[leonida] BuckMe transfer of %d given up, nothing was added to the account (BuckMe now %s)",
            d.amount, tostring(have)))
    end
end

-- Money that left the account but never showed up in the game (checked a few seconds
-- later) goes back on the account, with a notice.
giveBack = function(who: string, amount: number, bucket: number)
    accounts[who] = (accounts[who] or 0) + amount
    saveOrRetry("give back " .. tostring(amount))
    addHistory(who, if bucket == WALLET then "D" else "F", amount)
    Grow.takenOut(who, bucket, -amount)
    local where = if bucket == WALLET then "your pocket" else "BuckMe"
    vise.log(string.format("[leonida] %s didn't reach %s: back on the account, now %s",
        money(amount), where, money(accounts[who] or 0)))
    pendingNotice = string.format("%s didn't reach %s. It is back in your account.", money(amount), where)
end
-- ... and when it shows up there after all, it comes off the account again.
takeBack = function(who: string, amount: number, bucket: number)
    local have = accounts[who] or 0
    local take = math.min(amount, have)
    accounts[who] = have - take
    saveOrRetry("take back " .. tostring(take))
    addHistory(who, if bucket == WALLET then "W" else "B", take)
    local where = if bucket == WALLET then "your pocket" else "BuckMe"
    vise.log(string.format("[leonida] %s reached %s late: taken off the account again (%s), now %s",
        money(amount), where, money(take), money(accounts[who] or 0)))
    if take < amount then
        vise.log(string.format("[leonida] WARNING: only %s of %s could be taken back (account too small)", money(take), money(amount)))
    end
    pendingNotice = string.format("%s reached %s late. Taken off your account again.", money(amount), where)
end

-- From the account into the game: take it off the account and save first, then book it
-- in the game. If the game books less, only the part that didn't go through comes back.
local function withdraw(who: string, bucket: number, amount: number, room: number): (string?, number)
    local old = accounts[who] or 0
    if old <= 0 then return "Your account is empty.", 0 end
    if bucket == BANK then
        if debit then return MSG_DEBIT_WAIT, 0 end
        local have = balance(BANK)
        if have == nil then return MSG_UNREADABLE, 0 end
        if have <= 0 then return MSG_BUCKME_EMPTY, 0 end
    end
    amount = math.min(amount, old, room)
    if amount <= 0 then
        return (if bucket == WALLET then "Your pocket is full (" .. money(WALLET_CAP) .. " max)."
            else "BuckMe limit reached."), 0
    end
    accounts[who] = old - amount
    if not save() then
        accounts[who] = old
        return MSG_SAVE, 0
    end
    local moved, reason = book(bucket, amount, who)
    local given = math.clamp(moved, 0, amount)
    if given < amount then
        -- The part that didn't reach the game goes back on the account. This save must not
        -- be lost (the save now holds the smaller balance), so it is retried until it works.
        accounts[who] = old - given
        saveOrRetry("withdraw short by " .. tostring(amount - given))
        if given == 0 then return bookError(reason), 0 end
    end
    vise.log(string.format("[leonida] withdrew %s to %s, account %s", money(given), placeName(bucket), money(accounts[who] or 0)))
    addHistory(who, if bucket == WALLET then "W" else "B", given)
    Grow.takenOut(who, bucket, given)
    return nil, given
end

-- From the account to BuckMe. The game keeps BuckMe in up to four boxes, each with a limit of its
-- own. VISE::_ADD_CASH puts everything in the last box, whatever fits there, and the game seems to
-- refuse payments from a box that is too full. The game's own payment (VISE::_BANK_CREDIT) spreads
-- it over the boxes. It can report success and then hold the money back (0.4.4 lost money that
-- way), so its answer is never trusted: the transfer only counts once BuckMe has really gone up
-- (see Grow.creditTick). If it doesn't, the money goes back on the account, and until the next
-- save load transfers go the old way (withdraw).
Grow.creditNative = true
Grow.CREDIT_WAIT = 3     -- seconds BuckMe normally has to go up

Grow.credit = nil        -- the open transfer: who, amount, before, waited, last
function Grow.toBuckMe(who: string, amount: number, room: number): (string?, number, ...string)
    if debit or Grow.credit then return MSG_DEBIT_WAIT, 0 end
    if not Grow.creditNative then return withdraw(who, BANK, amount, room) end
    local old = accounts[who] or 0
    if old <= 0 then return "Your account is empty.", 0 end
    local have = balance(BANK)
    if have == nil then return MSG_UNREADABLE, 0 end
    if have <= 0 then return MSG_BUCKME_EMPTY, 0 end
    amount = math.min(amount, old, room)
    if amount <= 0 then return "BuckMe limit reached.", 0 end
    accounts[who] = old - amount
    if not save() then
        accounts[who] = old
        return MSG_SAVE, 0
    end
    local ok, took = pcall(N.call, "VISE::_BANK_CREDIT", "i64->i64", amount)
    local booked = if ok and type(took) == "number" then math.clamp(took, 0, amount) else 0
    if booked < amount then
        -- what the game didn't take goes back at once
        accounts[who] = old - booked
        saveOrRetry("to BuckMe short by " .. tostring(amount - booked))
    end
    if booked == 0 then
        Grow.creditNative = false
        vise.log(string.format("[leonida] the game's BuckMe payment was refused (asked %d, answer %s, BuckMe %d), the old way from now on",
            amount, tostring(took), have))
        if not ok then return withdraw(who, BANK, amount, room) end -- older VISE: nothing was asked of the game
        -- Not tried the old way in the same press, in case the game is only slow.
        return "The game didn't accept it. Nothing moved, please try again.", 0
    end
    Grow.credit = { who = who, amount = booked, before = have, waited = 0, last = vise.time.clock() }
    return nil, 0, "Moving " .. money(booked) .. " to BuckMe..."
end

-- Every tick while a transfer to BuckMe is open.
function Grow.creditTick(now: number)
    local c = Grow.credit
    if c == nil or not ready then return end
    local step = math.clamp(now - c.last, 0, 1)
    c.last = now
    -- BuckMe is the played character's: only look (and count time) while it is the same one
    if whoAmI() ~= c.who then return end
    c.waited += step
    local have = balance(BANK)
    local done = debitDone
    if have and have - c.before >= c.amount then
        Grow.credit = nil
        for _, w in watches do
            if w.bucket == BANK then w.base += c.amount end
        end
        vise.log(string.format("[leonida] withdrew %s to BuckMe (game transaction, booked after %.2f s), account %s",
            money(c.amount), c.waited, money(accounts[c.who] or 0)))
        addHistory(c.who, "B", c.amount)
        Grow.takenOut(c.who, BANK, c.amount)
        if done then done(c.who, "Moved " .. money(c.amount) .. " to BuckMe.", false) end
    elseif c.waited >= Grow.CREDIT_WAIT then
        Grow.credit = nil
        Grow.creditNative = false
        accounts[c.who] = (accounts[c.who] or 0) + c.amount
        saveOrRetry("BuckMe payment back " .. tostring(c.amount))
        table.insert(watches, { who = c.who, bucket = BANK, amount = c.amount, base = have or c.before,
            untilAt = now + WATCH_SECONDS })
        vise.log(string.format("[leonida] WARNING BuckMe didn't go up by %d (before %d, now %s): back on the account, still watching, the old way from now on",
            c.amount, c.before, tostring(have)))
        if done then done(c.who, "The game didn't move the money. It is back in your account.", true) end
    end
end

-- Between Jason's and Lucia's accounts: only the save changes, nothing in the game.
local function transfer(from: string, to: string, amount: number): (string?, number)
    local oldFrom, oldTo = accounts[from] or 0, accounts[to] or 0
    if oldFrom <= 0 then return "Your account is empty.", 0 end
    amount = math.min(amount, oldFrom)
    accounts[from] = oldFrom - amount
    accounts[to] = oldTo + amount
    local oldNews = news[to]
    news[to] = (oldNews or 0) + amount
    if not save() then
        accounts[from], accounts[to] = oldFrom, oldTo
        news[to] = oldNews :: any
        return MSG_SAVE, 0
    end
    vise.log(string.format("[leonida] sent %s to %s, account %s", money(amount), NAMES[to] or to, money(accounts[from] or 0)))
    addHistory(to, "R", amount, from)
    addHistory(from, "S", amount, to)
    Grow.did(from, "sent", amount)
    return nil, amount
end

------------------------------------------------------------------ interest, donations, loans, messages
-- All per character and kept in the story save. Once a game day, at 23:30, the account earns
-- interest and a loan takes its installment. Only our own account is ever touched here: never
-- the pocket, never BuckMe, and nothing happens during missions or cutscenes.
-- Save items (older versions of the mod keep them unchanged):
--   G=who.donated  Y=who.last interest.all interest  O=who.borrowed.left.installment.overdue
--   D=date.day count.(1: payout waiting, + 2: 23:30 of that date counted)  M=who.new.day count.message code
local otherOf: (who: string) -> string?
local function growPart() -- a function of its own: Luau allows 200 locals in one
    local RATE, RATE_39, RATE_40 = 0.02, 0.04, 0.06 -- a game day: no title, title 39, title 40
    local FULL_UP_TO, ABOVE_CUT = 10000000, 0.01     -- above this much money the rate is 1% lower
    local BALANCE_MAX = 999999999999                 -- interest stops here
    local PAY_HOUR, PAY_MINUTE = 23, 30              -- the game's clock: just before the new day
    local PAY_GAP = 15 * 60       -- seconds of play between two payouts (one can wait for its turn)
    local LOAD_WAIT = 20          -- seconds after a save load before the date counts
    local LOAN_STEP, LOAN_MAX, LOAN_FEE, LOAN_DAYS = 50000, 5000000, 0.25, 10
    local LOAN_ROWS = { 50000, 100000, 250000, 500000, 1000000, 2500000, 5000000 }
    local MESSAGES_MAX = 20       -- kept for each character
    local THANKS_DELAY = 8        -- seconds until a charity writes back

    -- The number is the charity's name in the save: never change or reuse one.
    local CHARITIES: { any } = {
        { "Thoughts & Prayers Direct", 5000, "Delivered the same day. Nothing else is.", "Your donation was received with many thoughts. Prayers cost extra." },
        { "Spare a Buck Foundation", 10000, "One buck at a time. Yours first.", "We asked for one buck. You sent ten thousand. No refunds." },
        { "Leonida Food Blank", 15000, "The shelves are blank. So is the plan.", "Thanks to you our shelves are full. Of thank-you cards." },
        { "Gators Without Borders", 25000, "They wrestle paperwork. And gators.", "A gator crossed the county line today because of you. People are running." },
        { "Adopt-a-Pothole", 40000, "Give a hole a home.", "Meet Kevin. He is three feet wide and lives on your street. He loves tires." },
        { "Save the Flamingos Fund", 50000, "They stand on one leg to save on shoes.", "Your flamingo now stands on two legs. It looks wrong, but we are proud." },
        { "The Salvation Barmy", 75000, "Bells, coats and shouting.", "Bless you! A man with a bell will now follow you home." },
        { "World Wild Pelican Fund", 100000, "Every beak counts.", "Your pelican ate the thank-you letter. And the mailman's hat." },
        { "Doctors Without Parking", 125000, "They could save you, if they found a spot.", "Your doctor is on the way. Third time around the block." },
        { "Shell Shelter", 150000, "Homes for homeless hermit crabs.", "A hermit crab moved in today. He already complains about the neighbors." },
        { "Make-A-Fish Foundation", 200000, "Every kid deserves a fish.", "The kid wanted a dolphin. We explained the budget." },
        { "The Read Cross", 250000, "First aid for people who don't read.", "Thank you. Please read the attached 400 pages and sign at the cross." },
        { "Socks for Crocs", 300000, "Four feet each. It adds up.", "The crocs now own 900 socks. We are short two volunteers." },
        { "Grandmas in Need of Speed", 350000, "Zero to sixty, at eighty.", "Ethel, 82, got her turbo. Please stay off the sidewalk until Sunday." },
        { "Greenpiece", 500000, "They want a piece. Of the green.", "We took a piece. It was green. The planet says hi." },
        { "Plant-a-Parking-Lot", 600000, "Because trees don't validate.", "Your parking lot is growing nicely. We water it every morning." },
        { "World Heat Organization", 750000, "Fighting the cold, one summer at a time.", "It is 97 degrees today. You're welcome." },
        { "UNIKIDS", 1000000, "For kids of all sizes, mostly small.", "The children thank you. One of them asked for your car." },
        { "Oxfarm", 1500000, "An ox in every farm.", "We bought the ox. Then the ox bought the farm." },
        { "Habitat for Vanity", 2500000, "Everyone deserves a second pool.", "A family of two finally has nine bathrooms. They cried. It echoed." },
        { "Feed the Influencers", 3500000, "They can't eat likes. They tried.", "Lunch was served. Nobody ate, but the photos are amazing." },
        { "Amnesia International", 5000000, "They never forget. What was the question?", "Thank you for your donation. Who is this?" },
        { "Save the Mansions Trust", 7500000, "Some only have one helipad.", "The west wing is safe. The butler wept with joy, on schedule." },
        { "Billionaires in Need", 10000000, "Down to their last yacht.", "Your ten million made a real difference. Nobody noticed." },
    }
    -- first and last charity of each list
    Grow.modName = "Vice Living"
    Grow.LISTS = { { "Small change", 1, 7 }, { "Serious money", 8, 17 }, { "Obscene wealth", 18, 24 } }
    -- Titles by the money given in all; before the first one: Professional Cheapskate
    local FIRST_TITLE = "Professional Cheapskate"
    local TITLES: { any } = {
        { 10000, "Loose Change Hero" }, { 15000, "Eye Contact Avoider" }, { 25000, "Coupon Samaritan" },
        { 35000, "Tip Jar Titan" }, { 50000, "Guilt Trip Tourist" }, { 75000, "Free Tote Bag Owner" },
        { 100000, "Checkout Round-Upper" }, { 135000, "Bake Sale Baron" }, { 175000, "Receipt Collector" },
        { 225000, "Fun Run Walker" }, { 275000, "Thoughts and Prayers Pro" }, { 335000, "Wristband Activist" },
        { 400000, "Tax Write-Off Artist" }, { 500000, "Hashtag Humanitarian" }, { 650000, "Humblebrag Donor" },
        { 800000, "Raffle Prize Hoarder" }, { 1000000, "Selfie Philanthropist" }, { 1250000, "Telethon Crier" },
        { 1500000, "Charity Golf Cheater" }, { 1850000, "Open Bar Altruist" }, { 2250000, "Gala Dinner Regular" },
        { 2600000, "Shrimp Buffet Benefactor" }, { 3000000, "Silent Auction Shouter" }, { 3500000, "Red Carpet Rescuer" },
        { 4000000, "Name on a Bench" }, { 4700000, "Parking Spot Namesake" }, { 5500000, "\"Anonymous, Told Everyone\"" },
        { 6200000, "Ribbon Cutting Addict" }, { 7000000, "Hospital Wing Owner" }, { 8000000, "Keynote Crybaby" },
        { 9000000, "Giant Check Collector" }, { 10000000, "Offshore Angel" }, { 11000000, "Reputation Launderer" },
        { 12500000, "Self-Named Foundation" }, { 14000000, "Paid Documentary Hero" }, { 15500000, "Self-Nominated Humanitarian" },
        { 17000000, "Statue Pending" }, { 18000000, "Stained Glass Model" }, { 19000000, "Halo Fitting Booked" },
        { 20000000, "Saint of Leonida" },
    }

    local donated: { [string]: number } = {}
    local earned: { [string]: { last: number, total: number } } = {}
    type Loan = { amount: number, left: number, part: number, due: number }
    local loans: { [string]: Loan } = {}
    local messages: { [string]: { any } } = {}  -- newest first: { code, day, new }
    local lastDate: number? = nil               -- the game date already counted (nil: none yet)
    local dayCount, owed = 0, false
    local wasLate = false                       -- 23:30 of lastDate has already been counted
    local played, paidAt = 0, nil :: number?    -- seconds of play since the load, and at the last payout
    local lastTick, lastFrame = nil :: number?, nil :: number?
    local lastHour: number? = nil
    local outbox: { any } = {}                  -- notices on their way: { who, from, text, at }
    local moved: { [string]: number } = {}      -- what the player did since the last notice about it
    local movedAt, movedBy = 0, nil :: string?

    -------------------------------- in the save
    function Grow.clear()
        table.clear(donated) table.clear(earned) table.clear(loans) table.clear(messages)
        table.clear(outbox) table.clear(moved)
        lastDate, dayCount, owed, wasLate = nil, 0, false, false
        played, paidAt, lastTick, lastFrame, lastHour = 0, nil, nil, nil, nil
        movedBy = nil
    end
    function Grow.encode(parts: { string })
        local function add(...: any) table.insert(parts, string.format(...)) end
        for who, n in donated do add("G=%s.%d", shortWho(who), n) end
        for who, e in earned do add("Y=%s.%d.%d", shortWho(who), e.last, e.total) end
        for who, l in loans do add("O=%s.%d.%d.%d.%d", shortWho(who), l.amount, l.left, l.part, l.due) end
        if lastDate then add("D=%d.%d.%d", lastDate, dayCount, (if owed then 1 else 0) + (if wasLate then 2 else 0)) end
        for who, list in messages do
            for _, m in list do add("M=%s.%d.%d.%s", shortWho(who), if m.new then 1 else 0, m.day, m.code) end
        end
    end
    -- true when the save item is one of these
    function Grow.decode(item: string): boolean
        local function num(s: string?): number return tonumber(s) or 0 end
        local w, a, b, c, d = item:match("^G=(%a)%.(%d+)$")
        if w then donated[longWho(w)] = num(a) return true end
        w, a, b = item:match("^Y=(%a)%.(%d+)%.(%d+)$")
        if w then earned[longWho(w)] = { last = num(a), total = num(b) } return true end
        w, a, b, c, d = item:match("^O=(%a)%.(%d+)%.(%d+)%.(%d+)%.(%d+)$")
        if w then
            loans[longWho(w)] = { amount = num(a), left = num(b), part = math.max(1, num(c)), due = math.min(num(d), num(b)) }
            return true
        end
        a, b, c = item:match("^D=(%d+)%.(%d+)%.(%d)$")
        if a then
            lastDate, dayCount, owed, wasLate = num(a), num(b), num(c) % 2 == 1, num(c) >= 2
            return true
        end
        w, a, b, c = item:match("^M=(%a)%.(%d)%.(%d+)%.(.+)$")
        if w then
            local list = messages[longWho(w)] or {}
            messages[longWho(w)] = list
            if #list < MESSAGES_MAX then table.insert(list, { code = c, day = num(b), new = a == "1" }) end
            return true
        end
        return false
    end

    -------------------------------- donations and titles
    local function levelAt(total: number): number
        local level = 0
        for i, t in TITLES do if total >= t[1] then level = i end end
        return level
    end
    local function rateAt(level: number): number
        if level >= #TITLES then return RATE_40 end
        return RATE + (RATE_39 - RATE) * level / (#TITLES - 1)
    end
    function Grow.percent(rate: number): string
        return string.format("%.2f%%", rate * 100)
    end
    function Grow.titleName(level: number): string
        return if level <= 0 then FIRST_TITLE else TITLES[level][2]
    end
    -- total, level, title, rate; and the next title (or nil): name, total needed, rate
    function Grow.donor(who: string): any
        local total = donated[who] or 0
        local level = levelAt(total)
        local up = TITLES[level + 1]
        return { total = total, level = level, title = Grow.titleName(level), rate = rateAt(level), titles = #TITLES,
            from = if level > 0 then TITLES[level][1] else 0,
            nextTitle = up and up[2], nextAt = up and up[1], nextRate = if up then rateAt(level + 1) else nil }
    end
    function Grow.charity(id: number): any
        local c = CHARITIES[id]
        return c and { id = id, name = c[1], price = c[2], about = c[3], thanks = c[4] }
    end

    -------------------------------- messages
    local function addMessage(who: string, code: string)
        local list = messages[who] or {}
        messages[who] = list
        table.insert(list, 1, { code = code, day = dayCount, new = true })
        while #list > MESSAGES_MAX do table.remove(list) end
    end
    Grow.message = addMessage
    function Grow.unread(who: string?): number
        local n = 0
        for _, m in messages[who or ""] or {} do if m.new then n += 1 end end
        return n
    end
    -- What a message says: who it is from, a short name for the list, and the text.
    local function words(who: string, code: string): (string, string, string)
        local kind = code:sub(1, 1)
        local n: { number } = {}
        for part in code:gmatch("%.(%d+)") do table.insert(n, tonumber(part) or 0) end
        local a, b, c, d = n[1] or 0, n[2] or 0, n[3] or 0, n[4] or 0
        if kind == "c" then
            local ch = Grow.charity(a)
            if ch then return ch.name, ch.name, ch.thanks end
        elseif kind == "i" then
            local t: { string } = {}
            if a > 0 then table.insert(t, "Interest +" .. money(a) .. ".") end
            if b > 0 then table.insert(t, "Loan payment -" .. money(b) .. ".") end
            table.insert(t, "New balance " .. money(c) .. ".")
            if d > 0 then
                table.insert(t, money(d) .. " of your loan is overdue. No interest until it is paid, and money coming in pays it first.")
            end
            return "Leonida Account", "Daily summary", table.concat(t, " ")
        elseif kind == "t" then
            return "Leonida Account", "New title", string.format("You are now: %s (title %d of %d). Your interest is %s a day.",
                Grow.titleName(math.min(a, #TITLES)), a, #TITLES, Grow.percent(rateAt(a)))
        elseif kind == "s" then
            local from = NAMES[(who == "0xFBF1DAE41545B75D" and "0x6B13B6B43F959856") or "0xFBF1DAE41545B75D"]
            return from, from, from .. " sent you " .. money(a) .. ". It is in your bank account."
        elseif kind == "l" then
            return "Leonida Account", "Your loan", string.format("%s is in your account. %s goes back every day at 23:30, %d times. We know where you bank.",
                money(a), money(b), LOAN_DAYS)
        elseif kind == "f" then
            return "Leonida Account", "Loan paid off", "Your loan is paid off. We already miss you."
        elseif kind == "o" then
            return "Leonida Account", "Overdue payment", money(a) .. " from your account went to your overdue loan payment."
                .. (if b > 0 then " Still overdue: " .. money(b) .. "." else " You are up to date again.")
        end
        return "Leonida Account", "Message", "This message can't be read by this version of the mod."
    end
    -- The messages of a character: from, short, text, age, new
    function Grow.inbox(who: string): { any }
        local out: { any } = {}
        for i, m in messages[who] or {} do
            local from, short, text = words(who, m.code)
            local age = math.max(0, dayCount - m.day)
            table.insert(out, { index = i, from = from, short = short, text = text, new = m.new,
                age = if age == 0 then "Today" elseif age == 1 then "Yesterday" else tostring(age) .. " days ago" })
        end
        return out
    end
    function Grow.markRead(who: string)
        if Grow.unread(who) == 0 then return end
        for _, m in messages[who] do m.new = false end
        saveOrRetry("messages read")
    end
    local function notice(who: string, code: string, delay: number)
        local from, _short, text = words(who, code)
        table.insert(outbox, { who = who, from = from, text = text, at = vise.time.clock() + delay })
        while #outbox > 5 do table.remove(outbox, 1) end
    end

    function Grow.push(who: string, text: string)
        table.insert(outbox, { who = who, from = "Leonida Account", text = text, at = 0 })
    end

    function Grow.donate(who: string, id: number): (string?, number, ...string)
        local c = Grow.charity(id)
        if c == nil then return "Unknown charity.", 0 end
        local have = accounts[who] or 0
        if have < c.price then
            return "Your account has " .. money(have) .. ". " .. c.name .. " needs " .. money(c.price) .. ".", 0
        end
        local oldTotal = donated[who]
        local before = levelAt(oldTotal or 0)
        accounts[who] = have - c.price
        donated[who] = (oldTotal or 0) + c.price
        if not save() then
            accounts[who], donated[who] = have, oldTotal :: any
            return MSG_SAVE, 0
        end
        local level = levelAt(donated[who])
        addMessage(who, "c." .. tostring(id))
        notice(who, "c." .. tostring(id), THANKS_DELAY)
        local text = "Donated " .. money(c.price) .. " to " .. c.name .. "."
        if level > before then
            addMessage(who, "t." .. tostring(level))
            text ..= " New title: " .. Grow.titleName(level) .. "!"
        end
        vise.log(string.format("[leonida] %s donated %s to %s, %s in all (title %d), account %s", NAMES[who] or who,
            money(c.price), c.name, money(donated[who]), level, money(accounts[who])))
        addHistory(who, "G", c.price) -- saves the messages too
        Grow.did(who, "gave", c.price)
        return nil, c.price, text
    end

    -------------------------------- loans
    function Grow.loan(who: string): Loan?
        return loans[who]
    end
    function Grow.loanLimit(who: string): number
        return math.min(LOAN_MAX, math.floor((accounts[who] or 0) * 2 / LOAN_STEP) * LOAN_STEP)
    end
    function Grow.loanPart(amount: number): number
        return math.ceil(amount * (1 + LOAN_FEE) / LOAN_DAYS)
    end
    function Grow.loanRows(who: string): { number }
        local limit = Grow.loanLimit(who)
        local out: { number } = {}
        for _, a in LOAN_ROWS do if a <= limit then table.insert(out, a) end end
        if limit > 0 and table.find(out, limit) == nil then table.insert(out, limit) end
        return out
    end
    Grow.LOAN_NONE = "Loans start at " .. money(LOAN_STEP) .. ". Put at least " .. money(LOAN_STEP / 2) .. " in your account first."
    Grow.FEE, Grow.DAYS, Grow.LOAN_MAX = LOAN_FEE, LOAN_DAYS, LOAN_MAX

    function Grow.borrow(who: string, amount: number): (string?, number, ...string)
        if loans[who] then return "Pay back your loan first. One at a time.", 0 end
        local limit = Grow.loanLimit(who)
        if limit < LOAN_STEP then return Grow.LOAN_NONE, 0 end
        if amount > limit then return "You can borrow up to " .. money(limit) .. " right now.", 0 end
        local old = accounts[who] or 0
        local part = Grow.loanPart(amount)
        loans[who] = { amount = amount, left = math.floor(amount * (1 + LOAN_FEE) + 0.5), part = part, due = 0 }
        accounts[who] = old + amount
        if not save() then
            loans[who], accounts[who] = nil :: any, old
            return MSG_SAVE, 0
        end
        vise.log(string.format("[leonida] %s borrowed %s, pays back %s, account %s", NAMES[who] or who, money(amount),
            money(loans[who].left), money(accounts[who])))
        addMessage(who, string.format("l.%d.%d", amount, part))
        addHistory(who, "O", amount)
        Grow.did(who, "loan", amount)
        return nil, amount, "Borrowed " .. money(amount) .. ". " .. money(part) .. " goes back every day at 23:30, " .. tostring(LOAN_DAYS) .. " times."
    end

    -- Takes up to this much from the account for the loan (the caller saves). Returns how much.
    local function payLoan(who: string, amount: number): number
        local l = loans[who]
        if l == nil then return 0 end
        local pay = math.floor(math.min(amount, l.left, accounts[who] or 0))
        if pay <= 0 then return 0 end
        accounts[who] -= pay
        l.left -= pay
        l.due = math.max(0, math.min(l.due - pay, l.left))
        if l.left <= 0 then
            loans[who] = nil
            addMessage(who, "f")
        end
        return pay
    end
    -- all: the whole loan, else one installment
    function Grow.repay(who: string, all: boolean): (string?, number, ...string)
        local l = loans[who]
        if l == nil then return "You have no loan.", 0 end
        local want = if all then l.left else math.min(l.part, l.left)
        local have = accounts[who] or 0
        if have < want then return "You need " .. money(want) .. " in your account for that. It has " .. money(have) .. ".", 0 end
        local paid = payLoan(who, want)
        local left = loans[who]
        vise.log(string.format("[leonida] %s paid %s on the loan early, %s left, account %s", NAMES[who] or who, money(paid),
            money(if left then left.left else 0), money(accounts[who] or 0)))
        saveOrRetry("loan payment")
        addHistory(who, "Q", paid)
        Grow.did(who, "paid", paid)
        return nil, paid, if left then "Paid " .. money(paid) .. ". " .. money(left.left) .. " left." else "Your loan is paid off."
    end
    -- An overdue installment is taken as soon as there is money in the account.
    function Grow.collect()
        if not ready then return end
        for who, l in loans do
            if l.due > 0 and (accounts[who] or 0) > 0 then
                local paid = payLoan(who, l.due)
                local still = if loans[who] then loans[who].due else 0
                addMessage(who, string.format("o.%d.%d", paid, still))
                saveOrRetry("overdue loan payment")
                addHistory(who, "Q", paid)
                vise.log(string.format("[leonida] overdue loan payment of %s taken from %s, still overdue %s", money(paid), NAMES[who] or who, money(still)))
                pendingNotice = money(paid) .. " went to your overdue loan payment."
                return -- the table may have changed; the other character's turn is on the next tick
            end
        end
    end

    -------------------------------- interest, every day at 23:30
    -- How far the 15 minutes between two payouts have got: 0 to 1, a step a minute
    function Grow.waited(): number
        if paidAt == nil then return 1 end
        return math.clamp(math.floor((played - (paidAt :: number)) / 60) * 60 / PAY_GAP, 0, 1)
    end
    -- The hour of the game's clock
    function Grow.hour(): number
        local ok, h = pcall(N.call, "CLOCK::GET_CLOCK_HOURS", "->i32")
        return if ok and type(h) == "number" and h >= 0 and h <= 23 then h else 18
    end
    -- What the next payout would bring with the money that is there now
    function Grow.interest(who: string): number
        local l = loans[who]
        if not INTEREST or (l and l.due > 0) then return 0 end
        local have = accounts[who] or 0
        local rate = rateAt(levelAt(donated[who] or 0))
        local n = math.floor(math.min(have, FULL_UP_TO) * rate + math.max(0, have - FULL_UP_TO) * (rate - ABOVE_CUT) + 0.0001)
        return math.clamp(n, 0, math.max(0, BALANCE_MAX - have))
    end
    Grow.FULL_UP_TO, Grow.ABOVE_CUT = FULL_UP_TO, ABOVE_CUT
    function Grow.earned(who: string): any
        return earned[who] or { last = 0, total = 0 }
    end

    local function payout()
        local booked: { any } = {}
        for who in NAMES do
            if accounts[who] ~= nil then
                local gain = Grow.interest(who)
                accounts[who] += gain
                if INTEREST then
                    local e = earned[who] or { last = 0, total = 0 }
                    earned[who] = { last = gain, total = e.total + gain }
                end
                local l = loans[who]
                local paid, short = 0, 0
                if l then
                    l.due = math.min(l.due + l.part, l.left)
                    paid = payLoan(who, l.due)
                    short = if loans[who] then loans[who].due else 0
                end
                if gain > 0 or l then
                    local code = string.format("i.%d.%d.%d.%d", gain, paid, accounts[who], short)
                    addMessage(who, code)
                    notice(who, code, 1)
                    table.insert(booked, { who, gain, paid })
                end
                vise.log(string.format("[leonida] daily payout: %s interest %s, loan payment %s, overdue %s, account %s", NAMES[who],
                    money(gain), money(paid), money(short), money(accounts[who])))
            end
        end
        owed, paidAt = false, played
        saveOrRetry("daily payout")
        for _, b in booked do
            addHistory(b[1], "E", b[2])
            addHistory(b[1], "Q", b[3])
        end
    end

    -- The game's date as one number that only grows, or nil when the game doesn't say
    local clockSaid = false
    local function readDate(): (number?, number?, boolean)
        local function get(name: string): number?
            local ok, v = pcall(N.call, "CLOCK::GET_CLOCK_" .. name, "->i32")
            return if ok and type(v) == "number" then v else nil
        end
        local minute = get("MINUTES") or 0
        local hour, day, month, year = get("HOURS"), get("DAY_OF_MONTH"), get("MONTH"), get("YEAR")
        if not clockSaid then
            clockSaid = true
            vise.log(string.format("[leonida] game clock: year %s month %s day %s hour %s", tostring(year), tostring(month), tostring(day), tostring(hour)))
        end
        local late = hour ~= nil and hour * 60 + minute >= PAY_HOUR * 60 + PAY_MINUTE
        if day == nil or month == nil or year == nil or day < 1 or day > 31 or month < 0 or month > 12 or year < 1 then return nil, hour, late end
        return year * 416 + month * 32 + day, hour, late
    end
    -- the day after, also over the end of a month
    local function isNextDay(from: number, to: number): boolean
        return to == from + 1 or (to % 32 == 1 and from % 32 >= 28 and to > from and to - from <= 128)
    end

    -- Twice a second
    function Grow.tick(now: number, isQuiet: boolean)
        if not ready then return end
        -- play time: stands still while the game is paused
        local okFrame, frame = pcall(N.call, "MISC::GET_FRAME_COUNT", "->i32")
        if lastTick and not (okFrame and frame == lastFrame) then played += math.clamp(now - lastTick, 0, 2) end
        lastTick, lastFrame = now, if okFrame then frame else nil
        if isQuiet or played < LOAD_WAIT then return end
        local date, hour, late = readDate()
        if date == nil then -- no date from the game: a new day is when the hour starts over
            date = lastDate or 1
            if hour and lastHour and hour < lastHour - 12 then date = (date :: number) + 1 end
        end
        if hour then lastHour = hour end
        local old, new = lastDate, date :: number
        if old == nil or new < old or (new == old and wasLate and not late) then
            lastDate, wasLate = new, late -- the first time in this save, or the story turned the clock back
            saveOrRetry("game date")
        elseif new > old or late ~= wasLate then
            -- 23:30 came by? One payout, however many days went by.
            if not wasLate or (late and new > old) or (new > old and not isNextDay(old, new)) then owed = true end
            if new > old then dayCount += 1 end
            lastDate, wasLate = new, late
            saveOrRetry("game day")
        end
        if owed and (paidAt == nil or played - (paidAt :: number) >= PAY_GAP) then payout() end
    end

    -------------------------------- notices
    -- What the player does with the account: one notice for all of it, a moment after the last
    -- one (minus: it was undone).
    --   in  pocket  buckme  sent  gave  loan  paid  mod (paid to another mod)  modin (got from it)
    function Grow.did(who: string, what: string, amount: number)
        if movedBy ~= who then
            table.clear(moved)
            if amount < 0 then return end
        end
        movedBy = who
        moved[what] = (moved[what] or 0) + amount
        movedAt = vise.time.clock()
    end
    function Grow.takenOut(who: string, bucket: number, amount: number)
        Grow.did(who, if bucket == WALLET then "pocket" else "buckme", amount)
    end
    local function summary(who: string): string?
        local t: { string } = {}
        local function n(what: string): number return math.max(0, moved[what] or 0) end
        if n("in") > 0 then table.insert(t, money(n("in")) .. " deposited.") end
        local out: { string } = {}
        if n("pocket") > 0 then table.insert(out, money(n("pocket")) .. " to your pocket") end
        if n("buckme") > 0 then table.insert(out, money(n("buckme")) .. " to BuckMe") end
        if #out > 0 then table.insert(t, table.concat(out, ", ") .. ".") end
        if n("sent") > 0 then table.insert(t, money(n("sent")) .. " sent to " .. (NAMES[otherOf(who) or ""] or "?") .. ".") end
        if n("gave") > 0 then table.insert(t, money(n("gave")) .. " donated.") end
        if n("modin") > 0 then table.insert(t, money(n("modin")) .. " from " .. Grow.modName .. ".") end
        if n("mod") > 0 then table.insert(t, money(n("mod")) .. " paid to " .. Grow.modName .. ".") end
        if n("loan") > 0 then table.insert(t, money(n("loan")) .. " loan added.") end
        if n("paid") > 0 then
            local l = loans[who]
            table.insert(t, money(n("paid")) .. " paid on your loan. "
                .. (if l then money(l.left) .. " left to pay." else "It is paid off."))
            if #t == 1 then return t[1] end
        end
        if #t == 0 then return nil end
        local less = n("pocket") + n("buckme") + n("sent") + n("gave") + n("mod") + n("paid") > 0
        return table.concat(t, " ") .. " " .. money(accounts[who] or 0) .. (if less then " left" else "") .. " in your account."
    end
    -- The next notice for the character being played, or nil: from, text
    function Grow.nextNotice(now: number, who: string?): (string?, string?)
        if movedBy and now >= movedAt + LATE_CHECK_SECONDS + 1 then
            local by, text = movedBy :: string, nil
            if by == who then text = summary(by) end
            movedBy = nil
            table.clear(moved)
            if text then return "Leonida Account", text end
        end
        for i, o in outbox do
            if now >= o.at then
                table.remove(outbox, i)
                -- the other character reads it on the phone instead
                if o.who == who then return o.from, o.text end
                return nil, nil
            end
        end
        return nil, nil
    end

    -------------------------------- a clean start
    -- Empties everything the mod keeps in this save.
    function Grow.startFresh(who: string): (string?, number, ...string)
        if debit or Grow.credit or #lateChecks > 0 then return "One moment, a transfer is still being checked.", 0 end
        local before = encode()
        local date, count = lastDate, dayCount
        table.clear(accounts) table.clear(history) table.clear(news)
        learnedLimit, chosenLimit = nil, nil
        local time, frame, seconds, late = lastTick, lastFrame, played, wasLate
        Grow.clear()
        lastDate, dayCount, lastTick, lastFrame, played, paidAt, wasLate = date, count, time, frame, seconds, seconds, late
        accounts[who] = 0
        if not save() then
            decode(before)
            lastTick, lastFrame, played = time, frame, seconds
            return MSG_SAVE, 0
        end
        table.clear(watches)
        table.clear(Phone.dots)
        vise.log("[leonida] START FRESH: everything of this save cleared. It was: " .. before)
        return nil, 0, "Done. Your bank starts from zero in this save."
    end
end
growPart()

------------------------------------------------------------------ menu
-- The panel cuts a line that is too wide ("..."), so longer texts go on more lines.
local PANEL_LINE_CHARS = 30
local function wrapLines(text: string, width: number?): { string }
    local out: { string }, line: string = {}, ""
    for word in text:gmatch("%S+") do
        if #line == 0 then
            line = word
        elseif #line + 1 + #word <= (width or PANEL_LINE_CHARS) then
            line ..= " " .. word
        else
            table.insert(out, line)
            line = word
        end
    end
    if #line > 0 then table.insert(out, line) end
    return out
end

local ALL = -1
local AMOUNTS_CASH = { 100, 500, 1000, 2500, 5000, 10000, 20000, ALL }
local AMOUNTS_BUCKME = { 1000, 5000, 10000, 25000, 50000, 100000, 250000, 500000, ALL }
local AMOUNTS_SEND = { 1000, 5000, 10000, 25000, 50000, 100000, 250000, 500000, ALL }

type Action = {
    text: string, done: string, amounts: { number },
    run: (who: string, amount: number) -> (string?, number, ...string), -- 3rd: own message
    rowLabel: ((amount: number) -> string)?, -- row text of an amount, if not money
    -- Optional: a row text and message that depend on who is playing, and when to show it
    showsLimit: boolean?, -- the panel shows the BuckMe limit in this list
    showsRoom: boolean?, -- ... and how much more fits in BuckMe
    isHistory: boolean?, -- BACK, then the last transactions as greyed rows
    accent: string?, -- panel stripe: "cash" green, "buckme" purple (else pink)
    instant: boolean?, -- QUICK: runs at once on A (amount ALL), no amount list
    preview: ((who: string) -> number)?, short: string?, -- QUICK: what it would move now (panel)
    label: ((who: string) -> string)?, doneFor: ((who: string) -> string)?, only: ((who: string) -> boolean)?,
    amountsFor: ((who: string) -> { number })?, empty: string?, -- amounts that depend on who; the message when there are none
    info: ((who: string) -> { string })?, -- lines on the panel while its list is open
    -- Asks first: the questions (one after the other) and the words of the YES row
    ask: ((who: string, amount: number) -> { string })?, yes: ((amount: number) -> string)?,
    direct: boolean?, -- no amounts: A on the row goes straight to the question
}

-- The other main character (Jason <-> Lucia), or nil for anyone else.
function otherOf(who: string): string?
    if NAMES[who] == nil then return nil end
    for key in NAMES do
        if key ~= who then return key end
    end
    return nil
end

-- limits: OPTIONAL BUCKME (LeonidaBuckMeLimit.asi, comes with this mod) raises what the pocket
-- holds and says so every few seconds. When it goes quiet, the game's own $20,000 counts again.
Grow.CASH_MORE = { 50000, 100000, 250000, 500000 }
function Grow.pocketSaid(p: any)
    local n = if type(p) == "table" and p.v == 1 then tonumber(p.pocket) else nil
    if n and n >= 20000 and n <= 990000000 then Grow.pocket, Grow.pocketAt = math.floor(n), vise.time.clock() end
end
function Grow.checkPocket(now: number)
    local cap = if Grow.pocket and now < Grow.pocketAt + 15 then Grow.pocket else 20000
    if cap == WALLET_CAP then return end
    vise.log("[leonida] the pocket holds up to " .. money(cap))
    WALLET_CAP = cap
    table.clear(AMOUNTS_CASH)
    for _, a in { 100, 500, 1000, 2500, 5000, 10000, 20000 } do table.insert(AMOUNTS_CASH, a) end
    for _, a in Grow.CASH_MORE do
        if a <= cap then table.insert(AMOUNTS_CASH, a) end
    end
    table.insert(AMOUNTS_CASH, ALL)
end

local function walletRoom(): number
    return WALLET_CAP - (balance(WALLET) or WALLET_CAP)
end
local function buckmeRoom(): number
    local bank = balance(BANK)
    learnLimit(bank)
    local room = gameBankRoom()
    if room ~= nil then return room end
    local limit = buckmeLimit()
    return limit - (bank or limit)
end
local function amountOf(a: number): number
    return if a == ALL then 999999999 else a
end

-- done: the message after a successful transaction (%s = amount booked)
local DEPOSIT_CASH: Action = { text = "CASH TO ACCOUNT", done = "Deposited %s.", amounts = AMOUNTS_CASH, accent = "cash", run = function(who, a)
    return deposit(who, WALLET, amountOf(a)) end }
local WITHDRAW_CASH: Action = { text = "ACCOUNT TO CASH", done = "Withdrew %s.", amounts = AMOUNTS_CASH, accent = "cash", run = function(who, a)
    return withdraw(who, WALLET, amountOf(a), walletRoom()) end }
local FROM_BUCKME: Action = { text = "BUCKME TO ACCOUNT", done = "Moved %s from BuckMe.", amounts = AMOUNTS_BUCKME, accent = "buckme", run = function(who, a)
    return fromBuckMe(who, amountOf(a)) end }
local TO_BUCKME: Action = { text = "ACCOUNT TO BUCKME", done = "Moved %s to BuckMe.", amounts = AMOUNTS_BUCKME, accent = "buckme", showsLimit = true, showsRoom = true, run = function(who, a)
    return Grow.toBuckMe(who, amountOf(a), buckmeRoom()) end }
local SEND: Action = { text = "SEND", done = "Sent %s.", amounts = AMOUNTS_SEND,
    label = function(who) return "SEND TO " .. string.upper(NAMES[otherOf(who) or ""] or "?") end,
    doneFor = function(who) return "Sent %s to " .. (NAMES[otherOf(who) or ""] or "?") .. "." end,
    -- Only once the other character has been played in this save (so not while the
    -- story hasn't introduced them yet, for example Lucia in prison at the start)
    only = function(who)
        local to = otherOf(who)
        return to ~= nil and accounts[to] ~= nil
    end,
    run = function(who, a)
        local to = otherOf(who)
        if to == nil then return "Not available for this character.", 0 end
        return transfer(who, to, amountOf(a))
    end }
local HISTORY: Action = { text = "HISTORY", done = "", amounts = {}, isHistory = true,
    run = function(_who, _a) return nil, 0 end }

-- QUICK: one press, everything that fits (BuckMe keeps $1, the pocket holds WALLET_CAP,
-- BuckMe stops at its limit). The list stays open, the result shows on the panel.
local DEPOSIT_ALL_CASH: Action = { text = "DEPOSIT ALL CASH", done = "Deposited %s.", amounts = {}, instant = true, accent = "cash",
    short = "All cash", preview = function(_who) return balance(WALLET) or 0 end,
    run = function(who, _a) return deposit(who, WALLET, amountOf(ALL)) end }
local DEPOSIT_ALL_BUCKME: Action = { text = "DEPOSIT ALL BUCKME", done = "Moved %s from BuckMe.", amounts = {}, instant = true, accent = "buckme",
    short = "All BuckMe", preview = function(_who) return (balance(BANK) or 1) - 1 end,
    run = function(who, _a) return fromBuckMe(who, amountOf(ALL)) end }
local FILL_POCKET: Action = { text = "FILL POCKET", done = "Withdrew %s.", amounts = {}, instant = true, accent = "cash",
    short = "Fill pocket", preview = function(who) return math.min(accounts[who] or 0, walletRoom()) end,
    run = function(who, _a) return withdraw(who, WALLET, amountOf(ALL), walletRoom()) end }
local FILL_BUCKME: Action = { text = "FILL BUCKME", done = "Moved %s to BuckMe.", amounts = {}, instant = true, accent = "buckme",
    short = "Fill BuckMe", preview = function(who)
        if (balance(BANK) or 0) <= 0 then return 0 end
        return math.min(accounts[who] or 0, buckmeRoom())
    end,
    showsLimit = true, showsRoom = true,
    run = function(who, _a) return Grow.toBuckMe(who, amountOf(ALL), buckmeRoom()) end }

-- Everything in the pocket goes to the account, except the amount picked.
local KEEP_IN_POCKET: Action = { text = "KEEP IN POCKET", done = "Deposited %s.", amounts = { 500, 1000, 2500, 5000, 10000 }, accent = "cash",
    rowLabel = function(a) return "KEEP " .. money(a) end,
    run = function(who, a)
        local have = balance(WALLET)
        if have == nil then return MSG_UNREADABLE, 0 end
        if have <= a then return "You have " .. money(have) .. " in your pocket. Nothing to deposit.", 0 end
        local why, moved = deposit(who, WALLET, have - a)
        if why then return why, moved end
        return nil, moved, "Deposited " .. money(moved) .. ". " .. money(have - moved) .. " stays in your pocket."
    end }

-- BUCKME LIMIT: pick the story's limit for this save, or AUTOMATIC.
local AUTO = -2
local TIER_ROWS = { BUCKME_TIERS[1], BUCKME_TIERS[2], BUCKME_TIERS[3], BUCKME_TIERS[4], AUTO }
local function pickLimit(limit: number): (string?, number, ...string)
    local old = chosenLimit
    chosenLimit = if limit == AUTO then nil else limit
    if not save() then
        chosenLimit = old
        return MSG_SAVE, 0
    end
    vise.log("[leonida] BuckMe limit picked: " .. (if chosenLimit then money(chosenLimit) else "automatic"))
    if chosenLimit == nil then
        return nil, 0, "BuckMe limit: automatic (" .. money(buckmeLimit()) .. " now)."
    end
    return nil, 0, "BuckMe limit set to " .. money(chosenLimit) .. "."
end
local BUCKME_LIMIT_PICK: Action = {
    text = "BUCKME LIMIT", done = "", amounts = TIER_ROWS, showsLimit = true,
    rowLabel = function(a)
        if a == AUTO then return "AUTOMATIC" end
        return money(a) .. " - CHAPTER " .. tostring(table.find(BUCKME_TIERS, a) or "?")
    end,
    -- not needed when the game itself says how much fits (VISE 0.9.1)
    only = function(_who) return BUCKME_LIMIT <= 0 and gameBankRoom() == nil end,
    run = function(_who, a) return pickLimit(a) end,
}

-- The first list: a few headings, each opening its own short list (then BACK).
type Group = { text: string, accent: string?, items: { Action }, info: ((who: string) -> { string })? }
local GROUPS: { Group } = {
    { text = "QUICK", items = { DEPOSIT_ALL_CASH, DEPOSIT_ALL_BUCKME, KEEP_IN_POCKET, FILL_POCKET, FILL_BUCKME } },
    { text = "CASH AND BUCKME", items = { DEPOSIT_CASH, WITHDRAW_CASH, FROM_BUCKME, TO_BUCKME } },
    { text = "ACCOUNT", items = { SEND, HISTORY, BUCKME_LIMIT_PICK } },
}

-- $50K, $1.5M: for the rows of the charities
function Grow.short(v: number): string
    local k, unit = v / 1000, "K"
    if v >= 1000000 then k, unit = v / 1000000, "M" end
    return "$" .. (string.format("%.1f", k):gsub("%.0$", "")) .. unit
end

-- LOAN and DONATE: each asks before anything happens.
do
    local function loanInfo(who: string): { string }
        local l = Grow.loan(who)
        if l == nil then
            return { "You can borrow: " .. money(Grow.loanLimit(who)), string.format("Fee %d%%, paid back in", Grow.FEE * 100),
                tostring(Grow.DAYS) .. " days" }
        end
        local t = { "Loan left: " .. money(l.left), "Every day: " .. money(math.min(l.part, l.left)) }
        if l.due > 0 then table.insert(t, "Overdue: " .. money(l.due)) end
        return t
    end
    local function donorInfo(who: string): { string }
        local d = Grow.donor(who)
        local t = wrapLines(d.title)
        table.insert(t, "Donated: " .. money(d.total))
        table.insert(t, "Interest: " .. Grow.percent(d.rate) .. " a day")
        return t
    end
    Grow.BORROW = { text = "BORROW", done = "", amounts = {}, accent = "buckme", empty = Grow.LOAN_NONE, info = loanInfo,
        only = function(who) return Grow.loan(who) == nil end,
        amountsFor = function(who) return Grow.loanRows(who) end,
        ask = function(_who, a)
            return { string.format("Borrow %s? You pay back %s: %s every day at 23:30, %d times.", money(a),
                money(Grow.loanPart(a) * Grow.DAYS), money(Grow.loanPart(a)), Grow.DAYS) }
        end,
        yes = function(a) return "YES, BORROW " .. money(a) end,
        run = function(who, a) return Grow.borrow(who, a) end } :: Action
    Grow.PAY_ONE = { text = "PAY ONE INSTALLMENT", done = "", amounts = {}, accent = "buckme", direct = true, info = loanInfo,
        only = function(who) return Grow.loan(who) ~= nil end,
        ask = function(who, _a)
            local l = Grow.loan(who)
            return { "Pay one installment now, " .. money(if l then math.min(l.part, l.left) else 0) .. "?" }
        end,
        yes = function(_a) return "YES, PAY" end,
        run = function(who, _a) return Grow.repay(who, false) end } :: Action
    Grow.PAY_OFF = { text = "PAY OFF THE LOAN", done = "", amounts = {}, accent = "buckme", direct = true, info = loanInfo,
        only = function(who) return Grow.loan(who) ~= nil end,
        ask = function(who, _a)
            local l = Grow.loan(who)
            return { "Pay off the whole loan now, " .. money(if l then l.left else 0) .. "?" }
        end,
        yes = function(_a) return "YES, PAY IT OFF" end,
        run = function(who, _a) return Grow.repay(who, true) end } :: Action
    -- One list for each size of charity; a row's "amount" is the charity's number
    Grow.GIVE = {}
    for _, list in Grow.LISTS do
        local ids: { number } = {}
        for id = list[2], list[3] do table.insert(ids, id) end
        table.insert(Grow.GIVE, { text = string.upper(list[1]), done = "", amounts = ids, info = donorInfo,
            rowLabel = function(id) return Grow.short(Grow.charity(id).price) .. " " .. Grow.charity(id).name end,
            ask = function(_who, id)
                local c = Grow.charity(id)
                return { c.about .. " Donate " .. money(c.price) .. " to " .. c.name .. "?" }
            end,
            yes = function(id) return "YES, DONATE " .. money(Grow.charity(id).price) end,
            run = function(who, id) return Grow.donate(who, id) end } :: Action)
    end
    -- START FRESH: for a new story that still shows the accounts of the one before it
    local fresh: Action = { text = "START FRESH", done = "", amounts = {}, direct = true,
        ask = function(_who, _a)
            return { "Start fresh? This empties the bank in this save, for Jason and Lucia: balances, history, loans, donations and messages.",
                "Really sure? The money in both accounts is gone for good." }
        end,
        yes = function(_a) return "YES, EMPTY EVERYTHING" end,
        run = function(who, _a) return Grow.startFresh(who) end }
    table.insert(GROUPS[3].items, fresh)
    table.insert(GROUPS, 3, { text = "LOAN", accent = "buckme", info = loanInfo, items = { Grow.BORROW, Grow.PAY_ONE, Grow.PAY_OFF } })
    table.insert(GROUPS, 4, { text = "DONATE", info = donorInfo, items = Grow.GIVE })
end

-- The headings and actions shown to this character, in menu order (empty headings left out).
local function groupsFor(who: string): { Group }
    local list: { Group } = {}
    for _, g in GROUPS do
        local items: { Action } = {}
        for _, a in g.items do
            if a.only == nil or a.only(who) then table.insert(items, a) end
        end
        if #items > 0 then table.insert(list, { text = g.text, accent = g.accent, items = items, info = g.info }) end
    end
    return list
end

-- The open menu. group == nil: the headings; group but no action: that heading's list;
-- action: its amount list (or history).
local menu: {
    who: string, groups: { Group }, group: Group?, action: Action?, notice: string?, isError: boolean, noticeUntil: number, locked: boolean,
    pendingRow: number?, drawAt: number, -- switching: opens on this row at this time
    ped: string?, -- the character's ped when the menu opened
    nextCheck: number, -- next check that it is still the same character, alive and free
    amounts: { number }, -- the amounts in the list on screen
    sure: { action: Action, amount: number, asks: { string }, at: number }?, -- a question is open
    backs: number, -- B presses during the switch pause, done before the next list opens
}? = nil

------------------------------------------------------------------ row texts
-- Each distinct text gets one VISE text key, used from then on. A key's words never
-- change, so the list menu can't show a borrowed label's old words.
local textKeys: { [string]: number } = {}
local textKeysOff = not USE_TEXT_KEYS

local function rowText(words: string): any
    if textKeysOff then return words end
    local known = textKeys[words]
    if known then return known end
    local ok, hash, why = pcall(vise.gameui.text_key, words)
    if ok and type(hash) == "number" and hash ~= 0 then
        textKeys[words] = hash
        return hash
    end
    textKeysOff = true
    vise.log("[leonida] no text key, using plain strings: " .. tostring(if ok then why else hash))
    return words
end

------------------------------------------------------------------ controls
-- While the bank is open (switching lists included) and shortly after it closes, the
-- character's controls are off, so A doesn't make you climb the counter. The list comes
-- from VISE's ui_kit (ui_kit_game.luau, MIT); the menu's own buttons aren't in it.
local BLOCK: { number } = {
    0x4CF871D0, 0x0F39B3D4, 0x972F8D1E, 0xE8342FF2, 0x580C4473, 0xF1301666, 0xAC4BD4F1,
    0xD9D0E1C0, -- jump
    0x8FFC75D6, -- sprint
    0xCEFD9220, 0x07CE1E61, 0xF84FA74F, 0xB2F377E8, 0xE30CD707, 0xDE794E3E, 0xDB096B85,
    0x06052D11, -- dive
    0x7DCA9C75, 0xB73BCA77, 0xF19BE385, 0x9469BE68, 0xCEE12B50, 0xD0842EDF, 0xF78D7337,
    0x7F8D09B8, 0x9959A6F0, 0xF8982F00, 0xF63A17F9, 0x26A18F47, 0x09A92B8B,
    0xF6BB7378, 0x424BD2D2, -- interact
    0xFEFAB9B4, 0x63A0D258, 0x65D24C98, 0x22E0F7E7, 0x9785CE13, 0x889A626F,
    0x4D8FB4C1, 0xFDA83190, -- move
}
local BLOCK_AFTER_CLOSE = 0.5 -- seconds the controls stay off after the menu closes
local blockUntil = 0

local function blockControls()
    for _, h in BLOCK do
        pcall(N.call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, h, false)
    end
end

------------------------------------------------------------------ panel
-- Top right, under the game's money display: title and big balance, with the result
-- below (errors in pink). Doesn't take controls; drawn only while the menu is open.
local panel: any = nil

local function hidePanel()
    if panel then pcall(panel.remove, panel) end
    panel = nil
end

-- The kit's info box with a sunset behind it, as the phone app and the icon. Same place, same
-- sizes, same calls (set, remove); without what it needs from the kit, the kit's own box.
local function sunsetPanel(fields: any): any
    if type(UI.hud) ~= "function" or type(UI.anchor) ~= "function" then return UI.panel(fields) end
    local D, H = UI.draw, UI.look.hud
    local self: any = { lines = {} }
    function self.set(s: any, more: any)
        for k, v in more do s[k] = v end
    end
    self:set(fields)
    local hud = UI.hud(function(_dt: number)
        if UI.busy() then return end
        local top = math.floor(H.pad * 0.73 + 0.5)
        local body = top + H.title_cap + math.floor(H.pad * 0.53 + 0.5)
        local w = H.panel_w
        local h = if #self.lines == 0 then top * 2 + H.title_cap else body - 2 + H.line_step * #self.lines
        local x, y = UI.anchor("top_right", w, h, H.margin)
        y += H.panel_below -- under the game's money
        local STRIPS = 28
        for i = 0, STRIPS - 1 do
            local k = i / (STRIPS - 1)
            local from = math.floor(h * i / STRIPS + 0.5)
            D.rect(x, y + from, w, math.floor(h * (i + 1) / STRIPS + 0.5) - from,
                { 140 - 88 * k, 58 - 34 * k, 78 + 8 * k, 0.92 })
        end
        D.rect(x, y, 6, h, self.accent or ACCENT)
        local cap = D.cap_size(H.title_cap, "condensed")
        UI.text(string.upper(tostring(self.title or "")), x + H.pad, y + top,
            { size = cap, face = "condensed", capline = true, tracking = 0.8 })
        if self.value ~= nil then
            UI.text(tostring(self.value), x + w - (H.pad - 4), y + top,
                { size = cap, face = "condensed", capline = true, align = "right" })
        end
        for i, line in self.lines do
            local text, color = line, nil
            if type(line) == "table" then text, color = line[1], line[2] end
            UI.text(tostring(text), x + H.pad, y + body + (i - 1) * H.line_step,
                { size = D.cap_size(H.line_cap, "plain"), capline = true, color = color, max_width = w - H.pad * 2 })
        end
    end)
    function self.remove(_s: any) hud:remove() end
    return self
end

local function refreshPanel()
    local m = menu
    if m == nil then return hidePanel() end
    if UI == nil then
        if m.notice then pcall(vise.subtitle.show, m.notice, NOTICE_SECONDS * 1000) end
        return
    end
    local lines: { any } = {}
    if m.sure then
        for _, part in wrapLines(m.sure.asks[m.sure.at]) do table.insert(lines, part) end
    elseif m.notice then
        for _, part in wrapLines(m.notice) do
            table.insert(lines, if m.isError then { part, { 255, 186, 214, 1 } } else part)
        end
    end
    -- In the TO BUCKME list: the BuckMe limit in use, so players see why it stops where
    -- it does. In automatic mode also how the limit rises.
    if m.action and m.action.isHistory then
        table.insert(lines, { "Last transactions, newest first.", UI.look.colors.footer })
    end
    -- In QUICK: what each row would move right now
    if m.group and m.action == nil and m.group.items[1] and m.group.items[1].instant then
        for _, a in m.group.items do
            local preview = a.preview
            if preview then
                local amount = math.max(0, preview(m.who))
                table.insert(lines, { (a.short or a.text) .. ": " .. money(amount), UI.look.colors.footer })
            end
        end
    end
    if m.action and m.action.showsLimit then
        if m.action.showsRoom then
            table.insert(lines, "Room left: " .. money(math.max(0, buckmeRoom())))
        end
        if gameBankRoom() ~= nil then
            table.insert(lines, { "(the game's own BuckMe limit)", UI.look.colors.footer })
        else
            local how = if BUCKME_LIMIT > 0 then "set in the file"
                elseif chosenLimit then "picked by you" else "automatic"
            table.insert(lines, { "BuckMe limit: " .. money(buckmeLimit()), UI.look.colors.footer })
            table.insert(lines, { "(" .. how .. ")", UI.look.colors.footer })
        end
    end
    local info = if m.sure then nil elseif m.action then m.action.info elseif m.group then m.group.info else nil
    if info then
        for _, line in info(m.who) do table.insert(lines, { line, UI.look.colors.footer }) end
    end
    local name = NAMES[m.who]
    local kind = (m.sure and m.sure.action.accent) or (m.action and m.action.accent) or (m.group and m.group.accent)
    local fields = {
        title = if name then name .. "'s Account" else "Leonida Account",
        value = money(accounts[m.who] or 0),
        lines = lines,
        -- the HUD's own colours: cash green, BuckMe purple
        accent = if kind == "cash" then ACCENT_CASH elseif kind == "buckme" then ACCENT_BUCKME else ACCENT,
    }
    if panel then
        panel:set(fields)
        return
    end
    local ok, p = pcall(sunsetPanel, fields)
    if ok then
        panel = p
    else
        vise.log("[leonida] panel failed: " .. tostring(p))
        UI = nil -- subtitles from now on
    end
end

local function notify(text: string?, isError: boolean?)
    local m = menu
    if m == nil then return end
    m.notice = text
    m.isError = isError == true
    m.noticeUntil = if text then vise.time.clock() + NOTICE_SECONDS else 0
    refreshPanel()
end

debitDone = function(who: string, text: string, isError: boolean)
    local m = menu
    if m and m.who == who and not m.locked then
        notify(text, isError)
    elseif Phone.shown then
        Phone.say(text, isError)
    elseif isError then
        pendingNotice = text
    end
end

-- Opens the list. An amount list stays open after a pick (it doesn't close and reopen).
local function draw(highlight: number?)
    local m = menu
    if m == nil then return end
    local rows: { any } = {}
    local stay = false
    if m.locked then
        table.insert(rows, rowText("CLOSE"))
    elseif m.sure then
        table.insert(rows, rowText("NO, GO BACK")) -- first, so a double press does nothing
        table.insert(rows, rowText(if m.sure.action.yes then m.sure.action.yes(m.sure.amount) else "YES"))
    elseif m.action and m.action.isHistory then
        -- BACK first, then the last 10 transactions greyed (A on them does nothing)
        table.insert(rows, rowText("BACK"))
        local past = historyLines(m.who, HISTORY_ROWS)
        if #past == 0 then table.insert(rows, { text = rowText("No transactions yet"), enabled = false }) end
        for _, line in past do table.insert(rows, { text = rowText(line), enabled = false }) end
    elseif m.group == nil then
        for _, g in m.groups do table.insert(rows, rowText(g.text)) end
        table.insert(rows, rowText("CLOSE"))
    elseif m.action == nil then
        -- stays open, so a QUICK action can be pressed again; others switch lists
        for _, a in m.group.items do table.insert(rows, rowText(if a.label then a.label(m.who) else a.text)) end
        table.insert(rows, rowText("BACK"))
        stay = true
    else
        local label = m.action.rowLabel
        m.amounts = if m.action.amountsFor then m.action.amountsFor(m.who) else m.action.amounts
        for _, a in m.amounts do
            table.insert(rows, rowText(if label then label(a) elseif a == ALL then "ALL" else money(a)))
        end
        stay = true
    end
    local ok, why = ListMenu.open(rows, { highlight = math.clamp(highlight or 1, 1, #rows), stay_open = stay })
    if not ok then
        vise.log("[leonida] menu failed to open: " .. tostring(why))
        menu = nil
        hidePanel()
    end
end

local function startMenu()
    local who = whoAmI()
    if who == nil then return end
    local why = blocked()
    -- When locked, the reason stays on the panel until the menu closes
    menu = {
        who = who, groups = groupsFor(who), group = nil, action = nil, notice = why, isError = why ~= nil, noticeUntil = 0, locked = why ~= nil,
        pendingRow = nil, drawAt = 0, backs = 0, amounts = {}, sure = nil, ped = me(), nextCheck = 0,
    }
    refreshPanel()
    draw(1)
end

local function closeMenu()
    ListMenu.close()
    menu = nil
    hidePanel()
end

-- B during the pause between two lists: no list is open to see it, so the mod
-- watches the button itself, and each press goes one step back before the next
-- list opens (quick B presses leave the bank quickly).
local CANCEL_BUTTON = vise.joaat("INPUT_GAME_MENU_CANCEL")
local cancelWasDown = false
local function cancelDown(): boolean
    local ok, down = pcall(N.call, "PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, CANCEL_BUTTON)
    return ok and down == true
end
local function cancelPressed(): boolean
    local down = cancelDown()
    local pressed = down and not cancelWasDown
    cancelWasDown = down
    return pressed
end

-- The row a question came from: the amount, or the action itself.
function Grow.rowOf(m: any): number
    if m.sure == nil then return 1 end
    return (if m.action then table.find(m.amounts, m.sure.amount) else table.find(m.group.items, m.sure.action)) or 1
end

-- Switches lists: the old one closes, the new one opens after a short pause.
local function switchTo(group: Group?, action: Action?, row: number, delay: number?)
    local m = menu
    if m == nil then return end
    ListMenu.close()
    m.group = group
    m.action = action
    refreshPanel()
    m.pendingRow = row
    m.drawAt = vise.time.clock() + (delay or MENU_SWITCH_DELAY)
    cancelWasDown = cancelDown() -- a B still held from the last list is no new press
end

-- One step back while no list is open: amounts -> the heading's list -> the
-- headings -> closed. False when the bank closed.
local function stepBack(m: any): boolean
    if m.sure then
        m.pendingRow = Grow.rowOf(m)
        m.sure = nil
    elseif m.action and m.group then
        m.pendingRow = table.find(m.group.items, m.action) or 1
        m.action = nil
    elseif m.group then
        m.pendingRow = table.find(m.groups, m.group) or 1
        m.group = nil
    else
        closeMenu()
        return false
    end
    return true
end


-- Runs one transaction and shows its result (or why not) on the panel.
local function runAction(m: any, action: Action, amount: number)
    local why = blocked()
    local moved, message = 0, nil
    if why == nil then why, moved, message = action.run(m.who, amount) end
    if why then
        notify(why, true)
    elseif message then
        notify(message)
    else
        notify(string.format(if action.doneFor then action.doneFor(m.who) else action.done, money(moved)))
    end
end

-- Opens the question of an action: the list becomes NO / YES, the panel shows the question.
local function askFirst(m: any, action: Action, amount: number)
    local ask = action.ask
    if ask == nil then return end
    notify(nil)
    m.sure = { action = action, amount = amount, asks = ask(m.who, amount), at = 1 }
    switchTo(m.group, m.action, 1)
end
-- The answer. YES on the last question does it; afterwards the list from before opens again
-- (a loan taken or paid off changes which rows there are).
local function answered(m: any, event: string, row: number?)
    local sure = m.sure
    local back = Grow.rowOf(m)
    if event == "picked" and row == 2 then
        if sure.at < #sure.asks then
            sure.at += 1
            return switchTo(m.group, m.action, 1)
        end
        m.sure = nil
        runAction(m, sure.action, sure.amount)
        m.groups = groupsFor(m.who)
        local group: Group? = nil
        for _, g in m.groups do if g.text == m.group.text then group = g end end
        local action = m.action
        if group == nil or (action and (table.find(group.items, action) == nil or action.amountsFor)) then
            action, back = nil, 1
        end
        return switchTo(group, action, back)
    end
    m.sure = nil
    switchTo(m.group, m.action, back, if event == "back" then MENU_BACK_DELAY else nil)
end

-- The bank closes when the character changes (Jason <-> Lucia), dies or is being arrested
-- while it is open: the open menu belongs to one character's account and pocket.
local arrestCheck = true -- false once the game refuses the arrest check
local function characterGone(m: any): string?
    local ped = me()
    if ped == nil or ped ~= m.ped then return "character changed" end
    if call("ENTITY::IS_ENTITY_DEAD", "h->b", ped) == true then return "character died" end
    if arrestCheck then
        local ok, arrested = pcall(N.call, "PLAYER::IS_PLAYER_BEING_ARRESTED", "h,b->b", ped, true)
        if not ok then
            arrestCheck = false
        elseif arrested == true then
            return "being arrested"
        end
    end
    return nil
end

local function menuTick()
    local event, row = ListMenu.update()
    local m = menu
    if m == nil then return end
    local now = vise.time.clock()
    if now >= m.nextCheck then
        m.nextCheck = now + 0.2
        local gone = characterGone(m)
        if not gone and m.at and N.handle_valid(m.at) and call("ENTITY::IS_ENTITY_DEAD", "h->b", m.at) == true then
            gone = "the teller died"
        end
        if gone then
            vise.log("[leonida] bank closed: " .. gone)
            closeMenu()
            return
        end
    end
    -- When a message expires, its line leaves the panel
    if m.notice and not m.locked and vise.time.clock() >= m.noticeUntil then
        notify(nil)
    end
    -- Pause over: open the new list
    if m.pendingRow then
        if cancelPressed() then m.backs += 1 end
        if vise.time.clock() >= m.drawAt then
            while m.backs > 0 do
                m.backs -= 1
                if not stepBack(m) then return end
            end
            local nextRow = m.pendingRow
            m.pendingRow = nil
            refreshPanel()
            draw(nextRow)
        end
        return
    end
    if event == nil or event == "blocked" then return end
    if m.locked then closeMenu() return end
    if m.sure then return answered(m, event, row) end
    local group = m.group
    if group == nil then
        -- the headings: A opens one, CLOSE or B closes the bank
        if event == "back" or (event == "picked" and row == #m.groups + 1) then
            closeMenu()
        elseif event == "picked" and row and m.groups[row] then
            notify(nil)
            switchTo(m.groups[row], nil, 1)
        end
    elseif m.action == nil then
        -- a heading's list: BACK or B goes back to the headings
        local backRow = table.find(m.groups, group) or 1
        local action = if event == "picked" and row then group.items[row] else nil
        if action == nil then
            notify(nil)
            switchTo(nil, nil, backRow, if event == "back" then MENU_BACK_DELAY else nil)
        elseif action.instant then
            -- QUICK: done right away, the list stays open
            runAction(m, action, ALL)
            refreshPanel()
        elseif action.direct then
            askFirst(m, action, ALL)
        elseif action.amountsFor and #action.amountsFor(m.who) == 0 then
            notify(action.empty or "Nothing to pick here.", true)
            switchTo(group, nil, row or 1)
        else
            notify(nil)
            switchTo(group, action, 1)
        end
    else
        local action = m.action
        local backRow = table.find(group.items, action) or 1
        if action.isHistory then
            -- BACK (row 1) or B: back to the heading's list. Greyed rows report "blocked" (ignored above).
            switchTo(group, nil, backRow, if event == "back" then MENU_BACK_DELAY else nil)
        elseif event == "picked" and row and m.amounts[row] and action.ask then
            askFirst(m, action, m.amounts[row])
        elseif event == "picked" and row and m.amounts[row] then
            -- The list stays open; the result shows on the panel, the balance on its right
            runAction(m, action, m.amounts[row])
        else -- B / back: the list closed, go back to the heading's list
            notify(nil)
            switchTo(group, nil, backRow, MENU_BACK_DELAY)
        end
    end
end

------------------------------------------------------------------ missions and cutscenes
-- During a mission or a cutscene the mod stays out of the way: no [F] prompt on tellers,
-- no new notices (they wait), and a notice on screen goes away. Checked twice a second.
local quiet = false
local function updateQuiet()
    quiet = call("VISE::_IS_MISSION_ACTIVE", "->b") ~= false
        or call("ANIMSCENE::_IS_CUTSCENE_PLAYING", "->b") == true
end

------------------------------------------------------------------ teller and prompt
local nextScan = 0
local nextLearn = 0
local teller: string? = nil   -- the teller the prompt is on
local promptId: number? = nil

local function distance(h: string, x: number, y: number, z: number): number
    local ex, ey, ez = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, false)
    if type(ex) ~= "number" then return math.huge end
    return math.sqrt((ex - x) ^ 2 + (ey - y) ^ 2 + (ez - z) ^ 2)
end

local nearbyOut = buffer.create(8)
local function nearbyPeds(ped: string): { string }
    local list = {}
    buffer.fill(nearbyOut, 0, 0, 8)
    local ok = pcall(N.call, "PED::GET_PED_NEARBY_PEDS", "h,buf->", ped, nearbyOut)
    if not ok then return list end
    local lo, hi = buffer.readu32(nearbyOut, 0), buffer.readu32(nearbyOut, 4)
    if lo == 0 and hi == 0 then return list end
    local address = string.format("0x%08X%08X", hi, lo)
    local header = vise.memory.read(address, 40)
    if not header then return list end
    local count = buffer.readu32(header, 8)
    if count == 0 or count > 64 or buffer.readu32(header, 16) ~= 16 then return list end
    local records = vise.memory.read(address, 40 + count * 16)
    if not records then return list end
    for i = 1, count do
        local h = buffer.readstring(records, 40 + (i - 1) * 16, 16)
        if N.handle_valid(h) then table.insert(list, h) end
    end
    return list
end

-- The nearest teller and how far away. A dead one serves nobody.
local function nearestTeller(ped: string, x: number, y: number, z: number): (string?, number)
    local best, bestDist = nil, math.huge
    for _, h in nearbyPeds(ped) do
        local model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)
        if model and tellerKey[tostring(model)] and call("ENTITY::IS_ENTITY_DEAD", "h->b", h) ~= true then
            local d = distance(h, x, y, z)
            if d < bestDist then best, bestDist = h, d end
        end
    end
    return best, bestDist
end

local function dropPrompt()
    if promptId then Prompt.remove(promptId) end
    promptId, teller = nil, nil
end

local function scan()
    if quiet then return dropPrompt() end
    local ped = me()
    if ped == nil then return dropPrompt() end
    local inCar = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    if type(inCar) == "string" and N.handle_valid(inCar) then return dropPrompt() end
    local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, false)
    if type(x) ~= "number" then return dropPrompt() end
    local h, d = nearestTeller(ped, x, y, z)
    if h == nil or d > TELLER_RANGE then return dropPrompt() end
    -- Same teller and the prompt is still there: leave it
    if h == teller and promptId and Prompt.exists(promptId) then return end
    dropPrompt()
    local id, why = Prompt.on(h, "BANK ACCOUNT", 0, 0, PROMPT_HEIGHT)
    if id == nil then
        vise.log("[leonida] prompt not created: " .. tostring(why))
        return
    end
    promptId, teller = id, h
end

-- Troubleshooting: write the people nearby to the log.
local function diagnose()
    local ped = me()
    if ped == nil then return end
    local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, false)
    vise.log(string.format("[leonida] SCAN player %.1f %.1f %.1f, prompt %s", x or 0, y or 0, z or 0,
        if promptId then "yes" else "no"))
    local peds = nearbyPeds(ped)
    vise.log("[leonida] SCAN people nearby: " .. tostring(#peds))
    for i, h in peds do
        if i > 10 then break end -- VISE writes at most 16 log lines per frame
        local model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)
        vise.log(string.format("[leonida] SCAN ped %s %.1f m%s", tostring(model), distance(h, x, y, z),
            if model and tellerKey[tostring(model)] then " TELLER" else ""))
    end
end

------------------------------------------------------------------ hints
-- Small notices at the top right, one at a time:
-- each waits for the one before it to go, none replaces another. They take no controls.
-- Without the UI kit: subtitles.
local hintPanel: any = nil
local hintUntil = 0
-- Its own small box: the icon, three gold stripes, the text. NOTICE_SIZE sets how big it is.
local INTRO = "Open the bank app on your phone, or walk up to any bank teller."
local function noticeBox(body: string): any
    if type(UI.hud) ~= "function" then return UI.panel({ title = "Leonida Account", lines = wrapLines(body) }) end
    local D = UI.draw
    local lines = wrapLines(body, 40)
    local icon, stripes = D.picture("leonida_account/phone.png"), D.picture("leonida_account/stripes.png")
    local hud = UI.hud(function(_dt: number)
        if UI.busy() then return end
        local k = math.clamp(NOTICE_SIZE, 0.5, 1.5) / 0.75
        local w, h = 404 * k, (38 + 18 * math.max(2, #lines)) * k
        local x, y = D.width() - 56 - w, 120
        local STRIPS = 20
        for i = 0, STRIPS - 1 do
            local c = i / (STRIPS - 1)
            local from, to = math.floor(h * i / STRIPS + 0.5), math.floor(h * (i + 1) / STRIPS + 0.5)
            D.rect(x, y + from, w, to - from, { 140 - 88 * c, 58 - 34 * c, 78 + 8 * c, 0.92 })
        end
        D.rect(x, y, 4 * k, h, ACCENT)
        if stripes then D.image(stripes, x + w - 46 * k, y, 32 * k, 20 * k) end
        if icon then D.image(icon, x + 14 * k, y + (h - 48 * k) / 2, 48 * k, 48 * k) end
        UI.text("LEONIDA ACCOUNT", x + 72 * k, y + 11 * k,
            { size = D.cap_size(14 * k, "condensed"), face = "condensed", capline = true, tracking = 0.4 })
        for i, line in lines do
            UI.text(line, x + 72 * k, y + (34 + 18 * (i - 1)) * k,
                { size = 14.5 * k, capline = true, max_width = w - 82 * k })
        end
        if body == INTRO then
            UI.text("v" .. VERSION .. " by Wnonymoux", x + w - 6 * k, y + h - 11 * k,
                { size = 8.5 * k, align = "right", color = { 163, 146, 176, 1 } })
        end
    end)
    return { remove = function(_s: any) hud:remove() end }
end
local INTRO_SECONDS = 4
local hintQueue: { string } = {}
local function hideHint()
    if hintPanel then pcall(hintPanel.remove, hintPanel) end
    hintPanel = nil
end
local function showHint(body: string)
    if table.find(hintQueue, body) then return end -- already waiting
    if #hintQueue >= 3 then return end
    table.insert(hintQueue, body)
end
-- Every tick: the shown notice goes when its time is up (or the menu opens),
-- then the next one in line comes up (not while the menu is open).
local function hintTick(now: number)
    if hintPanel and (menu or quiet or now >= hintUntil) then hideHint() end
    if hintPanel or menu or quiet or #hintQueue == 0 or now < hintUntil then return end
    local body = table.remove(hintQueue, 1) :: string
    local seconds = if body == INTRO then INTRO_SECONDS else HINT_SECONDS
    hintUntil = now + seconds
    if UI then
        local ok, p = pcall(noticeBox, body)
        if ok then
            hintPanel = p
            return
        end
        vise.log("[leonida] notice not shown: " .. tostring(p))
    end
    pcall(vise.subtitle.show, body, seconds * 1000)
end

-- On every save load (and at the start of the game): the mod is here, and how to use it.
local INTRO_DELAY = 10
local loadedAt = 0
local introDone = true
Grow.noticeAt = 0 -- no phone notification before this

-- "Lucia sent you $500": the first time a character is played after money was sent to them.
-- The game's own phone notification (VISE 0.9.7 and newer), else one of the mod's notices.
local PHONE_SECONDS = 8
local function cstr(text: string): buffer
    local b = buffer.create(#text + 1)
    buffer.writestring(b, 0, text)
    return b
end
-- The mod's round bank icon: on the phone app's tile and as the sender's picture.
function Phone.icon(): string?
    if Phone.iconKey == nil then
        local ok, key = pcall(vise.gameui.picture_load, "leonida_account/phone.png", "leonida_phone")
        if ok and type(key) == "string" then Phone.iconKey = key end
    end
    return Phone.iconKey
end
-- VISE drops a phone notification while the phone is in the hand, and nobody sees one on a
-- black screen: they wait until a moment after that.
local clearSince: number? = nil
local function canNotify(now: number): boolean
    local api: any = if type(vise.gameui) == "table" then (vise.gameui :: any).phone else nil
    local ok, isOpen = false, nil
    if type(api) == "table" and type(api.is_open) == "function" then ok, isOpen = pcall(api.is_open) end
    if quiet or Phone.shown or (ok and isOpen == true) or call("CAMERA::IS_SCREEN_FADED_OUT", "->b") == true
        or call("CAMERA::IS_SCREEN_FADING_OUT", "->b") == true then
        clearSince = nil
        return false
    end
    if clearSince == nil then clearSince = now end
    return now >= (clearSince :: number) + 1
end
local function phoneNotice(body: string, from: string?, seconds: number?): boolean
    local ok, id = pcall(N.call, "VISE::_PHONE_NOTIFY", "u32,buf,buf,buf,u32,u64,u32->u32",
        0, cstr(from or "Leonida Account"), cstr(from or "Leonida Account"), cstr(body), 0, Phone.icon() or 0, (seconds or PHONE_SECONDS) * 1000)
    if ok and type(id) == "number" and id > 0 then
        vise.log("[leonida] phone notification " .. tostring(id) .. ": " .. body)
        -- The next one only when this one is gone: two at once could leave one stuck on the screen
        Grow.noticeAt = vise.time.clock() + (seconds or PHONE_SECONDS) + 2
        return true
    end
    vise.log("[leonida] phone notification not available, using a notice: " .. tostring(id))
    return false
end
local newsPlayer: string? = nil -- who is being played, and since when
local newsSince = 0
local function checkNews(now: number)
    if not ready then return end
    local who = whoAmI()
    if who ~= newsPlayer then newsPlayer, newsSince = who, now end
    if quiet or next(news) == nil or now < math.max(loadedAt, newsSince) + NEWS_DELAY then return end
    local amount = if who then news[who] else nil
    if who == nil or amount == nil then return end
    news[who] = nil
    if amount > 0 then Grow.message(who, "s." .. tostring(amount)) end
    saveOrRetry("money received notice")
    if amount <= 0 then return end
    local from = NAMES[otherOf(who) or ""] or "Someone"
    local body = from .. " sent you " .. money(amount) .. ". It is in your bank account."
    vise.log("[leonida] told " .. (NAMES[who] or who) .. ": " .. body)
    Grow.push(who, body)
    if not Phone.shown then Phone.dots[who] = true end -- red dot on the app until it is opened
end

-- Once, for a player who is new to the mod: it is here, and how to use it. Kept in the script's
-- own storage, so a new story doesn't bring it back: "waiting" until it was shown, then "shown".
-- A save that already has accounts belongs to somebody who knows the mod.
function Grow.isNew(payload: string?): boolean
    local ok, was = pcall(function() return vise.storage.get("intro") end)
    if ok and was == "waiting" then return true end
    if ok and was == "shown" then return false end
    local new = payload == nil or payload == ""
    pcall(function() vise.storage.set("intro", if new then "waiting" else "shown") end)
    return new
end
local function checkIntro(now: number)
    if introDone or not ready or now < loadedAt + INTRO_DELAY or now < Grow.noticeAt or not canNotify(now) then return end
    introDone = true
    pcall(function() vise.storage.set("intro", "shown") end)
    if not phoneNotice(INTRO, nil, INTRO_SECONDS) then showHint(INTRO) end
end

-- The daily summary, charities writing back, what was done with the account: one at a time,
-- not while the bank or the phone is open.
local function checkNotices(now: number)
    if now < Grow.noticeAt or not canNotify(now) then return end
    local from, body = Grow.nextNotice(now, whoAmI())
    if body == nil then return end
    Grow.noticeAt = now + 3
    if not phoneNotice(body, from) then
        showHint(if from == "Leonida Account" then body else (from or "") .. ": " .. body)
    end
end

-- Near a bank with no teller around (closed, or no counter inside): say to try another
-- one. On foot, or in a car that has (nearly) stopped. Again only after leaving and
-- coming back, and CLOSED_HINT_GAP seconds after the last one.
local closedNearSince: number? = nil
local closedArmed = true -- false after a notice (or an open branch) until the player leaves
local nextClosedHint = 0
-- Branches known to have no teller now (this session): the ones closed early in the story,
-- and any where the notice came up. Seeing a teller at one takes it off the list.
local noTeller: { [Bank]: boolean } = {}
local tellerSeen: { [Bank]: boolean } = {} -- branches where a teller was seen since the save load
local function resetNoTeller()
    table.clear(noTeller)
    table.clear(tellerSeen)
    for _, b in BANKS do
        if b.closedEarly then noTeller[b] = true end
    end
end
resetNoTeller()

-- The waypoint on a branch with a teller (one at a time). It is the game's own map waypoint
-- (the one you set on the pause map), so it shows a GPS route like yours does.
local route: { bank: Bank, untilAt: number, asked: boolean }? = nil
-- true while the waypoint is still the one we set (you haven't moved it).
local function waypointIsOurs(b: Bank): boolean
    if call("MAP::IS_WAYPOINT_ACTIVE", "->b") ~= true then return false end
    local wx, wy = call("MAP::_GET_WAYPOINT_COORDS", "->v3")
    if type(wx) ~= "number" or type(wy) ~= "number" then return false end
    return math.sqrt((wx - b.x) ^ 2 + (wy - b.y) ^ 2) < 5
end
local function stopRoute(): boolean -- true: our waypoint was there and is taken off
    local r = route
    if r == nil then return false end
    route = nil
    if not waypointIsOurs(r.bank) then return false end
    pcall(N.call, "MAP::SET_WAYPOINT_OFF", "->")
    return true
end
-- asked: picked in the phone app, so it may replace your own waypoint, and it stays longer.
local function startRoute(b: Bank, now: number, asked: boolean?): boolean
    -- otherwise your own waypoint stays, and so does one picked in the phone app
    if not asked and route and route.asked and waypointIsOurs(route.bank) then return false end
    if not stopRoute() and not asked and call("MAP::IS_WAYPOINT_ACTIVE", "->b") ~= false then return false end
    -- three separate numbers and a flag (not a packed position), see VISE's notes on 1.0.2.1
    local ok, why = pcall(N.call, "HUD::_SET_NEW_WAYPOINT_AT_COORD", "f32,f32,f32,i32->", b.x, b.y, b.z, 0)
    if not ok then
        vise.log("[leonida] waypoint not set, notices only from now on: " .. tostring(why))
        GPS_TO_OPEN_BANK = false
        return false
    end
    route = { bank = b, untilAt = now + (if asked then 60 else GPS_MINUTES) * 60, asked = asked == true }
    return true
end
-- The nearest branch not known to be without a teller (not the one you are at).
local function nearestOpenBank(x: number, y: number, except: Bank): (Bank?, number)
    local best, bestDist = nil, math.huge
    for _, b in BANKS do
        if b ~= except and not noTeller[b] then
            local d = math.sqrt((b.x - x) ^ 2 + (b.y - y) ^ 2)
            if d < bestDist then best, bestDist = b, d end
        end
    end
    return best, bestDist
end
local function distanceText(m: number): string
    if m < 1000 then return tostring(math.floor(m / 10 + 0.5) * 10) .. " m" end
    return string.format("%.1f km", m / 1000)
end
-- Every scan: the waypoint goes once you are at that branch, or after GPS_MINUTES.
local function routeTick(now: number, x: number?, y: number?)
    local r = route
    if r == nil then return end
    if now >= r.untilAt then
        stopRoute()
        return
    end
    if x and y and math.sqrt((r.bank.x - x) ^ 2 + (r.bank.y - y) ^ 2) <= r.bank.range then
        vise.log("[leonida] waypoint done: at " .. r.bank.name .. ", " .. r.bank.area)
        stopRoute()
    end
end

local function checkClosedBranch(now: number)
    if not ready then return end
    local ped = me()
    if ped == nil then return end
    local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, false)
    if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then return end
    routeTick(now, x, y)
    local near: Bank? = nil
    for _, b in BANKS do
        local d = math.sqrt((b.x - x) ^ 2 + (b.y - y) ^ 2)
        if d <= b.range and (b.z == 0 or math.abs(b.z - z) < 4) then near = b end
    end
    if near == nil then
        closedNearSince, closedArmed = nil, true
        return
    end
    local car = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    if type(car) == "string" and N.handle_valid(car) then
        local speed = call("ENTITY::GET_ENTITY_SPEED", "h->f32", car)
        if type(speed) ~= "number" or speed > CLOSED_HINT_CAR_SPEED then
            closedNearSince = nil
            return
        end
    end
    if not closedArmed or now < nextClosedHint then return end
    closedNearSince = closedNearSince or now
    if now < (closedNearSince :: number) + CLOSED_HINT_DELAY then return end
    closedArmed = false
    -- A teller around means the branch is open: nothing to say.
    -- Measured from the door, so an open bank next door doesn't count.
    local door = near :: Bank
    local tellerNear, d = nearestTeller(ped, door.x, door.y, if door.z ~= 0 then door.z else z)
    if tellerNear ~= nil and d < TELLER_FROM_DOOR then
        tellerSeen[door] = true
        if noTeller[door] then
            noTeller[door] = nil
            vise.log("[leonida] teller seen at " .. door.name .. ", " .. door.area .. ": open now")
        end
        return
    end
    noTeller[door] = true
    if door.silent and not tellerSeen[door] then return end
    if call("VISE::_IS_MISSION_ACTIVE", "->b") ~= false then return end
    nextClosedHint = now + CLOSED_HINT_GAP
    local other, far = nearestOpenBank(x, y, door)
    local routed = false
    if other and GPS_TO_OPEN_BANK then routed = startRoute(other, now) end
    if other and routed then
        showHint("No bank teller here right now. Waypoint set to " .. other.name .. ", " .. other.area
            .. " (" .. distanceText(far) .. ").")
    elseif other then
        showHint("No bank teller here right now. Nearest branch: " .. other.name .. ", " .. other.area
            .. " (" .. distanceText(far) .. ").")
    else
        showHint("No bank teller here right now. Try another bank branch.")
    end
    vise.log(string.format("[leonida] no-teller notice at %s, %s (%.1f, %.1f)%s", door.name, door.area, x, y,
        if other then (if routed then ", waypoint to " else ", nearest ") .. other.name .. ", " .. other.area else ""))
end

-- Bank signs on the map, through VISE's game UI library: a pin of its own for every bank.
-- Put again after each save load. If the library or the map support is missing, the
-- mod works on without them.
local GameUI: any = nil
local bankRow: number? = nil
local bankBlips: { number } = {}
local blipsWanted = false
-- By bank name: the picture in scripts\leonida_account, then the style once it is made
Grow.pins = {
    ["Fleeca"] = "pin_fleeca", ["Payline Loans"] = "pin_payline", ["Lombank"] = "pin_lombank",
    ["Leonida National Bank"] = "pin_national", ["Gibson Brothers Bank"] = "pin_gibson",
    ["Druthers State Bank"] = "pin_druthers",
}
Grow.pinStyles = {} :: { [string]: number }
local function removeBankBlips()
    if GameUI == nil then return end
    for _, id in bankBlips do pcall(GameUI.map.remove_blip, id) end
    table.clear(bankBlips)
end
-- The style of a bank's sign: its pin; without custom pictures, the game's own bank sign.
local function bankStyle(bankName: string): number?
    local file = Grow.pins[bankName] or "pin_national" -- a bank added to the list by hand
    if Grow.pinStyles[file] then return Grow.pinStyles[file] end
    local sok, sprite, swhy = pcall(GameUI.map.sprite, "leonida_" .. file,
        { image = "leonida_account/" .. file .. ".png", shape = "pin", fit = "cover", rim = 7, rim_color = 0xFFFFFF })
    local pinned = sok and type(sprite) == "number"
    if not pinned then
        vise.log("[leonida] " .. file .. " not made, bank sign instead: " .. tostring(if sok then swhy else sprite))
    end
    -- Parent "store" (as Vice Living's businesses): like the game's own shops, the signs show
    -- when you come near and stay out of the quick navigation. If the game doesn't take it,
    -- the default parent (safehouse).
    local look: any = { parent = 0xFF09764C, -- joaat("blip_style_store")
        sprite = if pinned then sprite else 0x8A7166BC, -- the game's bank sign
        sprite_color = if pinned then 0xFFFFFF else 0x1B1C1E, size = BANK_ICON_SIZE, category = bankRow }
    local ok, style, why = pcall(GameUI.map.style, "leonida_" .. file, look)
    if not ok or type(style) ~= "number" then
        vise.log("[leonida] store look not taken for " .. file .. ": " .. tostring(if ok then why else style))
        look.parent = nil
        ok, style, why = pcall(GameUI.map.style, "leonida_" .. file, look)
    end
    if not ok or type(style) ~= "number" then
        vise.log("[leonida] no map sign for " .. bankName .. " (style): " .. tostring(if ok then why else style))
        return nil
    end
    Grow.pinStyles[file] = style
    return style
end
local function placeBankBlips()
    blipsWanted = false
    if not SHOW_BANKS_ON_MAP then return end
    if GameUI == nil then
        local ok, lib = pcall(require, "game_ui")
        if not ok then
            vise.log("[leonida] no bank signs on the map (game_ui not loaded): " .. tostring(lib))
            SHOW_BANKS_ON_MAP = false
            return
        end
        GameUI = lib
    end
    removeBankBlips()
    -- Our own filter row on the pause map ("Leonida Banks", with a bank picture in colour).
    -- Without the picture, a plain row; without rows, plain signs.
    if bankRow == nil then
        local rok, row, rwhy = pcall(GameUI.map.row, "leonida_banks",
            { label = "Leonida Banks", image = "leonida_account/bank_row.png" })
        if not (rok and type(row) == "number") then
            vise.log("[leonida] map row picture not taken: " .. tostring(if rok then rwhy else row))
            rok, row, rwhy = pcall(GameUI.map.row, "leonida_banks", { label = "Leonida Banks" })
        end
        if rok and type(row) == "number" then
            bankRow = row
        else
            vise.log("[leonida] no map row for the bank signs: " .. tostring(if rok then rwhy else row))
        end
    end
    local placed = 0
    for _, b in BANKS do
        local style = bankStyle(b.name)
        if style == nil then continue end
        local ok, id, why = pcall(GameUI.map.blip, { x = b.x, y = b.y, z = b.z },
            { style = style, text = (SHORT_NAMES[b.name] or b.name) .. ", " .. (SHORT_AREAS[b.area] or b.area) })
        if ok and type(id) == "number" then
            table.insert(bankBlips, id)
            placed += 1
        else
            vise.log("[leonida] bank sign not placed: " .. tostring(if ok then why else id))
        end
    end
    vise.log("[leonida] bank signs on the map: " .. tostring(placed) .. " of " .. tostring(#BANKS)
        .. (if bankRow then " (row Leonida Banks)" else " (no own row)"))
end

------------------------------------------------------------------ link (Vice Living)
-- [vice-living-link 1] Leonida Account <-> other mods (Vice Living first), over vise.events.
-- By pictoe (Vice Living, pull request #1), with notices and log lines added.
-- Other mods (Vice Living 1.13 and newer, through its ViceLivingLink.asi) use the account of
-- the character being played, over VISE's event bus. Protocol 1 (by Vice Living), all
-- fields flat:
--   <- leonida_account.hello    { v = 1, from = "..." }                     answered with leonida_account.ready
--   <- leonida_account.request  { v = 1, id = N, op = "balance"|"take"|"add", amount = N, note = "...", from = "..." }
--   -> leonida_account.ready    { v = 1, who = "Jason", balance = N }
--   -> leonida_account.reply    { v = 1, id = N, ok = bool, who = "Jason", amount = N, balance = N, error = "..." }
-- "take" is all or nothing. Money in the game (cash, BuckMe) is moved by the other mod,
-- never here. Event handlers may not call natives or write the save, so requests wait in a
-- queue and are answered from the bank's own tick (linkTick).
-- (Vice Living's installer leaves this block as it is: it differs from the one it ships.)
local linkQueue: { any } = {}
do
    local ok, why = pcall(function()
        vise.events.on("leonida_account.hello", function(_p: any)
            if #linkQueue < 32 then table.insert(linkQueue, { hello = true }) end
        end)
        vise.events.on("leonida_account.limits", function(p: any) Grow.pocketSaid(p) end)
        vise.events.on("leonida_account.request", function(p: any)
            if type(p) == "table" and #linkQueue < 32 then table.insert(linkQueue, p) end
        end)
    end)
    if not ok then vise.log("[leonida] link to other mods unavailable: " .. tostring(why)) end
end

local function linkFrom(p: any): string
    local from = if type(p.from) == "string" and p.from ~= "" then p.from else "Vice Living"
    return from
end

local function linkTick()
    if #linkQueue == 0 then return end
    local q = linkQueue
    linkQueue = {}
    local who = if ready then whoAmI() else nil
    local name = if who then NAMES[who] else nil
    for _, p in q do
        local have = if who and name then accounts[who] or 0 else 0
        if p.hello then
            if name then vise.events.emit("leonida_account.ready", { v = 1, who = name, balance = have }) end
        else
            local id, op = tonumber(p.id) or 0, tostring(p.op or "")
            local amount = math.floor(tonumber(p.amount) or 0)
            local function answer(ok: boolean, err: string?)
                vise.events.emit("leonida_account.reply", { v = 1, id = id, ok = ok, who = name or "",
                    amount = if ok then amount else 0,
                    balance = if who and name then accounts[who] or 0 else 0, error = err or "" })
            end
            if who == nil or name == nil then
                answer(false, if ready then "This character has no account." else "The bank is unavailable right now.")
            elseif op == "balance" then
                amount = 0
                answer(true)
            elseif amount <= 0 then
                answer(false, "No amount.")
            elseif op == "take" then
                if have < amount then
                    answer(false, "Not enough in your account (" .. money(have) .. ").")
                else
                    accounts[who] = have - amount
                    if save() then
                        addHistory(who, "P", amount)
                        local note = if type(p.note) == "string" and p.note ~= "" then p.note else "a purchase"
                        vise.log(string.format("[leonida] link: %s paid %s to %s (%s), %s left", name, money(amount),
                            linkFrom(p), note, money(accounts[who] or 0)))
                        Grow.modName = linkFrom(p)
                        Grow.did(who, "mod", amount)
                        answer(true)
                    else
                        accounts[who] = have
                        answer(false, MSG_SAVE)
                    end
                end
            elseif op == "add" then
                -- the other mod has already let go of this money: kept even if the save fails now
                accounts[who] = have + amount
                addHistory(who, "I", amount) -- saves (and keeps trying)
                vise.log(string.format("[leonida] link: %s got %s from %s, %s now", name, money(amount), linkFrom(p),
                    money(accounts[who] or 0)))
                Grow.modName = linkFrom(p)
                Grow.did(who, "modin", amount)
                answer(true)
            else
                answer(false, "Unknown request.")
            end
        end
    end
end
-- [/vice-living-link]

------------------------------------------------------------------ phone app
-- The Leonida Account tile on the phone's home screen: balances, BuckMe transfers, sending to
-- the other character, the last transactions, messages, loans, donations, interest and a
-- waypoint to the nearest open bank. Cash only moves at a teller. The transfers are the same ones as at the teller. Drawn with
-- VISE's ui_kit into a picture of our own, which is put on the handset's screen while the app
-- is open and taken off when it closes. How to do that (render target, hand, controls to hold,
-- giving the screen back) follows Vice Living's phone script, a fork of phone-kit (MIT).
local function phoneApp() -- a function of its own: Luau allows 200 locals in one
    local W, H = 690, 1206      -- the handset's screen, pixels
    local FORMAT = 28
    local HAND_WAIT = 8         -- seconds the phone may take to reach the hand
    local WARM_DRAWS = 3        -- draws before our picture goes on the handset
    local SETTLE = 0.5          -- seconds our picture is kept after the game's screen is back
    local SETTLE_FRAMES = 10    -- ... and frames the game has drawn since (none while it is paused)
    local BLOCK_AFTER = 0.3     -- the closing press must not reach the phone
    local RETRY = 5             -- seconds between tries to add the tile
    -- the controls the phone's own screens react to
    local CONTROLS = {
        0x911CB09E, 0x0DC15ADD, 0x6319DB71, 0x4403F97F, 0xB1DA5574, 0x05CA7C52, 0xAD7FCC5B, 0x1AF81D9E,
        0xA65EBAB4, 0x65F9EC5B, 0x82A9B758, 0xDEB34313, 0x43DBF61F, 0x37933367, 0xC7B5340A, 0x308588E6,
        0x22A3B800, 0x156F7119, 0xD596CFB0, 0x771D6E13, 0x7C0162C0, 0x4CF871D0,
    }
    -- rep: held down, it goes on
    local BUTTONS: { [string]: any } = {
        up = { pad = "DPAD_UP", keys = { "UP" }, rep = true },
        down = { pad = "DPAD_DOWN", keys = { "DOWN" }, rep = true },
        left = { pad = "DPAD_LEFT", keys = { "LEFT" } },
        right = { pad = "DPAD_RIGHT", keys = { "RIGHT" } },
        pick = { pad = "A", keys = { "RETURN", "SPACE" } },
        back = { pad = "B", keys = { "CTRL", "BACKSPACE", "R" } }, -- Ctrl: the phone's own EXIT key
    }
    local onKeys = false        -- played with the keyboard: the last press decides
    local function nameOf(button: string): string
        if button == "pick" then return if onKeys then "Space" else "A" end
        return if onKeys then "Ctrl" else "B"
    end
    local REPEAT_DELAY, REPEAT_EVERY = 0.35, 0.09
    local SAY_SECONDS = 4
    -- The sunset of the mod's icon: BG is seen only without a sky picture, CARD and ROW_ON
    -- let the sky through
    local BG, CARD, ROW_ON = { 58, 26, 72, 1 }, { 26, 10, 40, 0.62 }, { 255, 210, 77, 0.24 }
    local WHITE, MUTED = { 255, 255, 255, 1 }, { 232, 212, 232, 1 }
    local GREEN, PURPLE, PINK = { 126, 240, 176, 1 }, { 214, 184, 255, 1 }, { 255, 186, 214, 1 }
    local GOLD = { 255, 210, 77, 1 }

    local api: any = if type(vise.gameui) == "table" then (vise.gameui :: any).phone else nil
    local usable = PHONE_APP and UI ~= nil and type(api) == "table" and type(api.app_add) == "function"
        and type(api.app_poll) == "function" and type(api.is_open) == "function"
    local tile: number? = nil
    local nextTry, saidWhy = 0, false
    local openedAt, blockFor = 0, 0
    local UNREAD_SECONDS = 6    -- how long the page that says so stays when the save can't be read
    local unreadSince: number? = nil
    local shownWho: string? = nil   -- whose transactions HISTORY lists
    local trail: { any } = {}       -- the open pages, home first: { id, row }
    local page: any = nil           -- what the page says, read again twice a second
    local nextRead = 0
    local said: any = nil           -- the last result: text, isError, untilAt
    local held: { [string]: any } = {} -- button -> when it repeats (math.huge: not)
    local dotOn, nextDot = false, 0
    local rt: any = {}              -- id, entity, original, attached, draws, settle

    local function log(text: string) vise.log("[leonida] phone app: " .. text) end
    local function alive(e: any): boolean return type(e) == "string" and N.handle_valid(e) end
    local function hold()
        for _, c in CONTROLS do pcall(N.call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, c, false) end
    end
    -- Held down now, on the controller or the keyboard
    local function isPressed(name: string): boolean
        local b = BUTTONS[name]
        local ok, down = pcall(vise.input.pad_is_down, b.pad)
        if ok and down == true then
            onKeys = false
            return true
        end
        for _, k in b.keys do
            local ok2, down2 = pcall(vise.input.is_down, k)
            if ok2 and down2 == true then
                onKeys = true
                return true
            end
        end
        return false
    end
    -- true once per press (and again while a direction is held)
    local function pressed(name: string, now: number): boolean
        local isDown = isPressed(name)
        local again = held[name]
        if not isDown then
            held[name] = nil
            return false
        elseif again == nil then
            held[name] = if BUTTONS[name].rep then now + REPEAT_DELAY else math.huge
            return true
        elseif now >= again then
            held[name] = now + REPEAT_EVERY
            return true
        end
        return false
    end
    -- The red dot on the tile: a new message, or money was sent to the character being
    -- played (VISE 0.9.8)
    local function dotTick(now: number)
        if now < nextDot or type(api.app_dot) ~= "function" then return end
        nextDot = now + 0.5
        local who = whoAmI()
        local want = Phone.dots[who or ""] == true or Grow.unread(who) > 0
        if want == dotOn then return end
        local ok, done = pcall(api.app_dot, tile, want)
        if ok and done == true then dotOn = want end
    end

    local function addTile(now: number)
        if now < nextTry then return end
        nextTry = now + RETRY
        local ok, id, why = pcall(api.app_add, "leonida_account", "Leonida Account", Phone.icon())
        if ok and type(id) == "number" then
            tile = id
            log("on the home screen")
        elseif not saidWhy then
            saidWhy = true
            log("tile not taken yet (" .. tostring(if ok then why else id) .. "), asking again")
        end
    end

    local function handset(): string?
        local ped = me()
        if ped == nil then return nil end
        local model = call("MOBILE::_GET_MOBILE_PHONE_MODEL_FOR_PED", "h->u32", ped)
        if type(model) ~= "number" or model == 0 then return nil end
        for _, hand in { "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_RIGHT_HAND", "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_LEFT_HAND" } do
            local e = call(hand, "h->h", ped)
            if alive(e) and call("ENTITY::GET_ENTITY_MODEL", "h->u32", e) == model then return e end
        end
        return nil
    end
    local function setScreen(e: string, id: number)
        return N.call("GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY", "h,i32,i32->i32", e, 0, id)
    end
    local function free()
        if rt.id then pcall(N.call, "GRAPHICS::_DEALLOCATE_RENDER_TARGET", "i32->", rt.id) end
        rt = {}
    end
    -- The game's own frame counter: stands still while the game is paused
    local function frames(): number?
        local ok, n = pcall(N.call, "MISC::GET_FRAME_COUNT", "->i32")
        return if ok and type(n) == "number" then n else nil
    end
    -- The game's own screen goes back on the handset first, our picture is let go a moment
    -- later (the game draws a frame or two behind, and still holds it while it is paused).
    -- Nothing waits on this.
    local function giveBack(now: number)
        if rt.id == nil then return end
        if rt.settle == nil then
            if rt.attached and alive(rt.entity) then pcall(setScreen, rt.entity, rt.original) end
            rt.attached = false
            rt.settle, rt.frame = now + SETTLE, frames()
        elseif now >= rt.settle then
            local n = frames()
            if n == nil or rt.frame == nil or math.abs(n - rt.frame) >= SETTLE_FRAMES then free() end
        end
    end

    function Phone.close(why: string)
        if not Phone.shown then return end
        Phone.shown = false
        page, said = nil, nil
        blockFor = vise.time.clock() + BLOCK_AFTER
        if type(api.overlay_set) == "function" then pcall(api.overlay_set, tile, false) end
        giveBack(vise.time.clock())
        log("closed (" .. why .. ")")
    end

    local function open(now: number)
        Phone.shown = true
        openedAt, nextRead, page, shownWho, said = now, 0, nil, nil, nil
        unreadSince = nil
        trail = { { id = "home", row = 1 } }
        rt.settle = nil -- opened again before the last picture was let go: use it again
        for name in BUTTONS do held[name] = math.huge end -- a button still down is no press here
        hideHint()
        Phone.dots[whoAmI() or ""] = nil
        if type(api.overlay_set) == "function" then pcall(api.overlay_set, tile, true, "Leonida Account") end
        log("opened")
    end

    -- A short line under the page: the result of a transfer, or why not
    function Phone.say(text: string, isError: boolean?)
        said = { text = text, isError = isError == true, untilAt = vise.time.clock() + SAY_SECONDS }
    end
    local function go(id: string, arg: any?)
        return function(_now: number)
            table.insert(trail, { id = id, row = 1, arg = arg })
            said = nil
        end
    end
    -- The teller's own transactions, with the teller's rules (not in missions, not while wanted)
    local function run(action: Action, amount: number)
        return function(_now: number)
            local who = whoAmI()
            local why = blocked(true)
            if why == nil and (who == nil or NAMES[who] == nil) then why = "Not available for this character." end
            local moved, message = 0, nil
            if why == nil then why, moved, message = action.run(who :: string, amount) end
            if why then
                Phone.say(why, true)
            else
                Phone.say(message or string.format(if action.doneFor then action.doneFor(who :: string) else action.done, money(moved)))
            end
        end
    end
    -- Loans and donations ask first, on a page of their own; "No" is picked at the start
    local function sure(action: Action, amount: number)
        return function(now: number)
            local who = whoAmI()
            local ask = action.ask
            if who == nil or ask == nil then return end
            go("sure", { title = action.text, asks = ask(who, amount), yes = function(at: number)
                table.remove(trail)
                run(action, amount)(at)
                if (trail[#trail].id == "borrow" and Grow.loan(who) ~= nil) then trail[#trail] = { id = "loan", row = 1 } end
                nextRead = 0
            end })(now)
        end
    end
    local INBOX_ROWS = 10
    local inboxFrom = 0
    local function openInbox(now: number)
        local who = whoAmI()
        inboxFrom = 0
        go("messages", { new = {} })(now)
        if who == nil then return end
        -- what was new stays marked until the page is left
        for _, m in Grow.inbox(who) do if m.new then trail[#trail].arg.new[m.text] = true end end
        Grow.markRead(who)
    end
    -- The faint drawings on the pages
    local art: { [string]: any } = {}
    local function picture(name: string): any
        if art[name] == nil then
            local ok, key = pcall(vise.gameui.picture_load, "leonida_account/" .. (if name:find("^arrow") or name == "smile" then "" else "bg_") .. name .. ".png", "leonida_bg_" .. name)
            art[name] = if ok and type(key) == "string" then { key = key, name = "leonida_bg_" .. name } else false
        end
        return art[name]
    end
    -- The sky behind every page: one picture for each hour of the game's clock, only the current
    -- one is kept. An old one is let go once the game has stopped drawing it.
    local sky: any, oldSkies = nil, {} :: { any }
    local function skyTick(now: number)
        for i = #oldSkies, 1, -1 do
            local o = oldSkies[i]
            if now >= o.at then
                o.at = now + 1
                o.tries += 1
                local ok, done = pcall(vise.gameui.picture_release, o.key)
                if (ok and done == true) or o.tries >= 30 then table.remove(oldSkies, i) end
            end
        end
    end
    local function skyFor(now: number)
        local hour = Grow.hour()
        if sky and (sky.hour == hour or now < sky.nextTry) then return end
        local name = string.format("sky_%02d", hour)
        for i, o in oldSkies do -- it was the one before and is still there
            if o.name == "leonida_" .. name then
                table.remove(oldSkies, i)
                if sky and sky.key then table.insert(oldSkies, { key = sky.key, name = sky.name, at = now + 2, tries = 0 }) end
                sky = { key = o.key, name = o.name, hour = hour, nextTry = 0 }
                return
            end
        end
        local ok, key = pcall(vise.gameui.picture_load, "leonida_account/" .. name .. ".png", "leonida_" .. name)
        if ok and type(key) == "string" then
            if sky and sky.key then table.insert(oldSkies, { key = sky.key, name = sky.name, at = now + 2, tries = 0 }) end
            sky = { key = key, name = "leonida_" .. name, hour = hour, nextTry = 0 }
        elseif sky then
            sky.nextTry = now + 10 -- the one before stays
        else
            sky = { hour = -1, nextTry = now + 10 }
        end
    end
    local ART_OF: { [string]: string } = { to = "buckme", from = "buckme", borrow = "loan", charities = "charity", message = "messages" }
    local ART_TOP, ART_H = 640, 440

    local function gps(b: Bank, d: number)
        return function(now: number)
            if d <= b.range then
                Phone.say("You are already there.")
            elseif route and route.bank == b and waypointIsOurs(b) then
                stopRoute()
                Phone.say("GPS off.")
            elseif startRoute(b, now, true) then
                Phone.say("GPS set to " .. b.name .. ", " .. b.area .. ".")
                vise.log("[leonida] phone app: waypoint set to " .. b.name .. ", " .. b.area)
            else
                Phone.say("Couldn't set the GPS.", true)
            end
        end
    end

    -- What the open page says. items, from the top: head (a heading), line (text, value),
    -- row (can be picked; more: opens another page).
    local function read(_now: number)
        local id, arg = trail[#trail].id, trail[#trail].arg
        local who = whoAmI()
        local p: any = { id = id, title = "Leonida Account", items = {}, picks = {} }
        page = p
        local function head(text: string) table.insert(p.items, { kind = "head", text = text }) end
        local function line(text: string, value: string, color: any?)
            table.insert(p.items, { kind = "line", text = text, value = value, color = color })
        end
        local function row(text: string, value: string?, pick: (number) -> (), more: boolean?, color: any?)
            local item = { kind = "row", text = text, value = value, pick = pick, more = more, color = color }
            table.insert(p.items, item)
            table.insert(p.picks, item)
        end
        local function text(words: string) table.insert(p.items, { kind = "text", text = words }) end
        local function bar(part: number, color: any) table.insert(p.items, { kind = "bar", part = math.clamp(part, 0, 1), color = color }) end
        if not ready then
            -- Grow.saveWhy: VISE has no story save to give on this port (or not yet)
            p.message = (if Grow.saveWhy then "VISE can't read story saves on this version of your PC port, so your accounts can't be shown."
                else "Your accounts couldn't be read from this save. Try loading it again.")
                .. " Nothing was changed. This app closes by itself."
            return
        end
        if who == nil or NAMES[who] == nil then p.message = "Not available for this character." return end
        local name = NAMES[who]
        local other = otherOf(who)
        if other and accounts[other] == nil then other = nil end -- not played in this save yet
        local function amounts(action: Action, color: any)
            for _, a in action.amounts do
                row(if a == ALL then "All" else money(a), nil, run(action, a), false, color)
            end
        end
        local function cash(bucket: number): string
            local have = balance(bucket)
            return if have then money(have) else "?"
        end

        if id == "home" then
            local donor = Grow.donor(who)
            p.card = { name = name .. "'s bank account", amount = money(accounts[who] or 0), sub = donor.title }
            head("MONEY")
            row("Balances", nil, go("balances"), true)
            row("BuckMe", nil, go("buckme"), true, PURPLE)
            if other then row("Send to " .. NAMES[other], nil, go("send"), true) end
            row("History", nil, go("history"), true)
            local new = Grow.unread(who)
            row("Messages", if new > 0 then tostring(new) .. " new" else nil, openInbox, true, if new > 0 then PINK else nil)
            head("GROW")
            local l = Grow.loan(who)
            row("Loan", if l then (if l.due > 0 then money(l.due) .. " overdue" else money(l.left) .. " left") else nil,
                go(if l then "loan" else "borrow"), true, PURPLE)
            row("Donations", string.format("Title %d of %d", donor.level, donor.titles), go("donations"), true, PINK)
            row("Interest", if INTEREST then "+" .. money(Grow.interest(who)) .. " at 23:30" else "Off", go("interest"), true, GREEN)
            head("NEAREST OPEN BANK")
            local b, d = nil, 0
            local ped = me()
            if ped then
                local x, y = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, false)
                if type(x) == "number" then b, d = nearestOpenBank(x, y, nil :: any) end
            end
            if b then
                row(b.name .. ", " .. b.area, distanceText(d), gps(b, d), false, PINK)
                p.note = if route and route.bank == b and waypointIsOurs(b) then "GPS is on. Press %s to turn it off." else "Press %s on the bank to set the GPS."
            else
                line("None known yet", "")
            end
        elseif id == "balances" then
            p.title = "Balances"
            head("BANK ACCOUNTS")
            line(name, money(accounts[who] or 0))
            if other then line(NAMES[other], money(accounts[other] or 0)) end
            head(string.upper(name) .. "'S POCKET")
            line("Cash", cash(WALLET), GREEN)
            head(string.upper(name) .. "'S BUCKME")
            line("BuckMe", cash(BANK), PURPLE)
            line("Room left", money(math.max(0, buckmeRoom())))
        elseif id == "buckme" then
            p.title = "BuckMe"
            head("BALANCE")
            line("Bank account", money(accounts[who] or 0))
            line("BuckMe", cash(BANK), PURPLE)
            line("Room left", money(math.max(0, buckmeRoom())))
            head("MOVE MONEY")
            row("Account to BuckMe", nil, go("to"), true)
            row("BuckMe to account", nil, go("from"), true)
        elseif id == "to" or id == "from" then
            p.title = if id == "to" then "Account to BuckMe" else "BuckMe to account"
            line("Bank account", money(accounts[who] or 0))
            line("BuckMe", cash(BANK), PURPLE)
            if id == "to" then line("Room left", money(math.max(0, buckmeRoom()))) end
            head("AMOUNT")
            amounts(if id == "to" then TO_BUCKME else FROM_BUCKME, PURPLE)
        elseif id == "send" then
            if other == nil then
                p.message = "Not available yet."
                return
            end
            p.title = "Send to " .. NAMES[other]
            line(name, money(accounts[who] or 0))
            line(NAMES[other], money(accounts[other] or 0))
            head("AMOUNT")
            amounts(SEND, PINK)
        elseif id == "sure" then
            p.title = "Are you sure?"
            for _, words in arg.asks do text(words) end
            row("No, go back", nil, function(_now: number) table.remove(trail) said = nil end)
            row("Yes", nil, arg.yes, false, GREEN)
        elseif id == "borrow" then
            p.title = "New loan"
            line("Bank account", money(accounts[who] or 0))
            line("You can borrow up to", money(Grow.loanLimit(who)), PURPLE)
            head("AMOUNT")
            local rows = Grow.loanRows(who)
            for _, a in rows do
                row(money(a), string.format("%d x %s", Grow.DAYS, money(Grow.loanPart(a))), sure(Grow.BORROW, a), false, PURPLE)
            end
            if #rows == 0 then text(Grow.LOAN_NONE) end
            head("TERMS")
            line("Fee", string.format("%d%%", Grow.FEE * 100))
            line("Installments", tostring(Grow.DAYS) .. ", daily at 23:30")
            line("Biggest loan", money(Grow.LOAN_MAX), MUTED)
            p.note = "More money in the account, bigger loans."
        elseif id == "loan" then
            local l = Grow.loan(who)
            p.title = "Loan"
            if l == nil then
                p.message = "No loan. You are free."
                return
            end
            local all = Grow.loanPart(l.amount) * Grow.DAYS
            p.card = { name = "Left to pay", amount = money(l.left), sub = "Borrowed " .. money(l.amount) }
            bar((all - l.left) / all, PURPLE)
            line("Every day at 23:30", money(math.min(l.part, l.left)), PURPLE)
            line("Payments left", tostring(math.ceil(l.left / l.part)))
            line("Bank account", money(accounts[who] or 0))
            if l.due > 0 then line("Overdue", money(l.due), PINK) end
            head("PAY EARLY")
            row("One installment", money(math.min(l.part, l.left)), sure(Grow.PAY_ONE, 1), false, PURPLE)
            row("All of it", money(l.left), sure(Grow.PAY_OFF, 1), false, PURPLE)
            p.note = if l.due > 0 then "No interest until the overdue part is paid." else "Paid from your bank account only."
        elseif id == "donations" then
            local d = Grow.donor(who)
            p.title = "Donations"
            p.card = { name = "Your title", amount = d.title, small = true, sub = string.format("Title %d of %d", d.level, d.titles) }
            head("GIVE")
            row("Choose a charity", "24 charities", go("charities", 1), true, PINK)
            head("NEXT TITLE")
            if d.nextAt then
                line(d.nextTitle, "", PINK)
                line("Still to give", money(d.nextAt - d.total), PINK)
                bar((d.total - d.from) / (d.nextAt - d.from), PINK)
                line("Rate now", Grow.percent(d.rate), GREEN)
                line("Rate then", Grow.percent(d.nextRate), GREEN)
            else
                line("None. You are at the top.", "")
                line("Rate now", Grow.percent(d.rate), GREEN)
            end
            head("DONATED IN TOTAL")
            line("All charities", money(d.total))
        elseif id == "charities" then
            p.title = "Choose a charity"
            line("Bank account", money(accounts[who] or 0))
            local list = Grow.LISTS[arg]
            head(string.upper(list[1]))
            for n = list[2], list[3] do
                local c = Grow.charity(n)
                row(c.name, Grow.short(c.price), sure(Grow.GIVE[arg], n), false, PINK)
            end
            if arg == 1 then
                head("MORE")
                row(Grow.LISTS[2][1], "$100K to $750K", go("charities", 2), true)
                row(Grow.LISTS[3][1], "$1M to $10M", go("charities", 3), true)
            end
        elseif id == "interest" then
            local d, e, l = Grow.donor(who), Grow.earned(who), Grow.loan(who)
            p.title = "Interest"
            head("YOUR RATE")
            if INTEREST then
                line("Every game day", Grow.percent(d.rate), GREEN)
                line("From your title", "+" .. Grow.percent(d.rate - Grow.donor("").rate), PINK)
                line("Above " .. Grow.short(Grow.FULL_UP_TO), Grow.percent(d.rate - Grow.ABOVE_CUT), MUTED)
                line("Next payout", "+" .. money(Grow.interest(who)), GREEN)
                line("Paid at", "23:30")
            else
                line("Switched off in the settings", "")
            end
            head("EARNED SO FAR")
            line("Last payout", "+" .. money(e.last), GREEN)
            line("In total", "+" .. money(e.total), GREEN)
            p.note = if l and l.due > 0 then "No interest while a loan payment is overdue." else "Donate to raise your rate."
        elseif id == "messages" then
            p.title = "Messages"
            local inbox = Grow.inbox(who)
            if #inbox == 0 then p.message = "No messages yet. Nobody needs your money." end
            if inboxFrom >= #inbox then inboxFrom = 0 end
            for i = inboxFrom + 1, math.min(#inbox, inboxFrom + INBOX_ROWS) do
                local m = inbox[i]
                local new = m.new or arg.new[m.text] == true
                row(m.short, if new then "New" else m.age, go("message", m), true, if new then PINK else nil)
            end
            if #inbox > INBOX_ROWS then
                p.turn = function() inboxFrom = if inboxFrom == 0 then INBOX_ROWS else 0 end
                p.turnText = if inboxFrom == 0 then "< >  Older" else "< >  Newer"
            end
        elseif id == "message" then
            p.title = "Message"
            head(string.upper(arg.from))
            text(arg.text)
            line(arg.age, "", MUTED)
        elseif id == "history" then
            if shownWho == nil or accounts[shownWho] == nil then shownWho = who end
            p.title = "History"
            head(string.upper(NAMES[shownWho :: string] or "") .. "'S LAST TRANSACTIONS")
            local past = historyLines(shownWho :: string, HISTORY_ROWS)
            if #past == 0 then line("No transactions yet", "") end
            for _, text in past do
                local what, amount = text:match("^(.-) ([+-]%$.*)$")
                line(what or text, amount or "", if amount and amount:sub(1, 1) == "+" then GREEN else PINK)
            end
            if other then
                p.turn = function() shownWho = if shownWho == who then other else who end
            end
        end
    end

    -- In ui_kit units: 1080 high, as wide as the handset's shape (about 618)
    local HEAD_H, LINE_H, ROW_H = 46, 46, 54
    local function drawPage()
        local D = UI.draw
        local w, h = D.width(), D.height()
        local left, right = 34, w - 34
        D.rect(0, 0, w, h, BG)
        if sky and sky.key then D.image(sky, 0, 0, w, h) end
        local p = page
        if p == nil then return end
        local back = picture(ART_OF[p.id] or p.id)
        if back then D.image(back, 0, ART_TOP, w, ART_H) end
        if p.id == "interest" and INTEREST then
            -- the chart's arrow, over the bars
            local k = Grow.waited()
            local a, b = picture("arrow_0"), picture("arrow_1")
            if a and k < 1 then D.image(a, 312 + 216 * k, 722, 216 * (1 - k), 148, nil, { k, 0, 1, 1 }) end
            if b and k > 0 then D.image(b, 312, 722, 216 * k, 148, nil, { 0, 0, k, 1 }) end
            local c = if k >= 1 then picture("smile") else nil
            if c then D.image(c, 353, 709, 60, 60) end
        end
        D.text(p.title, left, 60, { size = 42, face = "bold", color = WHITE, max_width = right - left })
        D.rect(left, 118, 28, 5, GREEN)
        D.rect(left + 32, 118, 28, 5, PURPLE)
        D.rect(left + 64, 118, 28, 5, PINK)
        local y = 142
        if p.message then D.text(p.message, left, y + 30, { size = 30, color = WHITE, wrap = right - left }) end
        if p.card then
            D.rect(left, y, right - left, if p.card.sub then 150 else 118, CARD)
            D.text(p.card.name, left + 22, y + 14, { size = 24, color = MUTED })
            D.text(p.card.amount, left + 22, y + 48, { size = if p.card.small then 36 else 50, face = "bold", color = WHITE, max_width = right - left - 44 })
            if p.card.sub then
                D.text(p.card.sub, left + 22, y + 110, { size = 24, color = GOLD, max_width = right - left - 44 })
                y += 32
            end
            y += 126
        end
        local picked = p.picks[math.clamp(trail[#trail].row, 1, math.max(1, #p.picks))]
        for _, item in p.items do
            if item.kind == "head" then
                D.text(item.text, left, y + 16, { size = 20, face = "bold", color = GOLD })
                y += HEAD_H
            elseif item.kind == "text" then
                local _w, used = D.text(item.text, left, y + 8, { size = 29, color = WHITE, wrap = right - left })
                y += (used or 40) + 26
            elseif item.kind == "bar" then
                D.rect(left, y + 8, right - left, 12, CARD)
                if item.part > 0 then D.rect(left, y + 8, (right - left) * item.part, 12, item.color) end
                y += 32
            elseif item.kind == "line" then
                local used = if item.value ~= "" then D.text(item.value, right, y + 6, { size = 27, align = "right", color = item.color or WHITE }) else 0
                D.text(item.text, left, y + 6, { size = 27, color = WHITE, max_width = right - left - used - 16 })
                y += LINE_H
            else
                local on = item == picked
                D.rect(left, y, right - left, ROW_H - 6, if on then ROW_ON else CARD)
                D.rect(left, y, if on then 8 else 4, ROW_H - 6, if on then GOLD else (item.color or MUTED))
                local stop = right - 14
                if item.more then
                    D.shape("chevron_right", stop - 16, y + 15, 18, 18, MUTED)
                    stop -= 30
                end
                if item.value then stop -= D.text(item.value, stop, y + 9, { size = 27, align = "right", color = if on then WHITE else MUTED }) + 16 end
                D.text(item.text, left + 22, y + 9, { size = 27, color = WHITE, max_width = stop - left - 22 })
                y += ROW_H
            end
        end
        if p.note and said == nil then D.text((p.note:gsub("%%s", nameOf("pick"))), left, y + 8, { size = 21, color = MUTED }) end
        if said then
            D.text(said.text, left, h - 138, { size = 25, color = if said.isError then PINK else GREEN, wrap = right - left })
        end
        local backText = nameOf("back") .. "  Back"
        D.text(if #p.picks > 0 then nameOf("pick") .. "  Select     " .. backText else backText, left, h - 56, { size = 22, color = MUTED })
        if p.id == "home" then
            D.text("v" .. VERSION .. " by Wnonymoux", left, h - 28, { size = 13, color = { 196, 182, 206, 0.8 } })
        end
        if p.turn then D.text(p.turnText or "< >  Switch", right, h - 56, { size = 22, color = MUTED, align = "right" }) end
    end

    local function render(now: number, dt: number)
        local e = handset()
        if e == nil then
            if not rt.attached and now - openedAt < HAND_WAIT then return end
            error("the phone is not in the hand")
        end
        if rt.id and rt.entity ~= e then
            if rt.attached and alive(rt.entity) then error("the phone changed") end
            free()
        end
        if rt.id == nil then
            local id = N.call("GRAPHICS::_ALLOCATE_RENDER_TARGET", "i32,i32,i32,b->i32", W, H, FORMAT, false)
            if type(id) ~= "number" or id <= 0 then error("no picture for the screen") end
            rt = { id = id, entity = e, draws = 0 }
        end
        if rt.draws >= WARM_DRAWS and not rt.attached then
            local own = N.call("HUD::_GET_ENTITY_RENDER_TARGET_ID", "h,i32->i32", e, 0)
            if type(own) ~= "number" or own <= 0 then error("the phone has no screen") end
            if own ~= rt.id then rt.original = own end
            if rt.original == nil then error("the phone has no screen of its own") end
            rt.attached = true
            setScreen(e, rt.id)
        end
        local D = UI.draw
        local normal = N.call("HUD::GET_DEFAULT_SCRIPT_RENDERTARGET_RENDER_ID", "->i32")
        D.begin_frame(dt)
        if D.backend() ~= "game" then
            D.end_frame()
            error("VISE can't draw with the game here")
        end
        local sw, sh = D.width(), D.height()
        D.set_screen(W, H)
        N.call("HUD::SET_TEXT_RENDER_ID", "i32->", rt.id)
        local ok, why = pcall(drawPage)
        N.call("HUD::SET_TEXT_RENDER_ID", "i32->", normal) -- always back to the game's screen
        D.set_screen(sw, sh)
        D.end_frame()
        if not ok then error(why) end
        rt.draws += 1
    end

    local function tick(now: number, dt: number)
        if tile == nil then addTile(now) return end
        local presses = api.app_poll(tile) -- always read, so an old press isn't kept
        dotTick(now)
        skyTick(now)
        if now < blockFor then hold() end
        local isOpen = api.is_open() == true
        if not Phone.shown then
            giveBack(now)
            if isOpen then -- on the phone's own screens: see which one is used, for the button names
                for name in BUTTONS do isPressed(name) end
            end
            if not (isOpen and type(presses) == "number" and presses > 0) then return end
            open(now)
        end
        if not isOpen then return Phone.close("phone put away") end
        hold()
        -- Without a save there is nothing to do here: never keep the phone's buttons for long,
        -- also where this app can't read the back button
        if ready then
            unreadSince = nil
        elseif unreadSince == nil then
            unreadSince = now
        elseif now - unreadSince >= UNREAD_SECONDS then
            return Phone.close("no story save: " .. tostring(Grow.saveWhy or "not_read"))
        end
        if said and now >= said.untilAt then said = nil end
        if pressed("back", now) then
            if #trail <= 1 then return Phone.close("back") end
            table.remove(trail)
            nextRead, said = 0, nil
        end
        local here = trail[#trail]
        if page and page.id == here.id then
            local n = #page.picks
            local up, down = pressed("up", now), pressed("down", now)
            if n > 0 then
                if up then here.row = (here.row - 2) % n + 1 end
                if down then here.row = here.row % n + 1 end
                here.row = math.clamp(here.row, 1, n)
            end
            local turn = pressed("left", now)
            turn = pressed("right", now) or turn
            if turn and page.turn then page.turn() nextRead = 0 end
            if pressed("pick", now) and n > 0 then
                page.picks[here.row].pick(now)
                nextRead = 0
            end
        end
        if now >= nextRead then
            nextRead = now + 0.5
            read(now)
            skyFor(now)
        end
        render(now, dt)
    end

    function Phone.tick(dt: number)
        if not usable or UI == nil then
            Phone.close("drawing is off")
            return
        end
        local now = vise.time.clock()
        local ok, why = pcall(tick, now, dt)
        if ok then return end
        if Phone.shown then
            Phone.close(tostring(why))
            showHint("The phone app closed: it couldn't use the phone's screen. Your accounts are fine.")
        elseif not saidWhy then
            saidWhy = true
            log(tostring(why))
        end
    end

    function Phone.unload(reason: string)
        if not usable then return end
        pcall(Phone.close, "unloading")
        if reason == "shutdown" then return end
        if rt.attached and alive(rt.entity) then pcall(setScreen, rt.entity, rt.original) end
        free()
        if tile then pcall(api.app_remove, tile) end
        if Phone.iconKey then pcall(vise.gameui.picture_release, Phone.iconKey) end
        for _, a in art do
            if a then pcall(vise.gameui.picture_release, a.key) end
        end
        if sky and sky.key then pcall(vise.gameui.picture_release, sky.key) end
        for _, o in oldSkies do pcall(vise.gameui.picture_release, o.key) end
    end
end
phoneApp()

------------------------------------------------------------------ main loop
vise.log("[leonida] Leonida Account " .. VERSION .. " loaded: BuckMe limit " .. (if BUCKME_LIMIT > 0 then money(BUCKME_LIMIT) else "automatic"))

-- When the script reloads or is removed, don't leave the menu on screen
if type(vise.on_unload) == "function" then
    pcall(vise.on_unload, function(reason: string)
        Phone.unload(reason)
        menu = nil
        hidePanel()
        hideHint()
        route = nil -- (no game calls while unloading)
        if GameUI then pcall(GameUI.close_all) end
    end)
end

vise.on_tick(function(_dt: number)
    local gen, payload, err = vise.gameui.save_get(SAVE_NAME)
    if type(gen) == "number" and gen ~= generation then
        generation = gen
        ready = err ~= "not_read"
        Grow.wasReady = false
        decode(payload)
        unsaved = false -- a newly loaded save replaces anything not saved yet
        loadedAt = vise.time.clock()
        closedNearSince, closedArmed, nextClosedHint = nil, true, 0
        resetNoTeller()
        stopRoute()
        table.clear(linkQueue) -- asked about the save before this one
        introDone = not (ready and Grow.isNew(payload))
        blipsWanted = ready
        table.clear(lateChecks)
        table.clear(watches)
        debit = nil -- the loaded save has the BuckMe and the account from before it
        debitNative = true -- a load puts BuckMe's books right again
        Grow.credit = nil
        Grow.creditNative = true
        if menu then closeMenu() end
        Phone.close("another save")
        table.clear(Phone.dots)
        promptId, teller = nil, nil -- loading a save removes the game's prompts
        vise.log("[leonida] save read (generation " .. tostring(gen) .. "): " .. (if ready then encode() else "unreadable"))
        -- With a fixed limit set, drop a limit learned earlier in automatic mode, so that
        -- going back to automatic (0) later doesn't start from an old value.
        if ready and BUCKME_LIMIT > 0 and learnedLimit ~= nil then
            local old = learnedLimit
            learnedLimit = nil
            if save() then
                vise.log("[leonida] old learned limit removed: " .. money(old))
            else
                learnedLimit = old
            end
        end
    elseif type(gen) ~= "number" then
        if ready then Grow.wasReady = true end
        ready = false
    elseif Grow.wasReady then -- readable again, and still the same save: go on with it
        ready = true
    end
    if ready then Grow.wasReady = false end
    Grow.saveWhy = if type(gen) == "number" then nil else tostring(payload)

    Grow.collect()
    menuTick()
    linkTick()
    checkLatePayments()
    debitTick(vise.time.clock())
    Grow.creditTick(vise.time.clock())
    if pendingNotice then
        local text = pendingNotice
        pendingNotice = nil
        if menu then
            notify(text, true)
            refreshPanel()
        elseif Phone.shown then
            Phone.say(text, true)
        else
            showHint(text)
        end
    end
    local clockNow = vise.time.clock()
    if unsaved and ready and clockNow >= nextSaveRetry then
        nextSaveRetry = clockNow + 1
        save()
    end
    if menu then blockUntil = clockNow + BLOCK_AFTER_CLOSE end
    if clockNow < blockUntil then blockControls() end
    Phone.tick(_dt)
    if not Phone.shown then hintTick(clockNow) end
    if GameUI then pcall(GameUI.update) end
    -- The panel is drawn only while the menu or a hint is up (ui_kit draws every frame)
    if UI and (panel or hintPanel) and not Phone.shown then
        local ok, why = pcall(UI.tick, _dt)
        if not ok then
            vise.log("[leonida] panel draw failed: " .. tostring(why))
            hidePanel()
            hideHint()
            UI = nil
        end
    end
    if menu then return end

    local now = vise.time.clock()
    if now >= nextScan then
        nextScan = now + 0.5
        Grow.checkPocket(now)
        updateQuiet()
        scan()
        checkIntro(now)
        checkNews(now)
        Grow.tick(now, quiet)
        checkNotices(now)
        checkClosedBranch(now)
        -- Bank signs: a few seconds after a save load, once the map is up
        if blipsWanted and now >= loadedAt + 3 then placeBankBlips() end
    end
    -- Check the BuckMe limit now and then (to learn it after an ATM deposit and such)
    if now >= nextLearn then
        nextLearn = now + 10
        learnLimit(balance(BANK))
        noteCharacter()
    end

    if promptId and Prompt.pressed(promptId) then
        local at = teller
        startMenu()
        if menu then menu.at = at end -- whose counter it is
        return
    end

    if vise.input.is_down("CTRL") and vise.input.is_down("ALT") and vise.input.just_pressed("K") then
        diagnose()
    end
end)
