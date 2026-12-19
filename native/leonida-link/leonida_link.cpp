// Leonida Link: lets a native game plugin (such as Vice Living) pay from a Leonida Account.
//
// Leonida Account is a VISE Luau script. Native plugins that are not VISE plugins (Vice Living
// is a ViceHook plugin) can't reach Luau directly. This small VISE plugin sits between them:
//
//   Vice Living  --LeonidaLink_Ask()-->  leonida-link.asi  --"leonida.link.ask"-->  Luau
//   Vice Living  <-------- result -----  leonida-link.asi  <-"leonida.link.answer"-- Luau
//
// VISE delivers events at once when they are sent on the game's script thread during a script
// tick, which is where Vice Living's purchases run. So the answer is normally back before
// LeonidaLink_Ask() returns. If it isn't (called from another thread, or the Leonida script is
// not loaded), LeonidaLink_Ask() returns -1 ("no answer") and the caller pays as it did before.
// A payment answered too late is given back to the account at once (see on_answer).
//
// Exported for other plugins (look it up with GetModuleHandleW(L"leonida-link.asi") and
// GetProcAddress, every time: a mod reload can unload it):
//
//   int LeonidaLink_Ask(int op, long long amount, const char* label, long long* balance)
//     op 1 = balance: *balance = the playing character's Leonida balance.
//     op 2 = pay: take `amount` from the playing character's account; *balance = what is left.
//     label: what the money is for (shown in the account's notice), may be NULL.
//   Returns 1 done, 0 refused (no account, not enough money, save failed; *balance still set
//   when known, else 0), -1 no answer (Leonida Account not running, or not on the script thread).
//
//   int LeonidaLink_Version(void)   -> 1
//
// MIT License, part of Leonida Account (https://github.com/wnonymoux-rgb/leonida-account).

#include "sdk/vise.h"

#include <cstddef>
#include <cstdio>
#include <cstdlib>
#include <cstring>

#ifdef _WIN32
#define LINK_EXPORT extern "C" __declspec(dllexport)
#else
#define LINK_EXPORT extern "C" __attribute__((visibility("default")))
#endif

namespace {

constexpr const char* kAsk = "leonida.link.ask";
constexpr const char* kAnswer = "leonida.link.answer";
constexpr const char* kGiveBack = "leonida.link.giveback";
constexpr int kOpBalance = 1;
constexpr int kOpPay = 2;

const vise_host_api_v1* g_host = nullptr;
vise_handle_t g_sub{};
long long g_nextId = 1;
long long g_waiting = 0;  // id of the ask being answered right now, 0 none

struct Answer {
    bool got = false;
    bool ok = false;
    long long balance = 0;
};
Answer g_answer;

vise_str_view_t view(const char* s) { return vise_str_view_t{s, std::strlen(s)}; }

void log(vise_log_level_t level, const char* text)
{
    if (g_host && g_host->log) g_host->log(g_host->ctx, level, view(text));
}

// The value after "key": in a small flat JSON object, or nullptr. Enough for the answers the
// Luau script sends ({"id":5,"ok":true,"balance":1200,"op":2}, keys in any order).
const char* field(const char* json, size_t len, const char* key)
{
    char pattern[32];
    const int n = std::snprintf(pattern, sizeof(pattern), "\"%s\"", key);
    if (n <= 0 || static_cast<size_t>(n) >= sizeof(pattern)) return nullptr;
    const char* end = json + len;
    for (const char* p = json; p + n <= end; ++p) {
        if (std::memcmp(p, pattern, static_cast<size_t>(n)) != 0) continue;
        const char* v = p + n;
        while (v < end && (*v == ' ' || *v == ':')) ++v;
        return v < end ? v : nullptr;
    }
    return nullptr;
}

// A JSON number as a whole number (Luau may write 1200 or 1200.0 or 1.2e3).
bool number(const char* json, size_t len, const char* key, long long* out)
{
    const char* v = field(json, len, key);
    if (!v) return false;
    char buf[40];
    size_t i = 0;
    while (i + 1 < sizeof(buf) && v + i < json + len &&
           (std::strchr("+-.0123456789eE", v[i]) != nullptr) && v[i] != '\0') {
        buf[i] = v[i];
        ++i;
    }
    buf[i] = '\0';
    if (i == 0) return false;
    char* stop = nullptr;
    const double d = std::strtod(buf, &stop);
    if (stop == buf) return false;
    *out = static_cast<long long>(d < 0 ? d - 0.5 : d + 0.5);
    return true;
}

bool boolean(const char* json, size_t len, const char* key)
{
    const char* v = field(json, len, key);
    return v && json + len - v >= 4 && std::memcmp(v, "true", 4) == 0;
}

void emit(const char* name, const char* payload)
{
    if (!g_host || !g_host->emit_event) return;
    g_host->emit_event(g_host->ctx, view(name), view(payload), VISE_EVENT_EMIT_EXCLUDE_SELF);
}

void VISE_CALL on_answer(void*, vise_str_view_t, vise_str_view_t payload)
{
    if (!payload.data || payload.len == 0) return;
    long long id = 0;
    if (!number(payload.data, payload.len, "id", &id) || id <= 0) return;
    const bool ok = boolean(payload.data, payload.len, "ok");
    long long balance = 0;
    number(payload.data, payload.len, "balance", &balance);
    if (id == g_waiting) {
        g_answer.got = true;
        g_answer.ok = ok;
        g_answer.balance = balance;
        return;
    }
    // An answer nobody waits for any more. If it was a payment that went through, the caller
    // has already told the player it failed: give the money back to the account.
    long long op = 0;
    number(payload.data, payload.len, "op", &op);
    if (ok && op == kOpPay) {
        char buf[64];
        std::snprintf(buf, sizeof(buf), "{\"id\":%lld}", id);
        emit(kGiveBack, buf);
        log(VISE_LOG_WARN, "[leonida-link] a payment was answered too late: given back to the account");
    }
}

// JSON string body for the label: plain printable ASCII only, quotes and backslashes dropped.
void cleanLabel(const char* in, char* out, size_t size)
{
    size_t j = 0;
    for (size_t i = 0; in && in[i] && j + 1 < size; ++i) {
        const unsigned char c = static_cast<unsigned char>(in[i]);
        if (c < 0x20 || c > 0x7E || c == '"' || c == '\\') continue;
        out[j++] = static_cast<char>(c);
    }
    out[j] = '\0';
}

}  // namespace

LINK_EXPORT int LeonidaLink_Version(void) { return 1; }

LINK_EXPORT int LeonidaLink_Ask(int op, long long amount, const char* label, long long* balance)
{
    if (balance) *balance = 0;
    if (!g_host || !g_host->emit_event || g_waiting != 0) return -1;
    if (op != kOpBalance && op != kOpPay) return 0;
    if (op == kOpPay && amount <= 0) return 0;

    char what[96];
    cleanLabel(label, what, sizeof(what));
    const long long id = g_nextId++;
    char payload[256];
    std::snprintf(payload, sizeof(payload), "{\"id\":%lld,\"op\":%d,\"amount\":%lld,\"label\":\"%s\"}", id, op,
                  op == kOpPay ? amount : 0LL, what);

    g_answer = Answer{};
    g_waiting = id;
    emit(kAsk, payload);  // answered right here when on the script thread
    g_waiting = 0;

    if (!g_answer.got) return -1;
    if (balance) *balance = g_answer.balance;
    return g_answer.ok ? 1 : 0;
}

VISE_PLUGIN_ENTRY(const vise_host_api_v1* host, vise_plugin_info_v1* info)
{
    // The event bus came in ABI 1.3: ask no more than that.
    if (!host || !info || host->abi_major != VISE_ABI_MAJOR || host->abi_minor < 3 ||
        host->size < offsetof(vise_host_api_v1, emit_event) + sizeof(host->emit_event) || !host->log ||
        !host->subscribe_event || !host->unsubscribe_event || !host->emit_event)
        return VISE_ERR_ABI_MISMATCH;
    if (g_host) return VISE_ERR_ALREADY_REGISTERED;
    const vise_status_t st = host->subscribe_event(host->ctx, view(kAnswer), on_answer, nullptr, &g_sub);
    if (st != VISE_OK) return st;
    info->size = sizeof(*info);
    info->abi_major = VISE_ABI_MAJOR;
    info->abi_minor = 3;
    info->name = view("leonida-link");
    info->version = view("1.0.0");
    info->author = view("Leonida Account");
    g_host = host;
    log(VISE_LOG_INFO, "[leonida-link] ready: Vice Living and other plugins can pay from Leonida Account");
    return VISE_OK;
}

VISE_PLUGIN_SHUTDOWN(const vise_host_api_v1* host)
{
    if (!g_host || host != g_host) return;
    host->unsubscribe_event(host->ctx, g_sub);
    g_host = nullptr;
}
