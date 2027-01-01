-- 1.0.2.1: GET_CURRENT_LANGUAGE returns the game's 32-bit locale key.
-- The engine hashes the lowercase locale tag and can fall back to its base tag.
local variants = {
    en = {"en", "en-us", "en-gb"},
    fr = {"fr", "fr-fr", "fr-ca"},
    de = {"de", "de-de"},
    it = {"it", "it-it"},
    ["es-ES"] = {"es", "es-es"},
    ["es-MX"] = {"es-mx", "es-419", "es-la", "es-us", "es-ar", "es-cl", "es-co"},
    ["pt-BR"] = {"pt", "pt-br"},
    ["pt-PT"] = {"pt-pt"},
    pl = {"pl", "pl-pl"},
    ru = {"ru", "ru-ru"},
    ko = {"ko", "ko-kr"},
    ja = {"ja", "ja-jp"},
    ["zh-CN"] = {"zh", "zh-cn", "zh-sg", "zh-hans"},
    ["zh-TW"] = {"zh-tw", "zh-hk", "zh-mo", "zh-hant"},
}

local function localeHash(tag)
    local hash = 0
    for i = 1, #tag do
        hash = bit32.band(hash + string.byte(tag, i), 0xFFFFFFFF)
        hash = bit32.band(hash + bit32.lshift(hash, 10), 0xFFFFFFFF)
        hash = bit32.bxor(hash, bit32.rshift(hash, 6))
    end
    hash = bit32.band(hash + bit32.lshift(hash, 3), 0xFFFFFFFF)
    hash = bit32.bxor(hash, bit32.rshift(hash, 11))
    return bit32.band(hash + bit32.lshift(hash, 15), 0xFFFFFFFF)
end

local byHash = {}
for tag, aliases in variants do
    for _, alias in aliases do byHash[localeHash(alias)] = tag end
end


-- The engine can report English before story mode has initialized.
local Locale = {}
local current = "en"
local nextCheck = 0
local messages: {[string]: string} = {}
local warned = false

function Locale.refresh(now: number): boolean
    if now < nextCheck then return false end
    nextCheck = now + 1
    local ok, key = pcall(vise.native.call, "LOCALIZATION::GET_CURRENT_LANGUAGE", "->u32")
    if not ok or type(key) ~= "number" then return false end
    local tag = byHash[bit32.band(key, 0xFFFFFFFF)] or "en"
    if tag == current then return false end
    local data = {}
    if tag ~= "en" then
        local loaded, catalog = pcall(require, "leonida_lang_" .. tag:gsub("-", "_"))
        if not loaded or type(catalog) ~= "table" then
            if not warned then vise.log("[leonida] missing catalog " .. tag .. ": " .. tostring(catalog)) end
            warned = true
            return false
        end
        data = catalog
    end
    messages, current, warned = data, tag, false
    vise.log(string.format("[leonida] game language 0x%08X -> %s", key, tag))
    return true
end

-- Request the whole alphabet together, before the first phone frame.
-- Otherwise each newly visited page can cause the supplemental atlas to repack.
function Locale.prepareGlyphs(draw)
    if not draw or type(draw.need_text) ~= "function" then return end
    local seen, chars = {}, {}
    for _, text in messages do
        for ch in text:gmatch("[\194-\244][\128-\191]+") do
            if not seen[ch] then
                seen[ch] = true
                table.insert(chars, ch)
            end
        end
    end
    table.sort(chars)
    if #chars > 0 then draw.need_text(table.concat(chars)) end
end

-- Numbered fields let translations move the amount or character name.
function Locale.text(english: string, ...: any): string
    local text = messages[english] or english
    if select("#", ...) == 0 then return text end
    local values = {...}
    return (text:gsub("{(%d+)}", function(index)
        return tostring(values[tonumber(index)])
    end))
end

return Locale
