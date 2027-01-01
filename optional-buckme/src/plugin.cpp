// Leonida BuckMe Limit: a VISE plugin that raises how much money BuckMe and the pocket hold, and that
// keeps a raised balance from being cut when a save is loaded. An optional extra for Leonida Account.
// GTA VI 1.0.2.1 only; on any other build, or if the game's data doesn't read exactly as
// known, it changes nothing and says so.
#include "core.hpp"

#include <vise.h>

#include <atomic>
#include <cstdio>
#include <deque>
#include <filesystem>
#include <fstream>
#include <mutex>
#include <windows.h>

namespace fs = std::filesystem;
using namespace bml;

namespace {

constexpr const char* kName = "Leonida BuckMe Limit";
constexpr const char* kVersion = "1.2";

constexpr uint32_t kBuildStamp = 0x6AF783D4; // 1.0.2.1
// The same build can come as a file of another size: native ports rebuild the program around
// it. What we use must be inside; the table's contents and the hooked functions' first bytes
// are checked where they are used, and nothing is raised when they differ.
constexpr uint64_t kImageAtLeast = 0x0ABB75A0 + 0x1000;
constexpr uint64_t kItemManager = 0x0ABB75A0;
constexpr uint64_t kLoadV2 = 0x0288B410, kLoadV1 = 0x0288CE20;
constexpr uint8_t kLoadV2Bytes[] = {0x41, 0x57, 0x41, 0x56, 0x41, 0x55, 0x41, 0x54, 0x56, 0x57,
                                    0x55, 0x53, 0x48, 0x81, 0xEC, 0xF8, 0x00, 0x00, 0x00};
constexpr uint8_t kLoadV1Bytes[] = {0x41, 0x57, 0x41, 0x56, 0x41, 0x55, 0x41, 0x54, 0x56, 0x57,
                                    0x55, 0x53, 0x48, 0x81, 0xEC, 0x98, 0x00, 0x00, 0x00};

constexpr uint64_t kAddCash = 0x5649534543415331, kBankBalance = 0x5649534542414E4B, kBankRoom = 0x56495345424B524D,
                   kMission = 0x5649534553544F02;
constexpr uint32_t kWallet = 0x96F2DE61, kBank = 0x545AA73A;

constexpr const char* kDefaultIni =
    "; Leonida BuckMe Limit. Changes are read while the game runs; no restart needed.\r\n"
    ";\r\n"
    "; IMPORTANT: before you remove this file, move the extra money out of BuckMe and your\r\n"
    "; pocket (into your Leonida account) and save. Without it the game cuts everything above its own limit the\r\n"
    "; next time the save is loaded. A game update can switch this file off in the same way.\r\n"
    "\r\n"
    "[buckme]\r\n"
    "; auto: raised by itself once the story has opened BuckMe and it holds money.\r\n"
    "; on: raised from the start. off: the game's own limit (what you hold already isn't cut).\r\n"
    "buckme = auto\r\n"
    "buckme_limit = 40000000\r\n"
    "\r\n"
    "[pocket]\r\n"
    "; How much cash can be carried. off: the game's own $20,000 (what you hold already isn't cut).\r\n"
    "pocket = on\r\n"
    "pocket_limit = 1000000\r\n"
    "\r\n"
    "[safety]\r\n"
    "; put_back: if the game still cuts money while loading a save, give back exactly that amount.\r\n"
    "put_back = on\r\n"
    "; backup: copy the save folder when the game starts, if it changed. The first copy is kept forever.\r\n"
    "backup = on\r\n"
    "backup_keep = 5\r\n"
    "notices = on\r\n"
    "; Only if the save folder isn't found by itself:\r\n"
    "; saves_folder = C:\\...\\saves\r\n";

// Reads and writes that fail instead of faulting.
struct GameMem final : Mem {
    bool read(uint64_t at, void* out, size_t n) const override
    {
        SIZE_T got = 0;
        return plausible(at) &&
               ReadProcessMemory(GetCurrentProcess(), reinterpret_cast<const void*>(at), out, n, &got) && got == n;
    }
    bool write(uint64_t at, const void* in, size_t n) override
    {
        // Only plain data pages: never one that would have to be unprotected first.
        MEMORY_BASIC_INFORMATION info{};
        if (!plausible(at) || !VirtualQuery(reinterpret_cast<const void*>(at), &info, sizeof info) ||
            info.State != MEM_COMMIT || (info.Protect & (PAGE_READWRITE | PAGE_WRITECOPY | PAGE_EXECUTE_READWRITE)) == 0 ||
            (info.Protect & PAGE_GUARD) != 0)
            return false;
        SIZE_T done = 0;
        uint64_t back[1]{};
        return (n == 8 || n == 4) && at % n == 0 &&
               WriteProcessMemory(GetCurrentProcess(), reinterpret_cast<void*>(at), in, n, &done) && done == n &&
               read(at, back, n) && std::memcmp(back, in, n) == 0;
    }
};

struct Toast {
    std::string title, line;
    bool warning;
    double left;
};

// Everything the hooks, the tick and the worker share. Never freed: a hook may still be
// running when the plugin is stopped.
struct State {
    const vise_host_api_v1* host = nullptr;
    uint64_t image = 0;
    fs::path dir; // plugins\LeonidaBuckMeLimit
    GameMem mem;

    std::mutex mu; // guards everything down to `events`
    Config cfg;
    Caps keep, applied;
    std::vector<Caps> ours;
    ItemTable table, searched;
    ULONGLONG searched_at = 0;
    uint64_t cash_record = 0;
    bool active = false; // the limits in the game are ours now
    BuckMeGate gate;
    bool list_odd = false, write_failed = false;
    int set_told = 0;
    ListCheck check;
    std::vector<Held> loads;
    ULONGLONG last_load = 0;
    bool judged = true, load_unprotected = false;
    std::deque<std::pair<vise_log_level_t, std::string>> events;

    std::mutex toast_mu;
    std::deque<Toast> toasts;

    std::atomic<bool> stop{false}, seen_list{false};
    std::atomic<bool> off{false}; // not this game's version, or no hooks: only the backup and a warning
    HANDLE worker = nullptr;
};
State* g = nullptr;

using LoadFn = uint64_t (*)(uint64_t, uint64_t, uint64_t, uint64_t);
LoadFn g_load_v2 = nullptr, g_load_v1 = nullptr;
// ---- log and notices -------------------------------------------------------------------------
void log_now(vise_log_level_t level, const std::string& s)
{
    const std::string t = "[buckme-limit] " + s;
    g->host->log(g->host->ctx, level, {t.data(), t.size()});
}
// Safe in a hook: written to the log by the next tick. Needs mu.
void later(vise_log_level_t level, std::string s)
{
    if (g->events.size() < 200)
        g->events.emplace_back(level, std::move(s));
}
void toast(std::string title, std::string line, bool warning, double seconds = 0)
{
    std::lock_guard lock(g->toast_mu);
    if (g->toasts.size() < 6)
        g->toasts.push_back({std::move(title), std::move(line), warning, seconds > 0 ? seconds : warning ? 14.0 : 7.0});
}

// ---- limits (need mu) ------------------------------------------------------------------------
bool still_there(uint64_t record, uint32_t item)
{
    uint32_t own = 0;
    return record && g->mem.get(record + 8, own) && own == item;
}
void find_cash()
{
    ItemTable t;
    if (!read_table(g->mem, g->image + kItemManager, t)) {
        g->cash_record = 0;
        return;
    }
    if (t != g->table) {
        g->table = t;
        g->cash_record = 0;
        g->searched = {};
    }
    // The table is looked through again for something missing at most four times a second.
    const ULONGLONG now = GetTickCount64();
    if (still_there(g->cash_record, kCash) || (g->searched == t && now - g->searched_at < 250))
        return;
    g->searched = t;
    g->searched_at = now;
    g->cash_record = find_records(g->mem, t, {kCash})[0];
}
void apply_money()
{
    g->active = false;
    uint64_t list = 0;
    std::vector<Row> rows;
    if (!g->cash_record || !read_rows(g->mem, g->cash_record, kCash, list, rows))
        return;
    g->seen_list.store(true, std::memory_order_release);
    const ListCheck c = check_list(rows, g->ours);
    if (c.state != ListState::Known) {
        if (!g->list_odd)
            later(VISE_LOG_ERROR, "the game's cash limits don't read as known (" + std::to_string(rows.size()) +
                                      " rows). Nothing changed.");
        g->list_odd = true;
        g->check = c;
        return;
    }
    g->list_odd = false;
    for (size_t i = 0; i < kOurs; ++i)
        if (c.foreign[i] && !g->check.foreign[i])
            later(VISE_LOG_WARN, std::string("another mod has set the limit of ") + kOurName[i] + " to " +
                                     money(c.now.v[i]) + "; left as it is");
    g->check = c;
    const Caps want = wanted_caps(g->cfg, g->keep, g->gate.open);
    if (std::find(g->ours.begin(), g->ours.end(), want) == g->ours.end())
        g->ours.push_back(want);
    if (g->ours.size() > 256)
        g->ours.erase(g->ours.begin());
    bool ok = true;
    std::string set;
    for (size_t i = 0; i < kOurs; ++i) {
        g->applied.v[i] = c.foreign[i] ? c.now.v[i] : want.v[i];
        if (c.foreign[i] || c.now.v[i] == want.v[i])
            continue;
        ok &= g->mem.write(list + kOurRow[i] * sizeof(Row), &want.v[i], 8);
        set += (set.empty() ? "" : ", ") + std::string(kOurName[i]) + " " + money(want.v[i]);
    }
    g->active = ok;
    if (!set.empty() && g->set_told < 40 && (ok || !g->write_failed)) {
        ++g->set_told;
        later(ok ? VISE_LOG_INFO : VISE_LOG_ERROR, (ok ? "limits set: " : "limits could NOT be set: ") + set);
    }
    g->write_failed = !ok;
}
void apply_all()
{
    find_cash();
    apply_money();
}

// ---- hooks -----------------------------------------------------------------------------------
// The game reads a save's inventory here and cuts what is above a limit. The limits are set
// right before it does.
uint64_t on_load(bool v2, uint64_t inv, uint64_t a2, uint64_t a3, uint64_t a4) noexcept
{
    const LoadFn original = v2 ? g_load_v2 : g_load_v1;
    std::vector<CashEntry> held;
    bool ready = false;
    Caps caps;
    if (!g->stop.load(std::memory_order_acquire) && !g->off.load(std::memory_order_acquire)) {
        try {
            held = v2 ? scan_save_v2(g->mem, inv) : scan_save_v1(g->mem, inv);
            std::lock_guard lock(g->mu);
            raise_keep(g->keep, held);
            if (!held.empty())
                g->gate.loading(); // what this save holds is kept by the line above
            g->searched = {}; // look now, however recent the last look was
            apply_all();
            ready = g->active;
            caps = g->applied;
            for (size_t i = 0; i < kOurs; ++i) // another mod's limit may be too low for this save
                ready &= caps.v[i] >= g->keep.v[i];
        } catch (...) {
        }
    }
    const uint64_t result = original(inv, a2, a3, a4);
    if (!held.empty()) {
        try {
            std::lock_guard lock(g->mu);
            const ULONGLONG now = GetTickCount64();
            if (g->judged || now - g->last_load > 20000) {
                g->loads.clear();
                g->load_unprotected = false;
            }
            g->judged = false;
            g->last_load = now;
            const Held h = sum_held(held);
            if (g->loads.size() < 16)
                g->loads.push_back(h);
            if (h.over() > 0 && !ready)
                g->load_unprotected = true;
            later(VISE_LOG_INFO, std::string("save read: pocket ") + money(h.pocket) + ", BuckMe " + money(h.buckme) +
                                     (ready ? " (limits in place)" : " (limits NOT in place)"));
            if (ready && g->cfg.put_back)
                // Read again from the save itself: its tables may have moved.
                if (const auto after = v2 ? scan_save_v2(g->mem, inv) : scan_save_v1(g->mem, inv);
                    after.size() == held.size()) {
                    std::vector<CashEntry> same;
                    for (size_t i = 0; i < held.size(); ++i)
                        if (after[i].qty_at == held[i].qty_at && after[i].slot == held[i].slot)
                            same.push_back(held[i]);
                    if (const int64_t back = undo_cut(g->mem, same, caps); back > 0)
                        later(VISE_LOG_WARN, "the game cut " + money(back) + " while reading the save; put back in the save's data");
                }
        } catch (...) {
        }
    }
    return result;
}
uint64_t load_v2_hook(uint64_t a, uint64_t b, uint64_t c, uint64_t d) { return on_load(true, a, b, c, d); }
uint64_t load_v1_hook(uint64_t a, uint64_t b, uint64_t c, uint64_t d) { return on_load(false, a, b, c, d); }

// ---- files -----------------------------------------------------------------------------------
std::string slurp(const fs::path& p, size_t most = 65536)
{
    std::ifstream f(p, std::ios::binary);
    std::string s(most, '\0');
    f.read(s.data(), std::streamsize(most));
    s.resize(size_t(std::max<std::streamsize>(f.gcount(), 0)));
    return s;
}
fs::path ini_path() { return g->dir / L"LeonidaBuckMeLimit.ini"; }

void use_config(Config c) // needs mu
{
    for (const std::string& p : c.problems)
        later(VISE_LOG_WARN, "LeonidaBuckMeLimit.ini: " + p);
    later(VISE_LOG_INFO, "settings: BuckMe " + (c.buckme ? money(c.buckme_limit) + (c.buckme_auto ? " (auto)" : "") : std::string("off")) + ", pocket " +
                             (c.pocket ? money(c.pocket_limit) : std::string("off")));
    g->cfg = std::move(c);
}

struct FileMark {
    fs::path rel;
    uintmax_t size;
    fs::file_time_type time;
    bool operator==(const FileMark&) const = default;
};
bool list_files(const fs::path& root, std::vector<FileMark>& out, uintmax_t& bytes)
{
    std::error_code ec;
    for (fs::recursive_directory_iterator it(root, ec), end; it != end && !ec; it.increment(ec)) {
        if (it->is_symlink(ec)) {
            it.disable_recursion_pending();
            continue;
        }
        if (!it->is_regular_file(ec))
            continue;
        FileMark f{fs::relative(it->path(), root, ec), it->file_size(ec), it->last_write_time(ec)};
        if (ec)
            return false;
        bytes += f.size;
        out.push_back(std::move(f));
        if (out.size() > 20000)
            return false;
    }
    std::sort(out.begin(), out.end(), [](auto& a, auto& b) { return a.rel < b.rel; });
    return !ec;
}
// VODKA keeps story saves in <its folder>\data\<title id>\saves.
std::vector<fs::path> save_folders(const std::string& given)
{
    std::vector<fs::path> out;
    std::error_code ec;
    if (!given.empty()) {
        if (const fs::path p = fs::u8path(given); fs::is_directory(p, ec))
            out.push_back(p);
        return out;
    }
    for (fs::directory_iterator it(g->dir.parent_path().parent_path() / L"data", ec), end; it != end && !ec; it.increment(ec))
        if (std::error_code e; it->is_directory(e) && fs::is_directory(it->path() / L"saves", e))
            out.push_back(it->path() / L"saves");
    return out;
}
bool stopping() { return g->stop.load(std::memory_order_acquire); }

bool copy_saves(const std::vector<fs::path>& from, const fs::path& to, std::string& why)
{
    std::error_code ec;
    for (const fs::path& src : from) {
        std::vector<FileMark> before, after, copied;
        uintmax_t a = 0, b = 0, c = 0;
        if (!list_files(src, before, a))
            return why = "the save folder could not be read", false;
        const fs::path dst = to / src.parent_path().filename() / L"saves";
        fs::create_directories(dst, ec);
        for (const FileMark& f : before) {
            if (stopping())
                return why = "stopped", false;
            fs::create_directories((dst / f.rel).parent_path(), ec);
            if (!fs::copy_file(src / f.rel, dst / f.rel, fs::copy_options::overwrite_existing, ec) || ec)
                return why = "a file could not be copied (" + ec.message() + ")", false;
            fs::last_write_time(dst / f.rel, f.time, ec);
        }
        if (!list_files(src, after, b) || before != after)
            return why = "the game was writing a save", false;
        if (!list_files(dst, copied, c) || copied.size() != before.size() || c != a)
            return why = "the copy is not complete", false;
    }
    return true;
}
bool same_saves(const std::vector<fs::path>& from, const fs::path& copy)
{
    std::error_code ec;
    for (const fs::path& src : from) {
        std::vector<FileMark> a, b;
        uintmax_t n = 0;
        const fs::path dst = copy / src.parent_path().filename() / L"saves";
        if (!fs::is_directory(dst, ec) || !list_files(src, a, n) || !list_files(dst, b, n) || a.size() != b.size())
            return false;
        for (size_t i = 0; i < a.size(); ++i) {
            const auto d = a[i].time - b[i].time;
            if (a[i].rel != b[i].rel || a[i].size != b[i].size || d > std::chrono::seconds(2) || d < -std::chrono::seconds(2))
                return false;
        }
    }
    return true;
}
void say(vise_log_level_t level, const std::string& s)
{
    std::lock_guard lock(g->mu);
    later(level, s);
}
void back_up(const Config& cfg)
{
    std::error_code ec;
    const auto from = save_folders(cfg.saves_folder);
    if (from.empty()) {
        say(VISE_LOG_WARN, "backup: the save folder was not found; set saves_folder in the ini");
        toast("Save backup", "The save folder was not found. See LeonidaBuckMeLimit.ini.", true);
        return;
    }
    uintmax_t bytes = 0;
    std::vector<FileMark> files;
    for (const fs::path& p : from)
        list_files(p, files, bytes);
    if (files.empty())
        return say(VISE_LOG_INFO, "backup: no saves yet");
    const fs::path root = g->dir / L"backups";
    fs::create_directories(root, ec);
    const fs::space_info space = fs::space(root, ec);
    if (ec || bytes > (uintmax_t(2) << 30) || space.available < bytes * 2 + (uintmax_t(1) << 30)) {
        say(VISE_LOG_WARN, "backup: not enough free disk space, or the save folder is over 2 GB; skipped");
        return toast("Save backup", "Skipped: not enough free disk space.", true);
    }
    std::vector<std::string> names;
    for (fs::directory_iterator it(root, ec), end; it != end && !ec; it.increment(ec))
        if (std::error_code e; it->is_directory(e) && !it->is_symlink(e))
            names.push_back(it->path().filename().string());
    std::sort(names.begin(), names.end());
    std::erase_if(names, [](auto& n) { return !is_backup_name(n); });

    const auto make = [&](const std::string& name) {
        const fs::path part = root / "unfinished", done = root / name;
        std::string why;
        for (int i = 0; i < 4 && !stopping(); ++i) {
            fs::remove_all(part, ec);
            if (copy_saves(from, part, why)) {
                fs::rename(part, done, ec);
                if (!ec) {
                    say(VISE_LOG_INFO, "backup: saves copied to backups\\" + name + " (" + std::to_string(files.size()) +
                                           " files, " + std::to_string(bytes / 1048576) + " MB)");
                    return true;
                }
                why = "the copy could not be named";
            }
            Sleep(1500);
        }
        fs::remove_all(part, ec);
        if (!stopping()) {
            say(VISE_LOG_WARN, "backup FAILED: " + why);
            toast("Save backup failed", "Your saves were not copied this time. See vise.log.", true);
        }
        return false;
    };
    if (!fs::exists(root / "before-buckme-limit", ec) && make("before-buckme-limit"))
        return;
    if (!names.empty() && same_saves(from, root / names.back()))
        return say(VISE_LOG_INFO, "backup: nothing changed since " + names.back());
    SYSTEMTIME t;
    GetLocalTime(&t);
    char name[40];
    std::snprintf(name, sizeof name, "saves-%04u%02u%02u-%02u%02u%02u", t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute, t.wSecond);
    if (!make(name))
        return;
    names.emplace_back(name);
    for (const std::string& old : backups_to_drop(names, size_t(cfg.backup_keep)))
        fs::remove_all(root / old, ec);
}

DWORD WINAPI worker(void*)
{
    try {
        Config cfg;
        {
            std::lock_guard lock(g->mu);
            cfg = g->cfg;
        }
        if (cfg.backup)
            back_up(cfg);
    } catch (...) {
        try {
            say(VISE_LOG_WARN, "backup FAILED: unexpected error");
        } catch (...) {
        }
    }
    return 0;
}
// Beside the load hook: the limits are also set as soon as the game has its list at all.
DWORD WINAPI early(void*)
{
    for (int i = 0; i < 60000 && !stopping() && !g->seen_list.load(std::memory_order_acquire); ++i) {
        try {
            std::lock_guard lock(g->mu);
            apply_all();
        } catch (...) {
        }
        Sleep(10);
    }
    return 0;
}

// ---- tick (script thread) --------------------------------------------------------------------
bool native(uint64_t hash, std::initializer_list<uint64_t> args, int64_t& out)
{
    vise_native_ctx_v1 c{};
    c.size = sizeof c;
    for (uint64_t a : args)
        c.args[c.arg_count++] = a;
    if (g->host->invoke_native(g->host->ctx, hash, &c) != VISE_OK || c.return_count < 1)
        return false;
    out = int64_t(c.returns[0]);
    return true;
}
bool balances(int64_t& pocket, int64_t& buckme)
{
    return native(kAddCash, {kWallet, 0}, pocket) && pocket >= 0 && native(kBankBalance, {0}, buckme) && buckme >= 0;
}
bool give(uint32_t where, int64_t now, int64_t amount)
{
    int64_t got = -1;
    return amount <= 0 || (native(kAddCash, {where, uint64_t(amount)}, got) && got == now + amount);
}

struct Tick {
    double clock = 0, next = 0, next_ini = 0, settle_since = -1, play_since = -1, blind_since = -1;
    fs::file_time_type ini_time{};
    int64_t pocket = -1, buckme = -1;
    int64_t warned_pocket = 0, warned_buckme = 0;
    double next_said = 0;
    bool hello = false, room_checked = false, told_blind = false;
    bool opened = false, waited = false; // buckme = auto
} g_tick;

constexpr const char* kDontSave = "Don't save. A copy of your saves is in plugins\\LeonidaBuckMeLimit\\backups.";

void after_load(int64_t pocket, int64_t buckme)
{
    std::vector<Held> loads;
    bool unprotected, active, put_back;
    {
        std::lock_guard lock(g->mu);
        if (g->judged)
            return;
        // Until the money reads the same twice, a second apart, the load isn't over.
        if (GetTickCount64() - g->last_load < 3000 || pocket != g_tick.pocket || buckme != g_tick.buckme)
            return;
        g->judged = true;
        loads = g->loads;
        unprotected = g->load_unprotected;
        active = g->active;
        put_back = g->cfg.put_back;
    }
    const Judgement j = judge(loads, pocket, buckme);
    int64_t over = 0;
    for (const Held& h : loads)
        over = std::max(over, h.over());
    switch (j.verdict) {
    case Verdict::Fine:
        log_now(VISE_LOG_INFO, "after loading: pocket " + money(pocket) + ", BuckMe " + money(buckme) + ", as in the save");
        break;
    case Verdict::PutBack: {
        const std::string amount = money(j.pocket + j.buckme);
        if (!active || !put_back) {
            log_now(VISE_LOG_ERROR, "the game cut " + amount + " while loading; not put back (" +
                                        (active ? "put_back is off" : "the limits are not in place") + ")");
            toast("The game cut " + amount, kDontSave, true);
            break;
        }
        const bool a = give(kWallet, pocket, j.pocket), b = give(kBank, buckme, j.buckme), ok = a && b;
        log_now(ok ? VISE_LOG_WARN : VISE_LOG_ERROR,
                "the game cut " + money(j.pocket) + " (pocket) and " + money(j.buckme) + " (BuckMe) while loading; " + (ok ? "put back" : "putting it back FAILED"));
        if (ok)
            toast(amount + " put back", "The game cut it while loading your save.", false);
        else
            toast("The game cut " + amount, "It could not be put back. Don't save; use the backup.", true);
        break;
    }
    case Verdict::Ambiguous:
        log_now(VISE_LOG_ERROR, "money was cut while loading, but it is not clear whose; nothing put back");
        toast("Money was cut while loading", kDontSave, true);
        break;
    case Verdict::Unclear:
        log_now(over > 0 ? VISE_LOG_WARN : VISE_LOG_INFO,
                "after loading: pocket " + money(pocket) + ", BuckMe " + money(buckme) + "; the save's records don't match exactly");
        if (over > 0 && unprotected)
            toast("Check your money", "The raised limits were not in place when this save was loaded.", true);
        break;
    }
}

void second() // once a second
{
    Tick& t = g_tick;
    if (t.clock >= t.next_ini) {
        t.next_ini = t.clock + 2;
        std::error_code ec;
        const auto time = fs::last_write_time(ini_path(), ec);
        if (!ec && time != t.ini_time) {
            if (t.ini_time != fs::file_time_type{}) {
                Config c = parse_config(slurp(ini_path()));
                std::lock_guard lock(g->mu);
                use_config(std::move(c));
                t.room_checked = false;
            }
            t.ini_time = time;
        }
    }
    int64_t pocket = -1, buckme = -1;
    const bool playing = balances(pocket, buckme);
    int64_t mission = 1;
    if (playing && !native(kMission, {}, mission))
        mission = 1;
    bool active, odd, notices, foreign, pocket_foreign, opened = false, waiting;
    Caps caps, own;
    Config cfg;
    {
        std::lock_guard lock(g->mu);
        if (playing)
            opened = g->gate.look(buckme, (mission & 0xFF) != 0) && g->cfg.buckme && g->cfg.buckme_auto;
        waiting = g->cfg.buckme && g->cfg.buckme_auto && !g->gate.open;
        // Money in hand above a limit (switched off or lowered) raises that limit with it. BuckMe
        // is one sum here; its boxes are looked at when a save is read, before any cut.
        if (playing && pocket > kPocketVanilla && pocket <= kHardMax)
            g->keep.v[kPocket] = std::max(g->keep.v[kPocket], pocket);
        apply_all();
        active = g->active;
        odd = g->list_odd;
        foreign = g->check.foreign[kBox1];
        pocket_foreign = g->check.foreign[kPocket];
        caps = g->applied;
        cfg = g->cfg;
        own = wanted_caps(cfg, Caps{}, !waiting);
        notices = cfg.notices;
    }
    if (!playing) {
        t.play_since = -1;
        t.pocket = t.buckme = -1;
        return;
    }
    if (t.play_since < 0)
        t.play_since = t.clock;
    after_load(pocket, buckme);
    t.pocket = pocket;
    t.buckme = buckme;
    t.opened |= opened;
    if (t.clock - t.play_since < 6)
        return;

    if (!active) {
        if (t.blind_since < 0)
            t.blind_since = t.clock;
        if (!t.told_blind && t.clock - t.blind_since > 10) {
            t.told_blind = true;
            log_now(VISE_LOG_ERROR, odd ? "the limits are not raised: the game's list is not as known" : "the limits are not raised: the game's list was not found");
            toast("The limits are NOT raised", "Nothing was changed. Don't go above the game's own limits.", true);
        }
        return;
    }
    t.blind_since = -1;
    // Leonida Account fills the pocket up to this; it goes back to the game's own when it stops hearing it.
    if (t.clock >= t.next_said) {
        t.next_said = t.clock + 5;
        const std::string said = "{\"v\":1,\"pocket\":" + std::to_string(caps.pocket()) + "}";
        constexpr std::string_view name = "leonida_account.limits";
        g->host->emit_event(g->host->ctx, {name.data(), name.size()}, {said.data(), said.size()}, VISE_EVENT_EMIT_DEFERRED);
    }
    if (t.opened) {
        t.opened = false;
        t.room_checked = false;
        log_now(VISE_LOG_INFO, "BuckMe is in use: its limit is " + money(caps.box1()) + " now");
        if (t.waited && notices && !foreign)
            toast("BuckMe limit raised", "BuckMe now holds up to " + money(caps.box1()) + ".", false);
        t.waited = false;
    }
    if (!t.hello || t.told_blind) {
        t.hello = true;
        t.told_blind = false;
        t.waited = waiting;
        if (foreign) {
            log_now(VISE_LOG_WARN, "another mod sets BuckMe's limit (" + money(caps.box1()) + "): left as it is");
            toast("Another mod sets the BuckMe limit", "Use only one mod that raises it. This one changes nothing.", true);
        } else {
            const std::string line = "BuckMe " + (!cfg.buckme ? std::string("off") : waiting ? "waits for the story" : money(caps.box1())) +
                                     "  |  Pocket " + (cfg.pocket || pocket_foreign ? money(caps.pocket()) : std::string("off"));
            log_now(VISE_LOG_INFO, "active: " + line);
            if (notices)
                toast("Higher limits active", line, false);
        }
    }
    if (pocket > own.pocket() && t.warned_pocket < own.pocket()) {
        t.warned_pocket = own.pocket();
        toast("Pocket above its limit", money(pocket) + " held, limit " + money(own.pocket()) + ". Move the extra before removing this mod.", true);
    }
    // Over the limit the player has chosen: nothing is cut while the mod is here, but say it once.
    if (buckme > own.box1() + 1985000 && t.warned_buckme < own.box1()) {
        t.warned_buckme = own.box1();
        toast("BuckMe above its limit", money(buckme) + " held, limit " + money(own.box1()) + ". Move the extra before removing this mod.", true);
    }
    // Ask the game itself, once: is there really that much room in BuckMe?
    if (!t.room_checked) {
        t.room_checked = true;
        int64_t room = -1;
        if (!native(kBankRoom, {}, room) || room < 0)
            log_now(VISE_LOG_INFO, "BuckMe's room could not be asked now");
        else if (buckme == 0 && room == 0)
            log_now(VISE_LOG_INFO, "BuckMe has no box yet (it opens with the story)");
        else {
            const bool yes = room + buckme >= caps.box1();
            log_now(yes ? VISE_LOG_INFO : VISE_LOG_WARN, "the game says BuckMe holds " + money(buckme) + " and has room for " +
                                                             money(room) + (yes ? ": limit confirmed" : ": LESS than the limit set"));
            if (!yes)
                toast("BuckMe limit not confirmed", "The game reports less room than set. Keep to small amounts.", true);
        }
    }
}

void VISE_CALL on_tick(void*, double dt)
{
    if (stopping())
        return;
    g_tick.clock += dt > 0 && dt < 60 ? dt : 0;
    if (g_tick.clock < g_tick.next)
        return;
    g_tick.next = g_tick.clock + 1;
    try {
        if (!g->off.load(std::memory_order_acquire))
            second();
        std::deque<std::pair<vise_log_level_t, std::string>> events;
        {
            std::lock_guard lock(g->mu);
            events.swap(g->events);
        }
        for (const auto& [level, text] : events)
            log_now(level, text);
    } catch (...) {
    }
}

void VISE_CALL on_hud(void*, const vise_draw_api_v1* d)
{
    if (!d || !g || stopping())
        return;
    static ULONGLONG last = 0;
    const ULONGLONG now = GetTickCount64();
    const double dt = last && now - last < 500 ? double(now - last) / 1000 : 0;
    last = now;
    try {
        std::lock_guard lock(g->toast_mu);
        if (g->toasts.empty())
            return;
        Toast& t = g->toasts.front();
        t.left -= dt;
        if (t.left <= 0) {
            g->toasts.pop_front();
            return;
        }
        const float s = d->viewport_height / 1080.0f, pad = 16 * s;
        const float a = float(std::clamp(std::min(t.left / 0.4, 1.0), 0.0, 1.0));
        const vise_str_view_t title{t.title.data(), t.title.size()}, line{t.line.data(), t.line.size()};
        const bool px = d->size >= offsetof(vise_draw_api_v1, measure_text_px) + sizeof(void*) && d->draw_text_px && d->measure_text_px;
        float w1 = 0, h1 = 0, w2 = 0, h2 = 0;
        if (px) {
            d->measure_text_px(d->ctx, title, 24 * s, VISE_TEXT_WEIGHT_BOLD, &w1, &h1);
            d->measure_text_px(d->ctx, line, 19 * s, VISE_TEXT_WEIGHT_REGULAR, &w2, &h2);
        } else {
            d->measure_text(d->ctx, title, 1.3f * s, &w1, &h1);
            d->measure_text(d->ctx, line, 1.0f * s, &w2, &h2);
        }
        const float w = std::max(w1, w2) + pad * 2 + 6 * s, h = h1 + h2 + pad * 2 + 6 * s;
        const float x = d->viewport_width - w - 40 * s, y = 40 * s;
        d->draw_rect(d->ctx, x, y, w, h, 0.05f, 0.05f, 0.08f, 0.88f * a, 8 * s);
        if (t.warning)
            d->draw_rect(d->ctx, x, y, 6 * s, h, 1.0f, 0.55f, 0.15f, a, 3 * s);
        else
            d->draw_rect(d->ctx, x, y, 6 * s, h, 0.35f, 0.85f, 0.55f, a, 3 * s);
        const float tx = x + pad + 6 * s, ty = y + pad;
        if (px) {
            d->draw_text_px(d->ctx, tx, ty, title, 24 * s, VISE_TEXT_WEIGHT_BOLD, 1, 1, 1, a, VISE_TEXT_ALIGN_LEFT);
            d->draw_text_px(d->ctx, tx, ty + h1 + 6 * s, line, 19 * s, VISE_TEXT_WEIGHT_REGULAR, 0.86f, 0.86f, 0.9f, a, VISE_TEXT_ALIGN_LEFT);
        } else {
            d->draw_text(d->ctx, tx, ty, title, 1.3f * s, 1, 1, 1, a, VISE_TEXT_ALIGN_LEFT);
            d->draw_text(d->ctx, tx, ty + h1 + 6 * s, line, 1.0f * s, 0.86f, 0.86f, 0.9f, a, VISE_TEXT_ALIGN_LEFT);
        }
    } catch (...) {
    }
}

template <size_t N>
bool hook(uint64_t at, void* detour, void** original, const uint8_t (&bytes)[N], const char* what)
{
    vise_hook_desc_v1 d{};
    d.size = sizeof d;
    d.target_rva = at;
    d.detour = detour;
    d.original = original;
    d.expected = bytes;
    d.expected_len = N;
    vise_handle_t handle{};
    vise_status_t st = VISE_ERR_UNAVAILABLE;
    for (int i = 0; i < 5 && st == VISE_ERR_UNAVAILABLE; ++i) {
        if (i)
            Sleep(20);
        st = g->host->register_hook(g->host->ctx, &d, &handle);
    }
    log_now(st == VISE_OK ? VISE_LOG_INFO : VISE_LOG_ERROR,
            std::string("hook ") + what + ": " + vise_status_name(st));
    return st == VISE_OK;
}

vise_status_t start(const vise_host_api_v1* host)
{
    g->host = host;
    HMODULE self = nullptr;
    wchar_t path[2048];
    if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                            reinterpret_cast<LPCWSTR>(&start), &self))
        return VISE_ERR_INTERNAL;
    const DWORD n = GetModuleFileNameW(self, path, 2048);
    if (!n || n >= 2048)
        return VISE_ERR_INTERNAL;
    std::error_code ec;
    const fs::path plugins = fs::path(path).parent_path();
    if (fs::exists(plugins / L"LeonidaLimits.asi", ec)) {
        log_now(VISE_LOG_WARN, "Leonida Limits is installed and raises BuckMe already: this plugin does nothing");
        return VISE_ERR_NOT_SUPPORTED;
    }
    g->dir = plugins / L"LeonidaBuckMeLimit";
    fs::create_directories(g->dir, ec);
    if (!fs::exists(ini_path(), ec)) {
        std::ofstream f(ini_path(), std::ios::binary);
        f << kDefaultIni;
    }
    {
        std::lock_guard lock(g->mu);
        use_config(parse_config(slurp(ini_path())));
    }

    vise_target_image_info_v1 image{};
    image.size = sizeof image;
    const bool known = host->target_image(host->ctx, &image) == VISE_OK;
    char seen[96];
    std::snprintf(seen, sizeof seen, "game file: build 0x%08X, %llu bytes", unsigned(image.coff_timestamp), (unsigned long long)image.image_size);
    log_now(VISE_LOG_INFO, seen);
    if (!known || image.coff_timestamp != kBuildStamp || image.image_size < kImageAtLeast) {
        g->off.store(true, std::memory_order_release);
        log_now(VISE_LOG_ERROR, "this is not GTA VI 1.0.2.1: the limits are not raised");
    } else {
        g->image = image.base_address;
        int32_t hooks = 0;
        host->query_capability(host->ctx, {"hooks", 5}, &hooks);
        // Without both load hooks a raised balance isn't safe, so then nothing is raised at all.
        if (!hooks || !hook(kLoadV2, reinterpret_cast<void*>(&load_v2_hook), reinterpret_cast<void**>(&g_load_v2), kLoadV2Bytes, "save load (new)") ||
            !hook(kLoadV1, reinterpret_cast<void*>(&load_v1_hook), reinterpret_cast<void**>(&g_load_v1), kLoadV1Bytes, "save load (old)")) {
            g->off.store(true, std::memory_order_release);
            log_now(VISE_LOG_ERROR, "the save load could not be hooked: the limits are not raised");
        }
    }
    const bool off = g->off.load(std::memory_order_acquire);

    vise_handle_t tick{}, hud{};
    if (const vise_status_t st = host->register_tick(host->ctx, on_tick, nullptr, &tick); st != VISE_OK)
        return st;
    host->register_hud(host->ctx, on_hud, nullptr, &hud);
    if (off) // most likely a game update: say it before a save is loaded, as loading is what cuts the money
        toast("The limits are NOT raised", "They don't work with this version of the game. Over the game's own limits? Don't load that save yet.", true, 45);
    else if (HANDLE t = CreateThread(nullptr, 0, early, nullptr, 0, nullptr))
        CloseHandle(t);
    g->worker = CreateThread(nullptr, 0, worker, nullptr, 0, nullptr);
    log_now(VISE_LOG_INFO, std::string(kName) + " " + kVersion + (off ? " loaded, but switched off" : " ready"));
    return VISE_OK;
}

} // namespace

VISE_PLUGIN_ENTRY(const vise_host_api_v1* host, vise_plugin_info_v1* info)
{
    if (!vise_host_compatible(host) || !info)
        return VISE_ERR_ABI_MISMATCH;
    *info = {sizeof *info, VISE_ABI_MAJOR, VISE_ABI_MINOR, {kName, std::strlen(kName)}, {kVersion, std::strlen(kVersion)}, {"Wnonymoux", 9}};
    if (g)
        return VISE_ERR_ALREADY_REGISTERED;
    try {
        g = new State;
        return start(host);
    } catch (...) {
        return VISE_ERR_INTERNAL;
    }
}

// The limit is left as it is: putting the game's own back here could cut money.
VISE_PLUGIN_SHUTDOWN(const vise_host_api_v1* host)
{
    (void)host;
    if (!g)
        return;
    g->stop.store(true, std::memory_order_release);
    if (g->worker) {
        WaitForSingleObject(g->worker, 3000);
        CloseHandle(g->worker);
        g->worker = nullptr;
    }
}
