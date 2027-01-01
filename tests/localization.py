"""Run from the checkout with Python 3 and luau on PATH. No game files required."""
import json
import re
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LIB = ROOT / "scripts/lib"
source = (ROOT / "scripts/leonida_account.luau").read_text(encoding="utf8")
locale = (LIB / "leonida_locale.luau").read_text(encoding="utf8")
catalogs = sorted(LIB.glob("leonida_lang_*.luau"))
assert len(catalogs) == 13
keys = set(re.findall(r'T\("([^"]+)"', source))
keys.update(re.findall(r'"([^"]*\{1\}[^"]*)"', source))
fixture = """
local calls = {}
local vise = {
    native = {call = function(name, sig)
        assert(name == "LOCALIZATION::GET_CURRENT_LANGUAGE" and sig == "->u32")
        return language
    end},
    log = function() end, joaat = function() return 0 end, mm3_64 = tostring, gameui = {},
    time = {clock = function() return 0 end},
    on_tick = function(cb) calls.tick = cb end,
}
local function require(name)
    if name == "leonida_locale" then return localeModule end
    if name == "ui_kit" then error("optional") end
    if name == catalogName then return catalog end
    return {}
end
"""
checks = """
local now = 3
vise.time.clock = function() return now end
local function switch(id)
    language = id
    calls.tick(0.016)
    now += 2
end
switch(0x08659ED8)
assert(T("Balances") == "Balances")
switch(initialLanguage)
assert(T("Balances") == (catalog.Balances or "Balances"))
assert(DEPOSIT_CASH.text == T("CASH TO ACCOUNT"))
assert(Grow.titleName(0) == T("Professional Cheapskate"))
assert(Grow.BORROW.empty == Grow.LOAN_NONE)
if catalogName == "leonida_lang_pt_BR" then
    assert(T("Balances") == "Saldo")
    switch(0x08659ED8)
    assert(Grow.titleName(0) == "Professional Cheapskate" and DEPOSIT_CASH.text == "CASH TO ACCOUNT")
    switch(0xBCC4F740)
    local requested = ""
    localeModule.prepareGlyphs({need_text = function(chars) requested = chars end})
    assert(requested:find("Ó") and requested:find("ç") and requested:find("ã"))
    assert(T("NEAREST OPEN BANK"):find("PRÓXIMO"))
    assert(T("Balances") == "Saldo")
end
local who = "0xFBF1DAE41545B75D"
accounts[who] = 1200
for _, code in {"i.5.12.1193.3","t.2","s.500","l.200.25","f","o.45.10","c.1"} do
    local _, _, text = Grow.testWords(who,code)
    assert(#text > 0 and not text:find("{%d+}"), text)
end
for _, kind in {"mod","modin","paid","loan","pocket","buckme","sent","gave","in"} do
    Grow.modName = "Test Exchange"
    Grow.did(who, kind, 47)
    local _, text = Grow.nextNotice(1000,who)
    assert(text and text:find("47") and not text:find("{%d+}"), kind)
    if kind == "mod" or kind == "modin" then assert(text:find("Test Exchange")) end
end
local blob = encode()
decode(blob)
assert(encode() == blob and accounts[who] == 1200, blob)
print(blob)
"""
def run(path, tag):
    catalog = path.read_text(encoding="utf8") if path else "return {}"
    if path:
        pairs = re.findall(r'^    \[(".*?")\] = (".*"),$', catalog, re.M)
        data = {json.loads(k): json.loads(v) for k,v in pairs}
        assert len(pairs) == len(data) and set(data) == keys, (tag, set(data)^keys)
        for key, value in data.items():
            assert value.strip() and not any(c in value for c in ["�","\0"])
            for pattern in [r"%[sd%]", r"\{\d+\}"]:
                expected, actual = re.findall(pattern, key), re.findall(pattern, value)
                if pattern.startswith("%"):
                    assert expected == actual, (tag, key, value)
                else:
                    assert sorted(expected) == sorted(actual), (tag, key, value)
            if "%" in key:
                assert "%" not in re.sub(r"%[sd%]", "", value)
            if "buckme" in key.lower():
                assert "BuckMe" in value, (tag,key,value)
    app = source.replace("    function Grow.inbox", "    Grow.testWords = words\n    function Grow.inbox")
    # Exercise the real tick up to the first call into story save storage.
    marker = "    local gen, payload, err = vise.gameui.save_get(SAVE_NAME)"
    assert marker in app
    app = app.replace(marker, "    if true then return end\n" + marker)
    prefix = "local localeModule, language\nlocal catalogName = 'leonida_lang_" + tag + "'\n"
    prefix += "local catalog = (function()\n"+catalog+"\nend)()\n"
    prefix += locale[locale.index("local function localeHash"):locale.index("local byHash")]
    prefix += "language = localeHash('" + tag.lower().replace("_","-") + "')\n"
    code = prefix + fixture + "localeModule = (function()\n"+locale+"\nend)()\n"
    code += 'local translate = localeModule.text\n'
    code += 'assert(translate("Balances") == "Balances")\n'
    code += 'localeModule.refresh(0)\n'
    code += 'assert(translate("Balances") == (catalog.Balances or "Balances"))\n'
    code += 'assert(translate("Missing {1}", "50%") == "Missing 50%")\n'
    code += 'local initialLanguage = language; language = 0x08659ED8; localeModule.refresh(2); assert(translate("Balances") == "Balances")\n'
    code += app + "\n" + checks
    with tempfile.TemporaryDirectory() as tmp:
        file = Path(tmp) / "check.luau"
        file.write_text(code, encoding="utf8")
        return subprocess.check_output(["luau", str(file)])

baseline = run(None, "en")
assert run(None, "unknown") == baseline
for path in catalogs:
    tag = path.stem.removeprefix("leonida_lang_")
    assert run(path, tag) == baseline, tag
    print("PASS", tag, len(keys))
