// Loads the real LeonidaBuckMeLimit.asi (Windows or Wine) with a stand-in for VISE and for the
// game: its item table, a save being read and cut, its money. Checks the whole path.
#include "../src/core.hpp"
#include <vise.h>
#include <cstdio>
#include <map>
#include <mutex>
#include <atomic>
#include <filesystem>
#include <fstream>
#include <functional>
#include <thread>
#include <windows.h>
using namespace bml;
namespace fs = std::filesystem;
static int passed = 0, failed = 0;
#define CHECK(x) ((x) ? void(++passed) : (++failed, void(std::printf("FAIL %d %s\n", __LINE__, #x))))

constexpr uint64_t kImage = 184995840;
static uint8_t* image;
static std::string logs;
static std::mutex log_mu;
static vise_tick_fn tick_fn;
static vise_hud_fn hud_fn;
static std::map<uint64_t, void*> hooks;
static int64_t wallet = 500, boxes[4] = {15000, 0, 0, 0};
static bool on_mission = false, in_game = false, natives_fail = false;
static std::string drawn;
static uint32_t stamp = 0x6AF783D4;
static uint64_t told_size = 184995840;
static bool refuse_hooks = false;

struct Item { uint32_t hash; std::vector<Row> rows; };
static std::vector<Item> items;
static std::vector<uint8_t> table_mem, manager_mem;
static void publish() // the game has loaded its item table
{
    table_mem.assign(items.size() * kEntrySize, 0);
    manager_mem.assign(0x100, 0);
    for (size_t i = 0; i < items.size(); ++i) {
        uint8_t* e = &table_mem[i * kEntrySize];
        const uint64_t l = uint64_t(items[i].rows.data()); const uint16_t n = uint16_t(items[i].rows.size());
        std::memcpy(e, &items[i].hash, 4); std::memcpy(e + 16, &items[i].hash, 4); std::memcpy(e + 8 + kList, &l, 8); std::memcpy(e + 8 + kListCount, &n, 2);
    }
    const uint64_t t = uint64_t(table_mem.data()), m = uint64_t(manager_mem.data()); const uint16_t n = uint16_t(items.size());
    std::memcpy(&manager_mem[kTable], &t, 8); std::memcpy(&manager_mem[kTableCount], &n, 2);
    std::memcpy(image + 0x0ABB75A0, &m, 8);
}
static Row& cash_row(uint32_t slot) { for (auto& i : items) if (i.hash == kCash) for (Row& r : i.rows) if (r.slot == slot) return r; std::abort(); }

// ---- the game's own functions
struct SaveV2 { uint8_t raw[0x400]{}; std::vector<uint32_t> ids, slots; std::vector<int64_t> qty; };
static SaveV2* loading;
static bool stubborn = false, split = false; // cuts to the game's own limits whatever the list says, and only in its own copy
static int64_t cut(uint32_t slot, int64_t q)
{
    if (stubborn) return std::min(q, (our_index(slot) < 0 ? q : kGameCaps.v[size_t(our_index(slot))]));
    const int64_t c = cash_row(slot).max; return c < 0 ? q : std::min(q, c);
}
static bool in_place = false;
static uint64_t game_load(uint64_t inv, uint64_t a, uint64_t b, uint64_t c)
{
    CHECK(inv == uint64_t(loading->raw) && a == 11 && b == 22 && c == 33);
    if (!split) { wallet = 0; for (auto& x : boxes) x = 0; }
    for (size_t i = 0; i < loading->ids.size(); ++i) {
        if (loading->ids[i] != kCash) continue;
        const int64_t q = cut(loading->slots[i], loading->qty[i]);
        if (in_place) loading->qty[i] = q;
        const int k = our_index(loading->slots[i]); if (loading->slots[i] == kSlotPocket) wallet = q; else if (k >= 0) boxes[k] = q;
    }
    return 0x1234;
}
static uint64_t old_load(uint64_t, uint64_t, uint64_t, uint64_t) { return 7; }
static uint64_t load(SaveV2& s)
{
    loading = &s; std::memset(s.raw, 0, sizeof s.raw);
    const uint16_t n = uint16_t(s.ids.size());
    auto p = [&](uint32_t at, const void* v) { const uint64_t x = uint64_t(v); std::memcpy(s.raw + at, &x, 8); std::memcpy(s.raw + at + 8, &n, 2); };
    std::memcpy(s.raw + 0x20, &n, 2); p(0x38, s.ids.data()); p(0x48, s.slots.data()); p(0x58, s.qty.data());
    return reinterpret_cast<uint64_t (*)(uint64_t, uint64_t, uint64_t, uint64_t)>(hooks[0x0288B410])(uint64_t(s.raw), 11, 22, 33);
}
static SaveV2 save(int64_t pocket, std::vector<int64_t> b)
{
    SaveV2 s; s.ids = {kCash, 0xAB}; s.slots = {kSlotPocket, 1}; s.qty = {pocket, 3};
    for (size_t i = 0; i < b.size(); ++i) s.ids.push_back(kCash), s.slots.push_back(kOurSlot[i]), s.qty.push_back(b[i]);
    return s;
}
// ---- VISE
static void host_log(void*, vise_log_level_t l, vise_str_view_t m) { std::lock_guard k(log_mu); logs += std::to_string(l) + " " + std::string(m.data, m.len) + "\n"; }
static vise_status_t reg_tick(void*, vise_tick_fn f, void*, vise_handle_t* h) { tick_fn = f; *h = {1, 1}; return VISE_OK; }
static vise_status_t reg_hud(void*, vise_hud_fn f, void*, vise_handle_t* h) { hud_fn = f; *h = {2, 1}; return VISE_OK; }
static vise_status_t cap(void*, vise_str_view_t, int32_t* o) { *o = 1; return VISE_OK; }
static vise_status_t target(void*, vise_target_image_info_v1* o) { o->base_address = uint64_t(image); o->image_size = told_size; o->coff_timestamp = stamp; return VISE_OK; }
static vise_status_t reg_hook(void*, const vise_hook_desc_v1* d, vise_handle_t* h)
{
    if (refuse_hooks) return VISE_ERR_NOT_FOUND;
    if (std::memcmp(image + d->target_rva, d->expected, d->expected_len)) return VISE_ERR_NOT_FOUND;
    *d->original = d->target_rva == 0x0288B410 ? (void*)game_load : (void*)old_load;
    hooks[d->target_rva] = d->detour; *h = {uint32_t(hooks.size() + 5), 1}; return VISE_OK;
}
static std::string emitted;
static vise_status_t emit(void*, vise_str_view_t n, vise_str_view_t p, uint32_t) { emitted = std::string(n.data, n.len) + " " + std::string(p.data, p.len); return VISE_OK; }
static vise_status_t invoke(void*, uint64_t hash, vise_native_ctx_v1* c)
{
    if (natives_fail) return VISE_ERR_UNAVAILABLE;
    int64_t r = -1; const int64_t bank = boxes[0] + boxes[1] + boxes[2] + boxes[3];
    if (in_game && hash == 0x5649534543415331 && c->arg_count == 2) {
        if (c->args[0] == 0x96F2DE61) r = wallet += int64_t(c->args[1]);
        else { int last = 3; while (last > 0 && !boxes[last]) --last; boxes[last] += int64_t(c->args[1]); r = bank + int64_t(c->args[1]); }
    } else if (in_game && hash == 0x5649534542414E4B && c->arg_count == 1) r = bank;
    else if (in_game && hash == 0x56495345424B524D && c->arg_count == 0) r = std::max<int64_t>(0, cash_row(kSlotBox1).max - boxes[0]) + 85000 - std::min<int64_t>(boxes[1], 85000);
    else if (hash == 0x5649534553544F02) r = on_mission;
   
    c->returns[0] = uint64_t(r); c->return_count = 1; return VISE_OK;
}
static void hud(double seconds)
{
    vise_draw_api_v1 d{}; d.size = sizeof d; d.viewport_width = 2560; d.viewport_height = 1440;
    d.draw_rect = [](void*, float x, float y, float w, float h, float, float, float, float, float) { CHECK(x >= 0 && y >= 0 && x + w <= 2560 && h < 300); };
    d.measure_text_px = [](void*, vise_str_view_t t, float s, int32_t, float* w, float* h) { *w = float(t.len) * s * 0.5f; *h = s; };
    d.draw_text_px = [](void*, float, float, vise_str_view_t t, float, int32_t, float, float, float, float, int32_t) { const std::string s(t.data, t.len); if (drawn.find(s) == drawn.npos) drawn += s + "\n"; };
    (void)seconds; hud_fn(nullptr, &d);
}
static void ticks(int n) { for (int i = 0; i < n; ++i) { tick_fn(nullptr, 1.0); hud(0); } }
static bool said(const char* s) { std::lock_guard k(log_mu); return logs.find(s) != logs.npos; }
static void forget() { std::lock_guard k(log_mu); logs.clear(); drawn.clear(); }
static bool wait(std::function<bool()> f, int ms = 8000) { for (int i = 0; i < ms / 20; ++i) { if (f()) return true; Sleep(20); } return f(); }
static void write_file(const fs::path& p, const std::string& s) { fs::create_directories(p.parent_path()); std::ofstream(p, std::ios::binary) << s; }
static size_t count(const fs::path& p) { size_t n = 0; std::error_code e; for (auto& i : fs::directory_iterator(p, e)) n += i.is_directory(); return n; }

int wmain(int argc, wchar_t** argv)
{
    // host_test.exe <plugin.asi> <empty folder> <scenario>
    if (argc < 4) return 2;
    const std::wstring what = argv[3];
    const fs::path vodka = fs::path(argv[2]), dir = vodka / "plugins" / "LeonidaBuckMeLimit", saves = vodka / "data" / "7952987A" / "saves";
    fs::create_directories(vodka / "plugins");
    fs::copy_file(argv[1], vodka / "plugins" / "LeonidaBuckMeLimit.asi", fs::copy_options::overwrite_existing);
    image = (uint8_t*)VirtualAlloc(nullptr, kImage, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE);
    const uint8_t v2[] = {0x41, 0x57, 0x41, 0x56, 0x41, 0x55, 0x41, 0x54, 0x56, 0x57, 0x55, 0x53, 0x48, 0x81, 0xEC, 0xF8, 0, 0, 0};
    std::memcpy(image + 0x0288B410, v2, 19); std::memcpy(image + 0x0288CE20, v2, 19); image[0x0288CE20 + 15] = 0x98;
    for (uint32_t i = 1; i < 9000; ++i) items.push_back({i, {{5, 1, 0}}});
    items.push_back({0xAAAA, {{100, 1, 0}, {1, 2, 0}}});
    items.push_back({kCash, {kVanilla.begin(), kVanilla.end()}});
    for (int i = 0; i < 3; ++i) write_file(saves / "u" / "c" / ("SARC000" + std::to_string(i)) / "data.bin", std::string(200000, char('a' + i)));

    vise_host_api_v1 h{}; h.size = sizeof h; h.abi_major = 1; h.abi_minor = 10;
    h.log = host_log; h.register_tick = reg_tick; h.register_hud = reg_hud; h.query_capability = cap; h.target_image = target; h.register_hook = reg_hook; h.invoke_native = invoke; h.emit_event = emit;
    if (what == L"build") stamp = 1;
    if (what == L"native") told_size = kImage + 0x8F000; // the same build in a bigger file
    if (what == L"smaller") told_size = 0x0ABC0000; // ... in a smaller one
    if (what == L"tiny") told_size = 0x0ABB0000; // the table would be outside
    if (what == L"nohook") refuse_hooks = true;
    if (what == L"odd") items.back().rows[6].max = 123;
    if (what == L"othermod") items.back().rows[2].max = 777777;
    if (what == L"off") write_file(dir / "LeonidaBuckMeLimit.ini", "buckme=off\npocket=off\n");
    if (what == L"keep") for (int i = 1; i < 8; ++i) write_file(dir / "backups" / ("saves-2026010" + std::to_string(i) + "-000000") / "x", "old");
    if (what == L"keep") write_file(dir / "backups" / "my own" / "x", "mine"), write_file(dir / "backups" / "before-buckme-limit" / "x", "first");
    if (what == L"main" || what == L"early") write_file(dir / "LeonidaBuckMeLimit.ini", "buckme = on\n"); // not auto: the limit from the start
    if (what == L"pocketmod") items.back().rows[10].max = 5000000;
    if (what == L"limits") write_file(vodka / "plugins" / "LeonidaLimits.asi", "x");

    HMODULE dll = LoadLibraryW((vodka / "plugins" / "LeonidaBuckMeLimit.asi").c_str());
    if (!dll) return std::printf("no dll %lu\n", GetLastError()), 1;
    auto init = (vise_plugin_entry_fn)(void*)GetProcAddress(dll, "vise_plugin_init");
    auto bye = (vise_plugin_shutdown_fn)(void*)GetProcAddress(dll, "vise_plugin_shutdown");
    vise_plugin_info_v1 info{};
    const vise_status_t st = init(&h, &info);
    if (what == L"limits") { // our bigger mod does this already
        publish(); Sleep(200);
        CHECK(st != VISE_OK && !tick_fn && hooks.empty() && !fs::exists(dir) && cash_row(kSlotBox1).max == 15000 && said("Leonida Limits is installed"));
        bye(&h);
        return std::printf("%ls: %d passed, %d failed\n", what.c_str(), passed, failed), failed != 0;
    }
    if (what == L"build" || what == L"nohook" || what == L"tiny") { // a game update: nothing raised, the saves copied, and a warning before a load
        publish(); ticks(3); in_game = true; ticks(20);
        CHECK(st == VISE_OK && hooks.empty() && cash_row(kSlotBox1).max == 15000 && cash_row(kSlotPocket).max == 20000);
        CHECK(drawn.find("limits are NOT raised") != drawn.npos && drawn.find("Don't load that save yet.") != drawn.npos && drawn.find("active") == drawn.npos);
        CHECK(wait([&] { return fs::exists(dir / "backups" / "before-buckme-limit"); })); ticks(1); CHECK(said("saves copied"));
        bye(&h);
        return std::printf("%ls: %d passed, %d failed\n", what.c_str(), passed, failed), failed != 0;
    }
    CHECK(st == VISE_OK && std::string(info.name.data, info.name.len) == "Leonida BuckMe Limit");
    CHECK(fs::exists(dir / "LeonidaBuckMeLimit.ini"));

    if (what == L"main") {
        CHECK(wait([&] { return fs::exists(dir / "backups" / "before-buckme-limit"); }));
        CHECK(fs::file_size(dir / "backups" / "before-buckme-limit" / "7952987A" / "saves" / "u" / "c" / "SARC0002" / "data.bin") == 200000 && count(dir / "backups") == 1);
        ticks(3); // title screen: no table, no money
        CHECK(drawn.empty());
        // The table and the save come at the same moment: the load itself has to raise the limits.
        SaveV2 s = save(12000, {15000000, 85000});
        publish(); CHECK(load(s) == 0x1234);
        CHECK(wallet == 12000 && boxes[0] == 15000000 && boxes[1] == 85000);
        CHECK(cash_row(kSlotBox1).max == 40000000 && cash_row(kSlotPocket).max == 1000000);
        size_t changed = 0; for (size_t i = 0; i < kRows; ++i) changed += items.back().rows[i].max != kVanilla[i].max; CHECK(changed == 2);
        in_game = true; Sleep(3100); ticks(12);
        CHECK(said("as in the save") && said("limit confirmed") && drawn.find("Higher limits active") != drawn.npos && drawn.find("BuckMe $40,000,000  |  Pocket $1,000,000") != drawn.npos && emitted == "leonida_account.limits {\"v\":1,\"pocket\":1000000}");
        CHECK(!said("3 [") && !said("4 [")); // not one warning
        // Another mod's transfer lands in the last box; the next load must not cut it.
        SaveV2 t = save(5000, {15000, 3000000}); forget(); load(t); CHECK(boxes[1] == 3000000 && cash_row(kSlotBox2).max == 3000000);
        // The game rebuilds its table: raised again.
        for (auto& i : items) if (i.hash == kCash) i.rows.assign(kVanilla.begin(), kVanilla.end());
        publish(); ticks(2); CHECK(cash_row(kSlotBox1).max == 40000000 && cash_row(kSlotPocket).max == 1000000);
        // Settings while playing: off keeps what is held, on again raises.
        Sleep(1200); write_file(dir / "LeonidaBuckMeLimit.ini", "buckme=off\npocket=off\n"); ticks(8);
        CHECK(cash_row(kSlotBox1).max == 15000000 && cash_row(kSlotPocket).max == 20000 && emitted == "leonida_account.limits {\"v\":1,\"pocket\":20000}");
        Sleep(1200); write_file(dir / "LeonidaBuckMeLimit.ini", "buckme=on\nbuckme_limit = $25.000.000\nbackup_keep = 0\n"); ticks(4);
        CHECK(cash_row(kSlotBox1).max == 25000000 && said("backup_keep = 0 (allowed: 1 to 50)"));
        // Many threads at once
        std::atomic<bool> stop{false}; std::thread th([&] { while (!stop) { load(t); } });
        const ULONGLONG t0 = GetTickCount64(); while (GetTickCount64() - t0 < 1500) ticks(1); stop = true; th.join();
        CHECK(boxes[1] == 3000000);
    } else if (what == L"cut") {
        // The game cuts in its own copy whatever the list says: exactly that comes back, once.
        stubborn = true; publish(); SaveV2 s = save(7000, {9000000, 85000}); load(s); CHECK(boxes[0] == 15000);
        in_game = true; Sleep(3100); ticks(12);
        CHECK(wallet == 7000 && boxes[0] + boxes[1] == 9085000 && drawn.find("$8,985,000 put back") != drawn.npos);
        ticks(30); CHECK(wallet == 7000 && boxes[0] + boxes[1] == 9085000);
        // An older save with less money: nothing is added.
        stubborn = false; SaveV2 o = save(20000, {15000, 85000}); load(o); Sleep(3100); ticks(12); CHECK(wallet == 20000 && boxes[0] == 15000);
        // Money that differs otherwise is left alone.
        stubborn = true; load(s); wallet = 7050; Sleep(3100); ticks(12); CHECK(wallet == 7050 && boxes[0] == 15000);
        // Both cut: both come back.
        SaveV2 both = save(800000, {9000000}); load(both); CHECK(wallet == 20000 && boxes[0] == 15000); Sleep(3100); ticks(12); CHECK(wallet == 800000 && boxes[0] + boxes[1] == 9000000);
    } else if (what == L"split") {
        // BuckMe and the pocket in two records, as in the real save.
        publish(); SaveV2 bank = save(0, {26618}), pocket = save(869, {});
        bank.ids.erase(bank.ids.begin()); bank.slots.erase(bank.slots.begin()); bank.qty.erase(bank.qty.begin());
        split = true; load(bank); load(pocket); in_game = true; Sleep(3100); ticks(12);
        CHECK(wallet == 869 && boxes[0] == 26618 && said("as in the save") && !said("match exactly"));
        forget(); stubborn = true; pocket = save(7486, {}); wallet = boxes[0] = 0; load(bank); load(pocket);
        CHECK(wallet == 7486 && boxes[0] == 15000); Sleep(3100); ticks(30);
        for (int i = 0; i < 260 && drawn.find("put back") == drawn.npos; ++i) Sleep(100), hud(0); // it waits for the notice before it
        CHECK(wallet == 7486 && boxes[0] + boxes[1] == 26618 && drawn.find("$11,618 put back") != drawn.npos);
    } else if (what == L"place") {
        // The game cuts in the save's own data: mended there.
        stubborn = in_place = true; publish(); SaveV2 s = save(7000, {9000000, 85000}); load(s);
        CHECK(s.qty[0] == 7000 && s.qty[2] == 9000000 && s.qty[3] == 85000);
    } else if (what == L"native" || what == L"smaller") { // a native port's file of the same build
        SaveV2 v = save(900000, {5000000}); publish(); load(v); in_game = true; Sleep(3100); ticks(12);
        CHECK(cash_row(kSlotBox1).max == 40000000 && cash_row(kSlotPocket).max == 1000000 && wallet == 900000 && boxes[0] == 5000000 && said("as in the save") && said("game file: build 0x6AF783D4"));
    } else if (what == L"odd") {
        publish(); SaveV2 s = save(20000, {15000}); load(s); in_game = true; ticks(25);
        CHECK(cash_row(kSlotBox1).max == 15000 && cash_row(kSlotPocket).max == 20000 && drawn.find("limits are NOT raised") != drawn.npos && said("don't read as known"));
    } else if (what == L"othermod") {
        publish(); in_game = true; ticks(12); for (int i = 0; i < 100 && drawn.find("Another mod") == drawn.npos; ++i) Sleep(100), hud(0);
        CHECK(cash_row(kSlotBox1).max == 777777 && said("another mod") && drawn.find("Another mod sets the BuckMe limit") != drawn.npos && drawn.find("limits active") == drawn.npos && drawn.find("BuckMe limit raised") == drawn.npos);
        SaveV2 s = save(500, {5000000}); load(s); CHECK(boxes[0] == 777777); Sleep(3100); ticks(12); CHECK(boxes[0] == 777777 && said("limits NOT in place")); // told, never invented
    } else if (what == L"pocketmod") { // a pocket mod beside us
        publish(); SaveV2 s = save(900000, {5000000}); load(s); in_game = true; Sleep(3100); ticks(12);
        CHECK(cash_row(kSlotPocket).max == 5000000 && cash_row(kSlotBox1).max == 40000000 && wallet == 900000 && boxes[0] == 5000000 && said("as in the save"));
    } else if (what == L"auto") { // the default: waits for the story
        publish(); SaveV2 s = save(500, {}); load(s); in_game = true; Sleep(3100); ticks(15);
        CHECK(cash_row(kSlotBox1).max == 15000 && drawn.find("BuckMe waits for the story  |  Pocket $1,000,000") != drawn.npos);
        on_mission = true; boxes[0] = 100; ticks(20); CHECK(cash_row(kSlotBox1).max == 15000);
        on_mission = false; ticks(8); CHECK(cash_row(kSlotBox1).max == 40000000 && said("BuckMe is in use"));
        for (int i = 0; i < 200 && drawn.find("BuckMe limit raised") == drawn.npos; ++i) Sleep(100), hud(0);
        CHECK(drawn.find("BuckMe now holds up to $40,000,000.") != drawn.npos);
        SaveV2 fresh = save(500, {}); load(fresh); ticks(12); CHECK(cash_row(kSlotBox1).max == 15000); // a new story
    } else if (what == L"off") {
        publish(); SaveV2 s = save(600000, {5000000, 85000}); load(s); CHECK(boxes[0] == 5000000 && wallet == 600000); // nothing is lost by switching off
        in_game = true; ticks(10); for (int i = 0; i < 260 && drawn.find("BuckMe above") == drawn.npos; ++i) Sleep(100), hud(0);
        CHECK(drawn.find("BuckMe above its limit") != drawn.npos && drawn.find("BuckMe off  |  Pocket off") != drawn.npos);
    } else if (what == L"early") {
        publish(); CHECK(wait([&] { return cash_row(kSlotBox1).max == 40000000; }, 1000)); // even with no load
        // no money natives: quiet, no crash
        natives_fail = true; in_game = true; ticks(20); CHECK(!said("4 ["));
        // the table goes away under us
        uint64_t bad = 0x123456789000; std::memcpy(image + 0x0ABB75A0, &bad, 8); ticks(5); bad = 0; std::memcpy(image + 0x0ABB75A0, &bad, 8); ticks(5); ++passed;
    } else if (what == L"keep") {
        CHECK(wait([&] { ticks(1); return said("saves copied"); })); Sleep(300);
        size_t dated = 0; for (auto& i : fs::directory_iterator(dir / "backups")) dated += is_backup_name(i.path().filename().string());
        CHECK(dated == 5 && fs::exists(dir / "backups" / "my own" / "x") && fs::exists(dir / "backups" / "before-buckme-limit" / "x") && fs::exists(dir / "backups" / "saves-20260107-000000"));
    }
    if (tick_fn) ticks(1);
    bye(&h);
    if (failed) std::printf("%s\n--- drawn\n%s\n", logs.c_str(), drawn.c_str());
    std::printf("%ls: %d passed, %d failed\n", what.c_str(), passed, failed);
    std::fflush(stdout);
    ExitProcess(failed != 0);
}
