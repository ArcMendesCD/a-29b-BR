// A29B_sync.dll (by Pipo): shares numbers between the players in one A-29B.
//
// It adds one cockpit device class, "A29B::avSyncDevice": a normal avLuaDevice plus a cockpit::avSyncable, the class that
// DCS itself uses to synchronise the crew. The data goes through the DCS session: this DLL opens no connection.
//
// The Lua script of the device writes, while it loads, the param SYNC_CONFIG = "NAME,min,max,steps|NAME,...". For each NAME:
//   SYNC_<NAME>_TX   shared value. Written by Lua: a new value is sent to the other players. A received value is written here too
//   SYNC_<NAME>_RX   last value received
//   SYNC_<NAME>_N    how many values were received
// SYNC_STATE: 0 = not available, 1 = ready.
//
// The classes are not documented. The DLL compares them with what it expects and, if something is different, the device works
// as a plain avLuaDevice and SYNC_STATE stays 0.
//
// The device registration and the use of avSyncable follow sync_device.cpp of https://github.com/pschiel/opsdcs
// (MIT License, Copyright (c) 2024-2026 pschiel, see SYNC/LICENSE-opsdcs.txt).

#include <windows.h>
#include <cmath>
#include <cstdarg>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>

namespace {

using u8 = std::uint8_t;
using u32 = std::uint32_t;

constexpr char DEVICE_NAME[] = "class A29B::avSyncDevice";
constexpr int MAX_VALUES = 96;
constexpr std::size_t DEVICE_SPACE = 0x400;     // avLuaDevice is 0xC0 in DCS 2.9.34: room for it to grow
constexpr std::size_t SYNCABLE_SPACE = 0x80;    // avSyncable is 0x10
constexpr std::size_t TYPE_KEY = 0x10;
constexpr int SLOTS = 16;
enum { SLOT_DELETE = 1, SLOT_UPDATE = 6, SLOT_COCKPIT_EVENT = 5, SLOT_POST_INITIALIZE = 7, SLOT_NET_STREAM = 12 };

// std::function<void(u32, float)> as the Microsoft library stores it: 7 words of space and a pointer to the callable.
// The callable is one of our static objects, so nothing is allocated or freed by the other side.
struct Callable { const void* const* vtable; void* device; u32 index; };
struct Function { void* space[7]; Callable* callable; };
static_assert(sizeof(Function) == 64, "size of the Microsoft std::function");

// Factory of the DCS object registry
struct Identifier { void* token; };
struct Node { Node* next; Node* previous; void* token; };
struct Factory { const void* const* vtable; u32 references; u32 padding; Node* sentinel; std::uint64_t count; };
static_assert(sizeof(Factory) == 0x20, "size of Common::Factory");

struct Value {
    char name[48];
    void *tx, *rx, *n;
    double sent;
    double received;
    u32 count, shown;
    Callable callable;
};

struct Extension {
    alignas(16) u8 sync[SYNCABLE_SPACE];
    bool active;            // avSyncable built and vtable replaced
    int values;
    Value value[MAX_VALUES];
};

struct Object { alignas(16) u8 device[DEVICE_SPACE]; Extension ext; };
Extension& ext(void* device) { return reinterpret_cast<Object*>(device)->ext; }

// Functions of DCS ------------------------------------------------------------------------------------------------------

struct Dcs {
    void* (*identifier_construct)(Identifier*, const char*);
    void (*factory_add_identifier)(Factory*, const Identifier*);
    void (*factory_remove_identifier)(Factory*, const Identifier*);
    void (*get_registry)(void**);
    void (*registry_add)(void*, Factory*);
    void (*registry_remove)(void*, Factory*);
    void (*log)(const char*, int, const char*);

    void* (*device_construct)(void*);
    void (*device_destruct)(void*);

    void* (*sync_construct)(void*);
    void (*sync_destruct)(void*);
    void (*sync_add_entity)(void*, u32, float, float, u32, Function*);
    void (*sync_update_entity)(void*, u32, float, bool);
    bool (*sync_net)(void*, u8, u8, void*);
    void (*sync_events)(void*, const void*, const void*);
    void (*sync_listen)(void*);
    void (*sync_ready)(void*);
    unsigned (*sync_seat)();

    void* (*param)(const char*);
    bool (*param_number)(const void*, double&, bool);
    bool (*param_string)(const void*, char*, unsigned);
    void (*param_set)(void*, double);

    // the functions expected in the vtable of avLuaDevice
    void *slot_update, *slot_event, *slot_post, *slot_net;
} dcs;

bool have_device, have_sync, registered;

void say(const char* format, ...)
{
    if (!dcs.log) return;
    char text[300];
    va_list args;
    va_start(args, format);
    std::vsnprintf(text, sizeof(text), format, args);
    va_end(args);
    dcs.log("A-29B SYNC", 1 << 6, text);
}

template <typename T> bool find(T& function, HMODULE module, const char* name)
{
    function = module ? reinterpret_cast<T>(reinterpret_cast<void*>(GetProcAddress(module, name))) : nullptr;
    if (!function) say("not found in this DCS: %s", name);
    return function != nullptr;
}

void resolve()
{
    HMODULE core = GetModuleHandleW(L"edCore.dll"), cockpit = GetModuleHandleW(L"CockpitBase.dll");
    if (core) find(dcs.log, core, "ed_log");
    bool ok = core && cockpit;
    ok = find(dcs.identifier_construct, core, "??0Identifier@Common@@QEAA@PEBD@Z") && ok;
    ok = find(dcs.factory_add_identifier, core, "?addIdentifier@Factory@Common@@QEAAXAEBVIdentifier@2@@Z") && ok;
    ok = find(dcs.factory_remove_identifier, core, "?removeIdentifier@Factory@Common@@QEAAXAEBVIdentifier@2@@Z") && ok;
    ok = find(dcs.get_registry, core, "?getRegistry@@YAXPEAPEAVFactoryManager@Common@@@Z") && ok;
    ok = find(dcs.registry_add, core, "?addFactory@FactoryManager@Common@@IEAAXPEAVFactory@2@@Z") && ok;
    ok = find(dcs.registry_remove, core, "?removeFactory@FactoryManager@Common@@QEAAXPEAVFactory@2@@Z") && ok;
    ok = find(dcs.device_construct, cockpit, "??0avLuaDevice@cockpit@@QEAA@XZ") && ok;
    ok = find(dcs.device_destruct, cockpit, "??1avLuaDevice@cockpit@@UEAA@XZ") && ok;
    have_device = ok;

    ok = find(dcs.sync_construct, cockpit, "??0avSyncable@cockpit@@QEAA@XZ") && ok;
    ok = find(dcs.sync_destruct, cockpit, "??1avSyncable@cockpit@@UEAA@XZ") && ok;
    ok = find(dcs.sync_add_entity, cockpit, "?add_entity@avSyncable@cockpit@@QEAAXIMMIV?$function@$$A6AXIM@Z@std@@@Z") && ok;
    ok = find(dcs.sync_update_entity, cockpit, "?update_entity@avSyncable@cockpit@@QEAAXIM_N@Z") && ok;
    ok = find(dcs.sync_net, cockpit, "?net_sync@avSyncable@cockpit@@QEAA_NEEAEAVStream@Mail@@@Z") && ok;
    ok = find(dcs.sync_events, cockpit, "?handle_connect_events@avSyncable@cockpit@@QEAAXAEBV?$basic_string@D@ed@@AEBV?$HeapVector@UDynamicParam@Graphics@@@@@Z") && ok;
    ok = find(dcs.sync_listen, cockpit, "?listen_multicrew_events@avSyncable@cockpit@@SAXPEAVavDevice@2@@Z") && ok;
    ok = find(dcs.sync_ready, cockpit, "?ready_to_sync@avSyncable@cockpit@@QEAAXXZ") && ok;
    ok = find(dcs.sync_seat, cockpit, "?num_slot@avSyncable@cockpit@@SAIXZ") && ok;
    ok = find(dcs.param, cockpit, "ed_cockpit_get_parameter_handle") && ok;
    ok = find(dcs.param_number, cockpit, "ed_cockpit_parameter_value_to_number") && ok;
    ok = find(dcs.param_string, cockpit, "ed_cockpit_parameter_value_to_string") && ok;
    ok = find(dcs.param_set, cockpit, "ed_cockpit_update_parameter_with_number") && ok;
    ok = find(dcs.slot_update, cockpit, "?update@avLuaDevice@cockpit@@UEAAXXZ") && ok;
    ok = find(dcs.slot_event, cockpit, "?OnCockpitEvent@avLuaDevice@cockpit@@UEAAXAEBV?$basic_string@D@ed@@AEBV?$HeapVector@UDynamicParam@Graphics@@@@@Z") && ok;
    ok = find(dcs.slot_post, cockpit, "?post_initialize@avDevice@cockpit@@UEAAXXZ") && ok;
    ok = find(dcs.slot_net, cockpit, "?NetCrewMemberUpdateStream@avDevice@cockpit@@UEAA_NEEAEAVStream@Mail@@@Z") && ok;
    have_sync = ok;
}

double number(void* param)
{
    double value = 0;
    return param && dcs.param_number(param, value, false) && std::isfinite(value) ? value : 0;
}

void set(void* param, double value) { if (param) dcs.param_set(param, value); }

// Callable given to DCS for each value: vtable of std::_Func_base ---------------------------------------------------------

void* callable_same(Callable* self, void*) { return self; }     // copy and move: the static object serves everybody
void callable_call(Callable* self, u32*, float* value)
{
    Value& v = ext(self->device).value[self->index];
    if (!std::isfinite(*value)) return;
    v.received = *value;
    v.count++;
}
const void* callable_type(const Callable*) { return nullptr; }
void callable_delete(Callable*, bool) {}
const void* callable_get(const Callable*) { return nullptr; }
const void* const CALLABLE_VTABLE[] = {
    reinterpret_cast<void*>(&callable_same), reinterpret_cast<void*>(&callable_same), reinterpret_cast<void*>(&callable_call),
    reinterpret_cast<void*>(&callable_type), reinterpret_cast<void*>(&callable_delete), reinterpret_cast<void*>(&callable_get)};

// Device ----------------------------------------------------------------------------------------------------------------

void* new_vtable[SLOTS + 1];        // [0] is the type information that comes before the functions
void* const* old_vtable;

void*& vtable_of(void* device) { return *static_cast<void**>(device); }

void configure(void* device)
{
    Extension& e = ext(device);
    char text[8192] = "";
    if (!dcs.param_string(dcs.param("SYNC_CONFIG"), text, sizeof(text) - 1)) text[0] = 0;
    for (char* part = text; part && *part && e.values < MAX_VALUES;) {
        char* next = std::strchr(part, '|');
        if (next) *next++ = 0;
        Value& v = e.value[e.values];
        float low = 0, high = 0;
        unsigned steps = 0;
        if (std::sscanf(part, "%47[^,],%f,%f,%u", v.name, &low, &high, &steps) == 4 && low < high && steps >= 2) {
            char name[80];
            std::snprintf(name, sizeof(name), "SYNC_%s_TX", v.name); v.tx = dcs.param(name);
            std::snprintf(name, sizeof(name), "SYNC_%s_RX", v.name); v.rx = dcs.param(name);
            std::snprintf(name, sizeof(name), "SYNC_%s_N", v.name); v.n = dcs.param(name);
            v.sent = number(v.tx);
            v.callable = {CALLABLE_VTABLE, device, static_cast<u32>(e.values)};
            Function function = {{}, &v.callable};
            dcs.sync_add_entity(e.sync, e.values + 1, low, high, steps, &function);
            dcs.sync_update_entity(e.sync, e.values + 1, static_cast<float>(v.sent), true);
            e.values++;
        } else {
            say("wrong entry in SYNC_CONFIG: %s", part);
        }
        part = next;
    }
}

void device_post_initialize(void* device)
{
    reinterpret_cast<void (*)(void*)>(old_vtable[SLOT_POST_INITIALIZE])(device);
    Extension& e = ext(device);
    configure(device);
    dcs.sync_listen(device);
    dcs.sync_ready(e.sync);
    set(dcs.param("SYNC_STATE"), 1);
    say("ready: %d values, seat %u", e.values, dcs.sync_seat());
}

void device_cockpit_event(void* device, const void* name, const void* params)
{
    dcs.sync_events(ext(device).sync, name, params);
    reinterpret_cast<void (*)(void*, const void*, const void*)>(old_vtable[SLOT_COCKPIT_EVENT])(device, name, params);
}

void device_update(void* device)
{
    Extension& e = ext(device);
    for (int i = 0; i < e.values; i++) {        // received values first, so that Lua sees them in this update
        Value& v = e.value[i];
        if (v.count != v.shown) {
            v.shown = v.count;
            v.sent = v.received;                // it came from the others: do not send it back
            set(v.tx, v.received);
            set(v.rx, v.received);
            set(v.n, v.count);
        }
    }
    reinterpret_cast<void (*)(void*)>(old_vtable[SLOT_UPDATE])(device);
    for (int i = 0; i < e.values; i++) {
        Value& v = e.value[i];
        double value = number(v.tx);
        if (value != v.sent) {
            v.sent = value;
            dcs.sync_update_entity(e.sync, i + 1, static_cast<float>(value), false);
        }
    }
}

bool device_net_stream(void* device, u8 player, u8 flag, void* stream)
{
    return dcs.sync_net(ext(device).sync, player, flag, stream);
}

// DCS closes the cockpit with this function and not with factory_destroy(): it ends the object and gives the memory to
// free() of ucrtbase.dll. So the memory must come from malloc() of the same library, see factory_create().
void* device_delete(void* device, unsigned flags)
{
    Extension& e = ext(device);
    if (e.active) dcs.sync_destruct(e.sync);
    e.active = false;
    vtable_of(device) = const_cast<void**>(old_vtable);
    return reinterpret_cast<void* (*)(void*, unsigned)>(old_vtable[SLOT_DELETE])(device, flags);
}

// Replaces five functions of this device only. False if the class is not the expected one.
bool hook(void* device)
{
    void* const* vtable = static_cast<void* const*>(vtable_of(device));
    if (vtable[SLOT_UPDATE] != dcs.slot_update || vtable[SLOT_COCKPIT_EVENT] != dcs.slot_event ||
        vtable[SLOT_POST_INITIALIZE] != dcs.slot_post || vtable[SLOT_NET_STREAM] != dcs.slot_net) return false;
    if (!old_vtable) {
        std::memcpy(new_vtable, vtable - 1, sizeof(new_vtable));
        new_vtable[1 + SLOT_DELETE] = reinterpret_cast<void*>(&device_delete);
        new_vtable[1 + SLOT_UPDATE] = reinterpret_cast<void*>(&device_update);
        new_vtable[1 + SLOT_COCKPIT_EVENT] = reinterpret_cast<void*>(&device_cockpit_event);
        new_vtable[1 + SLOT_POST_INITIALIZE] = reinterpret_cast<void*>(&device_post_initialize);
        new_vtable[1 + SLOT_NET_STREAM] = reinterpret_cast<void*>(&device_net_stream);
        old_vtable = vtable;
    }
    vtable_of(device) = &new_vtable[1];
    return true;
}

// Factory ---------------------------------------------------------------------------------------------------------------

void factory_release(Factory*) {}
void* factory_delete(Factory* self, unsigned) { return self; }

void* factory_create(Factory*, const Identifier* identifier)
{
    void* device = std::malloc(sizeof(Object));     // 16 byte alignment, and DCS releases it with free()
    if (!device) return nullptr;
    std::memset(device, 0, sizeof(Object));
    dcs.device_construct(device);
    if (identifier) std::memcpy(static_cast<u8*>(device) + TYPE_KEY, identifier, sizeof(*identifier));
    Extension& e = ext(device);
    if (have_sync && hook(device)) {
        dcs.sync_construct(e.sync);
        e.active = true;
    } else {
        say("off: this DCS version is different, the players are not synchronised");
    }
    return device;
}

void factory_destroy(Factory*, void* device)
{
    if (!device) return;
    Extension& e = ext(device);
    if (e.active) {
        dcs.sync_destruct(e.sync);
        vtable_of(device) = const_cast<void**>(old_vtable);
    }
    dcs.device_destruct(device);
    std::free(device);
}

const void* const FACTORY_VTABLE[] = {
    reinterpret_cast<void*>(&factory_release), reinterpret_cast<void*>(&factory_delete),
    reinterpret_cast<void*>(&factory_create), reinterpret_cast<void*>(&factory_destroy)};
Factory factory = {FACTORY_VTABLE, 0, 0, nullptr, 0};
Identifier identifier;
Node sentinel;

void register_device()
{
    resolve();
    if (!have_device) return;
    void* registry = nullptr;
    dcs.get_registry(&registry);
    if (!registry) return;
    dcs.identifier_construct(&identifier, DEVICE_NAME);
    sentinel.next = sentinel.previous = &sentinel;
    factory.sentinel = &sentinel;
    dcs.factory_add_identifier(&factory, &identifier);
    dcs.registry_add(registry, &factory);
    registered = true;
    say("loaded");
}

void unregister_device()
{
    if (!registered) return;
    void* registry = nullptr;
    dcs.get_registry(&registry);
    if (registry) dcs.registry_remove(registry, &factory);
    dcs.factory_remove_identifier(&factory, &identifier);
    registered = false;
}

} // namespace

BOOL APIENTRY DllMain(HMODULE, DWORD reason, LPVOID process_ends)
{
    // entry.lua lists this DLL after avSimplest.dll, which needs edCore.dll and CockpitBase.dll: both are loaded by now
    if (reason == DLL_PROCESS_ATTACH) register_device();
    else if (reason == DLL_PROCESS_DETACH && !process_ends) unregister_device();
    return TRUE;
}
