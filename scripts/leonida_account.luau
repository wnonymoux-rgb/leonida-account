--!strict
-- Leonida Account v0.2.0-beta (test build) - banking at the bank teller's counter.
-- Jason and Lucia each have their own account; balances live inside the story save.
-- Walk up to a bank teller and the game's own prompt shows: [F] BANK ACCOUNT.
-- Pressing it opens the game's list menu; a panel under your money (top right) shows
-- the balance and each transaction's result (VISE's ui_kit; it doesn't take controls).
-- Needs: scripts\lib\leonida_list_menu.luau (comes with this mod),
-- scripts\lib\prompt_helpers.luau and scripts\lib\ui_kit*.luau (come with VISE).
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
local WALLET_CAP = 20000     -- the game's pocket cash limit
local TELLER_RANGE = 2.6     -- metres to the teller (behind the counter)
-- Height of the [F] prompt on the teller (metres). Negative moves it down.
-- Too high: try -0.4; too low: try -0.1 (saving the file applies it in game).
local PROMPT_HEIGHT = -0.2
local NOTICE_SECONDS = 3     -- seconds a result or error stays on the panel
-- Pause (seconds) between closing one list and opening the next, so the game has
-- time to take the old list down. If menus ever look mixed up, try 0.4.
local MENU_SWITCH_DELAY = 0.25
-- Menu rows get their words through VISE text keys: each text has its own key whose
-- words never change, so the game can't show a previous list's words in a new list.
-- If rows ever look blank or wrong, set this to false to use plain strings instead.
local USE_TEXT_KEYS = true

------------------------------------------------------------------ constants
local ListMenu = require("leonida_list_menu")
local Prompt = require("prompt_helpers")
-- VISE's UI kit, for the panel. If it can't load, the mod still works and shows subtitles.
local UI: any = nil
do
    local ok, kit = pcall(require, "ui_kit")
    if ok then
        UI = kit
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
local lateChecks: { { bucket: number, expect: number, delta: number, at: number } } = {}

local function checkLatePayments()
    if #lateChecks == 0 then return end
    local now = vise.time.clock()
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
local function book(bucket: number, delta: number): (number, string?)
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
    if moved == delta then return moved, nil end
    -- VISE reported success: trust it. Cash into an empty ($0) pocket goes through the
    -- game's own payment and lands a moment later, so the balance read now is still old.
    if answer == before + delta then
        vise.log(string.format("[leonida] balance not changed yet, trusting VISE's answer (bucket %08X, asked %d, answer %s)",
            bucket, delta, tostring(answer)))
        table.insert(lateChecks, { bucket = bucket, expect = before + delta, delta = delta,
            at = vise.time.clock() + LATE_CHECK_SECONDS })
        return delta, nil
    end
    vise.log(string.format("[leonida] asked %d, really %d (bucket %08X, before %d, after %d, answer %s)",
        delta, moved, bucket, before, after, tostring(answer)))
    return moved, if moved == 0 then "refused" else nil
end

------------------------------------------------------------------ accounts (in the save)
local accounts: { [string]: number } = {}
local extra: { string } = {} -- save items this version doesn't know: written back unchanged
local learnedLimit: number? = nil -- BuckMe limit learned for this save ("L=" in the save)
local chosenLimit: number? = nil -- BuckMe limit picked at the teller for this save ("C=")
local generation = -1
local ready = false

local function encode(): string
    local parts = { "B2" }
    for who, amount in accounts do table.insert(parts, who .. "=" .. tostring(amount)) end
    if learnedLimit then table.insert(parts, "L=" .. tostring(learnedLimit)) end
    if chosenLimit then table.insert(parts, "C=" .. tostring(chosenLimit)) end
    for _, item in extra do table.insert(parts, item) end
    return table.concat(parts, ";")
end

local function decode(payload: string?)
    table.clear(accounts)
    table.clear(extra)
    learnedLimit = nil
    chosenLimit = nil
    if payload == nil then return end
    local tag = payload:sub(1, 2)
    if tag ~= "B1" and tag ~= "B2" then return end
    for item in payload:gmatch("[^;]+") do
        local who, amount = item:match("^(0x%x+)=(%d+)$")
        local limit = item:match("^L=(%d+)$")
        local chosen = item:match("^C=(%d+)$")
        if who then
            accounts[who] = tonumber(amount) or 0
        elseif limit then
            learnedLimit = tonumber(limit)
        elseif chosen then
            chosenLimit = tonumber(chosen)
        elseif item ~= "B1" and item ~= "B2" and item:sub(1, 1) ~= "@" then
            table.insert(extra, item) -- "@" items were old ATM data: dropped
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

------------------------------------------------------------------ rules
-- If something stands in the way, returns the text to show on the panel.
local function blocked(): string?
    if not ready then return "The bank is unavailable right now." end
    if call("VISE::_IS_MISSION_ACTIVE", "->b") ~= false then return "Not available during a mission." end
    local ped = me()
    if ped == nil then return "The bank is unavailable right now." end
    local wanted = call("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", ped)
    if type(wanted) == "number" and wanted > 0 then return "Not available while wanted." end
    if call("WEAPON::IS_PED_ARMED", "h,i32->b", ped, 6) == true then return "Put your weapon away." end
    return nil
end

------------------------------------------------------------------ transactions
-- All return (error text, amount booked); on success the error is nil. The amount can be
-- less than asked (pocket, limit or balance too small); the message shows the real amount.

local MSG_UNREADABLE = "Couldn't read your balance. Nothing moved."
local MSG_REFUSED = "The game didn't accept the transaction. Nothing moved."
local MSG_SAVE = "Couldn't write to your save. Nothing moved."

local function bookError(reason: string?): string
    return if reason == "unreadable" then MSG_UNREADABLE else MSG_REFUSED
end

-- From the game into the account: take it from the game first, then write the save;
-- if that fails, give the money back. BuckMe always keeps $1: the game deletes a BuckMe
-- that reaches $0 and VISE can't add to it again (an ATM deposit brings it back).
local function deposit(who: string, bucket: number, amount: number): (string?, number)
    local have = balance(bucket)
    if have == nil then return MSG_UNREADABLE, 0 end
    local usable = if bucket == BANK then have - 1 else have
    amount = math.min(amount, usable)
    if amount <= 0 then return (if bucket == WALLET then "You have no cash to deposit." else "Your BuckMe is empty."), 0 end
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
            return nil, taken - returned
        end
        accounts[who] = old
        return MSG_SAVE, 0
    end
    vise.log(string.format("[leonida] deposited %s, account %s", money(taken), money(accounts[who] or 0)))
    return nil, taken
end

-- From the account into the game: take it off the account and save first, then book it
-- in the game. If the game books less, only the part that didn't go through comes back.
local function withdraw(who: string, bucket: number, amount: number, room: number): (string?, number)
    local old = accounts[who] or 0
    if old <= 0 then return "Your account is empty.", 0 end
    if bucket == BANK and (balance(BANK) or 0) <= 0 then
        return "Your BuckMe is empty. Deposit at an ATM first.", 0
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
    local moved, reason = book(bucket, amount)
    local given = math.clamp(moved, 0, amount)
    if given < amount then
        -- The part that didn't reach the game goes back on the account. This save must not
        -- be lost (the save now holds the smaller balance), so it is retried until it works.
        accounts[who] = old - given
        saveOrRetry("withdraw short by " .. tostring(amount - given))
        if given == 0 then return bookError(reason), 0 end
    end
    vise.log(string.format("[leonida] withdrew %s, account %s", money(given), money(accounts[who] or 0)))
    return nil, given
end

-- Between Jason's and Lucia's accounts: only the save changes, nothing in the game.
local function transfer(from: string, to: string, amount: number): (string?, number)
    local oldFrom, oldTo = accounts[from] or 0, accounts[to] or 0
    if oldFrom <= 0 then return "Your account is empty.", 0 end
    amount = math.min(amount, oldFrom)
    accounts[from] = oldFrom - amount
    accounts[to] = oldTo + amount
    if not save() then
        accounts[from], accounts[to] = oldFrom, oldTo
        return MSG_SAVE, 0
    end
    vise.log(string.format("[leonida] sent %s to %s, account %s", money(amount), NAMES[to] or to, money(accounts[from] or 0)))
    return nil, amount
end

------------------------------------------------------------------ menu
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
    label: ((who: string) -> string)?, doneFor: ((who: string) -> string)?, only: ((who: string) -> boolean)?,
}

-- The other main character (Jason <-> Lucia), or nil for anyone else.
local function otherOf(who: string): string?
    if NAMES[who] == nil then return nil end
    for key in NAMES do
        if key ~= who then return key end
    end
    return nil
end

local function walletRoom(): number
    return WALLET_CAP - (balance(WALLET) or WALLET_CAP)
end
local function buckmeRoom(): number
    local bank = balance(BANK)
    learnLimit(bank)
    local limit = buckmeLimit()
    return limit - (bank or limit)
end
local function amountOf(a: number): number
    return if a == ALL then 999999999 else a
end

-- done: the message after a successful transaction (%s = amount booked)
local ACTIONS: { Action } = {
    { text = "DEPOSIT CASH", done = "Deposited %s.", amounts = AMOUNTS_CASH, run = function(who, a)
        return deposit(who, WALLET, amountOf(a)) end },
    { text = "WITHDRAW CASH", done = "Withdrew %s.", amounts = AMOUNTS_CASH, run = function(who, a)
        return withdraw(who, WALLET, amountOf(a), walletRoom()) end },
    { text = "FROM BUCKME", done = "Moved %s from BuckMe.", amounts = AMOUNTS_BUCKME, run = function(who, a)
        return deposit(who, BANK, amountOf(a)) end },
    { text = "TO BUCKME", done = "Moved %s to BuckMe.", amounts = AMOUNTS_BUCKME, showsLimit = true, run = function(who, a)
        return withdraw(who, BANK, amountOf(a), buckmeRoom()) end },
    { text = "SEND", done = "Sent %s.", amounts = AMOUNTS_SEND,
        label = function(who) return "SEND TO " .. string.upper(NAMES[otherOf(who) or ""] or "?") end,
        doneFor = function(who) return "Sent %s to " .. (NAMES[otherOf(who) or ""] or "?") .. "." end,
        only = function(who) return otherOf(who) ~= nil end,
        run = function(who, a)
            local to = otherOf(who)
            if to == nil then return "Not available for this character.", 0 end
            return transfer(who, to, amountOf(a))
        end },
}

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
table.insert(ACTIONS, {
    text = "BUCKME LIMIT", done = "", amounts = TIER_ROWS, showsLimit = true,
    rowLabel = function(a)
        if a == AUTO then return "AUTOMATIC" end
        return money(a) .. " - CHAPTER " .. tostring(table.find(BUCKME_TIERS, a) or "?")
    end,
    only = function(_who) return BUCKME_LIMIT <= 0 end,
    run = function(_who, a) return pickLimit(a) end,
})

-- The actions shown to this character, in menu order.
local function actionsFor(who: string): { Action }
    local list = {}
    for _, a in ACTIONS do
        if a.only == nil or a.only(who) then table.insert(list, a) end
    end
    return list
end

-- The open menu. action == nil: main menu; otherwise an amount list.
local menu: {
    who: string, actions: { Action }, action: Action?, notice: string?, isError: boolean, noticeUntil: number, locked: boolean,
    pendingRow: number?, drawAt: number, -- switching: opens on this row at this time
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

-- The panel cuts a line that is too wide ("..."), so longer texts go on more lines.
local PANEL_LINE_CHARS = 30
local function wrap(text: string): { string }
    local out: { string }, line: string = {}, ""
    for word in text:gmatch("%S+") do
        if #line == 0 then
            line = word
        elseif #line + 1 + #word <= PANEL_LINE_CHARS then
            line ..= " " .. word
        else
            table.insert(out, line)
            line = word
        end
    end
    if #line > 0 then table.insert(out, line) end
    return out
end

local function refreshPanel()
    local m = menu
    if m == nil then return hidePanel() end
    if UI == nil then
        if m.notice then pcall(vise.subtitle.show, m.notice, NOTICE_SECONDS * 1000) end
        return
    end
    local lines: { any } = {}
    if m.notice then
        for _, part in wrap(m.notice) do
            table.insert(lines, if m.isError then { part, UI.look.colors.pink } else part)
        end
    end
    -- In the TO BUCKME list: the BuckMe limit in use, so players see why it stops where
    -- it does. In automatic mode also how the limit rises.
    if m.action and m.action.showsLimit then
        local how = if BUCKME_LIMIT > 0 then "set in the file"
            elseif chosenLimit then "picked by you" else "automatic"
        table.insert(lines, { "BuckMe limit: " .. money(buckmeLimit()), UI.look.colors.footer })
        table.insert(lines, { "(" .. how .. ")", UI.look.colors.footer })
    end
    local name = NAMES[m.who]
    local fields = {
        title = if name then name .. "'s Account" else "Leonida Account",
        value = money(accounts[m.who] or 0),
        lines = lines,
    }
    if panel then
        panel:set(fields)
        return
    end
    local ok, p = pcall(UI.panel, fields)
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

-- Opens the list. An amount list stays open after a pick (it doesn't close and reopen).
local function draw(highlight: number?)
    local m = menu
    if m == nil then return end
    local rows: { any } = {}
    local stay = false
    if m.locked then
        table.insert(rows, rowText("CLOSE"))
    elseif m.action == nil then
        for _, a in m.actions do table.insert(rows, rowText(if a.label then a.label(m.who) else a.text)) end
        table.insert(rows, rowText("CLOSE"))
    else
        local label = m.action.rowLabel
        for _, a in m.action.amounts do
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
        who = who, actions = actionsFor(who), action = nil, notice = why, isError = why ~= nil, noticeUntil = 0, locked = why ~= nil,
        pendingRow = nil, drawAt = 0,
    }
    refreshPanel()
    draw(1)
end

-- Switches lists: the old one closes, the new one opens after a short pause.
local function switchTo(action: Action?, row: number)
    local m = menu
    if m == nil then return end
    ListMenu.close()
    m.action = action
    m.pendingRow = row
    m.drawAt = vise.time.clock() + MENU_SWITCH_DELAY
end

local function closeMenu()
    ListMenu.close()
    menu = nil
    hidePanel()
end

local function menuTick()
    local event, row = ListMenu.update()
    local m = menu
    if m == nil then return end
    -- When a message expires, its line leaves the panel
    if m.notice and not m.locked and vise.time.clock() >= m.noticeUntil then
        notify(nil)
    end
    -- Pause over: open the new list
    if m.pendingRow then
        if vise.time.clock() >= m.drawAt then
            local nextRow = m.pendingRow
            m.pendingRow = nil
            draw(nextRow)
        end
        return
    end
    if event == nil or event == "blocked" then return end
    if m.locked then closeMenu() return end
    if m.action == nil then
        if event == "back" or (event == "picked" and row == #m.actions + 1) then
            closeMenu()
        elseif event == "picked" and row and m.actions[row] then
            notify(nil)
            switchTo(m.actions[row], 1)
        end
    else
        local action = m.action
        if event == "picked" and row and action.amounts[row] then
            -- The list stays open; the result shows on the panel, the balance on its right
            local why = blocked()
            local moved, message = 0, nil
            if why == nil then why, moved, message = action.run(m.who, action.amounts[row]) end
            if why then
                notify(why, true)
            elseif message then
                notify(message)
            else
                notify(string.format(if action.doneFor then action.doneFor(m.who) else action.done, money(moved)))
            end
        else -- B / back: the list closed, go back to the main menu
            local index = table.find(m.actions, action) or 1
            notify(nil)
            switchTo(nil, index)
        end
    end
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

-- The nearest teller and how far away.
local function nearestTeller(ped: string, x: number, y: number, z: number): (string?, number)
    local best, bestDist = nil, math.huge
    for _, h in nearbyPeds(ped) do
        local model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)
        if model and tellerKey[tostring(model)] then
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

------------------------------------------------------------------ main loop
vise.log("[leonida] Leonida Account 0.2.0-beta loaded: BuckMe limit " .. (if BUCKME_LIMIT > 0 then money(BUCKME_LIMIT) else "automatic"))

-- When the script reloads or is removed, don't leave the menu on screen
if type(vise.on_unload) == "function" then
    pcall(vise.on_unload, function(_reason: string)
        menu = nil
        hidePanel()
    end)
end

vise.on_tick(function(_dt: number)
    local gen, payload, err = vise.gameui.save_get(SAVE_NAME)
    if type(gen) == "number" and gen ~= generation then
        generation = gen
        ready = err ~= "not_read"
        decode(payload)
        unsaved = false -- a newly loaded save replaces anything not saved yet
        table.clear(lateChecks)
        if menu then closeMenu() end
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
        ready = false
    end

    menuTick()
    checkLatePayments()
    local clockNow = vise.time.clock()
    if unsaved and ready and clockNow >= nextSaveRetry then
        nextSaveRetry = clockNow + 1
        save()
    end
    if menu then blockUntil = clockNow + BLOCK_AFTER_CLOSE end
    if clockNow < blockUntil then blockControls() end
    -- The panel is drawn only while the menu is open (ui_kit draws every frame)
    if UI and panel then
        local ok, why = pcall(UI.tick, _dt)
        if not ok then
            vise.log("[leonida] panel draw failed: " .. tostring(why))
            hidePanel()
            UI = nil
        end
    end
    if menu then return end

    local now = vise.time.clock()
    if now >= nextScan then
        nextScan = now + 0.5
        scan()
    end
    -- Check the BuckMe limit now and then (to learn it after an ATM deposit and such)
    if now >= nextLearn then
        nextLearn = now + 10
        learnLimit(balance(BANK))
    end

    if promptId and Prompt.pressed(promptId) then
        startMenu()
        return
    end

    if vise.input.is_down("CTRL") and vise.input.is_down("ALT") and vise.input.just_pressed("K") then
        diagnose()
    end
end)
