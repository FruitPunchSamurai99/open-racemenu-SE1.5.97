/* bridge_v10.c — embedded SKEE 0.5.0 -> 0.4.16 compatibility bridge.
 *
 * Compiled with zig cc -target x86_64-windows-gnu -shared -nostdlib, then
 * embedded into OpenRaceMenu.dll as the .ormv10 section by build/build_pack.py.
 * No CRT, no imports: everything is computed at runtime from the map object,
 * skee64's stored bases, and OpenRaceMenu's own IAT (for logging).
 *
 * All skee64/skyrim offsets are VERIFIED constants for:
 *   skee64.dll 0.4.16  md5 6df8589175031c701b7fc5d2befa9f4a
 *   SkyrimSE.exe 1.5.97 (delta targets as used by skee64 itself)
 */
typedef unsigned char u8;
typedef unsigned short u16;
typedef unsigned int u32;
typedef unsigned long long u64;

#include "thunks.h"

/* ---- verified constants (see TECHNICAL.md, and verify/reference/ batteries) ---- */
#define SKEE_MAP_VTABLE_RVA     0x172E00
#define SKEE_MAP_QUERY_RVA      0x43680
#define SKEE_CONTAINER_VT_RVA   0x171610
#define SKEE_GMORPH_RVA         0x1CAB10   /* FaceMorphInterface g_morphInterface */
#define SKEE_SKYRIM_BASE_SLOT   0x1CAA10   /* skee64 stores skyrim.exe base here   */
#define SKEE_ALLOC_RVA          0xFE174    /* operator new(size)                   */
#define SKEE_CTOR_RVA           0x66080    /* PresetData::PresetData               */
#define SKEE_LOADJSON_RVA       0x661E0    /* FaceMorphInterface::LoadJsonPreset   */
#define SKEE_LOADBIN_RVA        0x693E0    /* FaceMorphInterface::LoadBinaryPreset */
#define SKEE_APPLY_RVA          0x5B340    /* FaceMorphInterface::ApplyPresetData  */
#define SKY_TINTASSIGN_DELTA    0xC28BF0   /* BSFixedString assign (skyrim base)   */
#define SKY_REFRESH_DELTA       0x693110   /* Actor refresh (skyrim base)          */
#define ORM_BRIDGE_PREFERRED    0x180000000ULL

/* ORM IAT slot RVAs — the REAL IAT (DataDirectory[12], bound by the loader at
   DLL load). v10.0/v10.1-a used the Import NAME table (OriginalFirstThunk)
   RVAs by mistake: those stay unbound RVA integers at runtime, so calling
   through them jumps into data -> CTD at the first log write. Verified by
   walking KERNEL32's FirstThunk chain parallel to its name table. */
#define IAT_SETFILEPOINTEREX    0x1cb010
#define IAT_WRITEFILE           0x1cb3a0
#define IAT_CREATEFILEW         0x1cb3b0
#define IAT_CLOSEHANDLE         0x1cb3e0

/* reloc scratch area: builder finds the array by its 8-marker initializer,
   writes {count, rva...} into it, and stores the array's RVA into
   g_reloc_table_rva (replacing the sentinel). The runtime NEVER scans:
   v10.0's 64KB marker scan read past the end of the mapped image (section
   is only 0xA000) and crashed the game at the main menu. */
#define RELOC_MARKER            0x5E10C0DEB0A11CA7ULL   /* builder-side locator only */
#define RELOC_MAX               400
#define BRIDGE_SECTION_SIZE     0xA000
#define RELOC_RVA_SENTINEL      0x1F0CAFE0D15EA5E5ULL

/* builder patches this with the RVA of g_reloc_area inside .ormv10 */
__attribute__((used)) u64 g_reloc_table_rva = RELOC_RVA_SENTINEL;

/* ---- state ---- */
volatile int g_installed = 0;
static volatile int g_installing = 0;
u64 g_orm_base = 0, g_orm_end = 0;
u64 g_skee_base = 0, g_skyrim_base = 0;
u64 g_orig_override = 0, g_orig_nitransform = 0, g_orig_bodymorph = 0, g_orig_overlay = 0;

/* status strings the dead error-string sites get repointed to (builder scans
   the image for these texts and rewrites the lea+len pairs in ORM .text) */
const char g_str_exchange[] = "v10 bridge: SKEE exchange unavailable - see SKSE/Plugins/OpenRaceMenu_v10.log";
const char g_str_version[]  = "v10 bridge inactive: skee64 build not recognized - see SKSE/Plugins/OpenRaceMenu_v10.log";

/* reloc scratch: [0]=count placeholder, rest = bridge RVAs (builder-patched).
   The 8 markers below exist ONLY so the builder can locate the array in the
   compiled image; the runtime reads it through g_reloc_table_rva instead. */
__attribute__((used)) u64 g_reloc_area[RELOC_MAX] = {
    RELOC_MARKER, RELOC_MARKER, RELOC_MARKER, RELOC_MARKER,
    RELOC_MARKER, RELOC_MARKER, RELOC_MARKER, RELOC_MARKER,
};
static volatile int g_reloc_done = 0;

/* ---- tiny libc ---- */
static u32 cstrlen(const char* s) { u32 n = 0; while (s[n]) n++; return n; }
static void cputs(char* d, const char* s, u32* o) { while (*s) d[(*o)++] = *s++; }
static void puthex(char* d, u64 v, u32* o) {
    static const char hx[] = "0123456789ABCDEF";
    int i;
    d[(*o)++] = '0'; d[(*o)++] = 'x';
    for (i = 60; i >= 0; i -= 4) d[(*o)++] = hx[(v >> i) & 0xF];
}

/* memset/memcpy in case the compiler emits calls to them (no CRT to resolve) */
void* memset(void* d, int c, unsigned long long n) {
    u8* p = (u8*)d; while (n--) *p++ = (u8)c; return d;
}
void* memcpy(void* d, const void* s, unsigned long long n) {
    u8* p = (u8*)d; const u8* q = (const u8*)s; while (n--) *p++ = *q++; return d;
}

/* minimal DLL entry (loader calls it; do nothing, report success) */
int DllMainCRTStartup(void* a, unsigned b, void* c) { (void)a; (void)b; (void)c; return 1; }

/* ---- atomics ---- */
static void atomic_inc(u32* p) { __atomic_add_fetch(p, 1, __ATOMIC_SEQ_CST); }
static u32 atomic_xadd(u32* p, u32 v) { return __atomic_fetch_add(p, v, __ATOMIC_SEQ_CST); }

/* ---- logging via ORM's IAT (append to Data\SKSE\Plugins\OpenRaceMenu_v10.log) ---- */
static const unsigned short LOG_PATH[] = {
    'D','a','t','a','\\','S','K','S','E','\\','P','l','u','g','i','n','s','\\',
    'O','p','e','n','R','a','c','e','M','e','n','u','_','v','1','0','.','l','o','g', 0 };
static volatile int g_loglock = 0;
static char g_logbuf[1600];

static void lock_log(void) {
    while (__atomic_exchange_n(&g_loglock, 1, __ATOMIC_ACQUIRE))
        while (g_loglock) {}
}
static void unlock_log(void) { __atomic_store_n(&g_loglock, 0, __ATOMIC_RELEASE); }

static void log_flush(char* buf, u32 len) {
    u64 h;
    u32 wr = 0;
    u64 (*pCreateFileW)(const unsigned short*, u32, u32, void*, u32, u32, u64);
    int (*pSetFilePointerEx)(u64, u64, void*, u32);
    int (*pWriteFile)(u64, void*, u32, u32*, void*);
    int (*pCloseHandle)(u64);
    if (!g_orm_base) return;
    pCreateFileW     = (void*)*(u64*)(g_orm_base + IAT_CREATEFILEW);
    pSetFilePointerEx= (void*)*(u64*)(g_orm_base + IAT_SETFILEPOINTEREX);
    pWriteFile       = (void*)*(u64*)(g_orm_base + IAT_WRITEFILE);
    pCloseHandle     = (void*)*(u64*)(g_orm_base + IAT_CLOSEHANDLE);
    if (!pCreateFileW || !pWriteFile || !pCloseHandle) return;
    /* GENERIC_WRITE, share read|write, OPEN_ALWAYS, NORMAL */
    h = pCreateFileW(LOG_PATH, 0x40000000u, 3, 0, 4, 0x80, 0);
    if (h == 0xFFFFFFFFFFFFFFFFULL) return;
    if (pSetFilePointerEx) pSetFilePointerEx(h, 0, 0, 2);   /* seek END */
    pWriteFile(h, buf, len, &wr, 0);
    pCloseHandle(h);
}

static void blog(const char* a) {
    u32 o = 0;
    lock_log();
    cputs(g_logbuf, a, &o);
    g_logbuf[o++] = '\r'; g_logbuf[o++] = '\n';
    log_flush(g_logbuf, o);
    unlock_log();
}
static void blog_hex(const char* a, u64 v) {
    u32 o = 0;
    lock_log();
    cputs(g_logbuf, a, &o);
    puthex(g_logbuf, v, &o);
    g_logbuf[o++] = '\r'; g_logbuf[o++] = '\n';
    log_flush(g_logbuf, o);
    unlock_log();
}
static void blog_path(const char* a, const char* p) {
    u32 o = 0;
    lock_log();
    cputs(g_logbuf, a, &o);
    if (p) cputs(g_logbuf, p, &o); else cputs(g_logbuf, "<null>", &o);
    g_logbuf[o++] = '\r'; g_logbuf[o++] = '\n';
    log_flush(g_logbuf, o);
    unlock_log();
}

/* ---- PE helpers ---- */
static u16 rd16(u64 a) { return *(volatile u16*)a; }
static u32 rd32(u64 a) { return *(volatile u32*)a; }
static u64 rd64v(u64 a) { return *(volatile u64*)a; }
static int is_mz(u64 a) { return a > 0x10000 && rd16(a) == 0x5A4D; }
static u32 pe_size_of_image(u64 base) {
    u32 lfanew; u64 pe, opt;
    if (!is_mz(base)) return 0;
    lfanew = rd32(base + 0x3C);
    if (lfanew == 0 || lfanew > 0x1000) return 0;
    pe = base + lfanew;
    if (rd32(pe) != 0x00004550u) return 0;
    opt = pe + 24;
    if (rd16(opt) != 0x20B) return 0;
    return rd32(opt + 56);
}

/* ---- skee64 build anchors (verified prologue bytes) ---- */
static const u8 A_FE174[] = {0x40,0x53,0x48,0x83,0xEC,0x20,0x48,0x8B,0xD9};
static const u8 A_66080[] = {0x48,0x89,0x5C,0x24,0x18,0x48,0x89,0x74,0x24,0x20};
static const u8 A_661E0[] = {0x48,0x8B,0xC4,0x48,0x89,0x58,0x08,0x55};
static const u8 A_693E0[] = {0x48,0x89,0x5C,0x24,0x08,0x48,0x89,0x74,0x24,0x20};
static const u8 A_5B340[] = {0x48,0x8B,0xC4,0x48,0x89,0x58,0x08,0x55,0x56,0x57,0x41,0x54};

static int anchors_ok(u64 a, const u8* bytes, u32 n) {
    u32 i;
    for (i = 0; i < n; i++)
        if (*(volatile u8*)(a + i) != bytes[i]) return 0;
    return 1;
}

/* ---- map vtable signatures ---- */
typedef u64 (*QueryFn)(u64, const char*);
typedef int (*AddFn)(u64, const char*, u64);
typedef u64 (*RemoveFn)(u64, const char*);

/* ---- preset recipe ---- */
struct Pair { void* p; void* cb; };

static void release_container(u8* c) {
    typedef void (*VtFn)(u64);
    u32 old = atomic_xadd((u32*)(c + 8), 0xFFFFFFFFu);
    if (old == 1) {
        u64 vt = *(u64*)c;
        ((VtFn)*(u64*)vt)((u64)c);                 /* _Destroy (PresetData dtor) */
        {
            u32 oldw = atomic_xadd((u32*)(c + 0xC), 0xFFFFFFFFu);
            if (oldw == 1) {
                u64 vt2 = *(u64*)c;
                ((VtFn)*(u64*)(vt2 + 8))((u64)c);  /* _Delete (free) */
            }
        }
    }
}

static int ci_jslot(const char* a) {
    static const char js[7] = ".jslot";
    int i;
    for (i = 0; i < 6; i++) {
        char c = a[i];
        if (c >= 'A' && c <= 'Z') c += 32;
        if (c != js[i]) return 0;
    }
    return 1;
}
static int make_slot_path(char* dst, const char* src) {
    u32 n = 0;
    while (src[n] && n < 1100) { dst[n] = src[n]; n++; }
    dst[n] = 0;
    if (n < 8 || !ci_jslot(dst + n - 6)) return 0;
    dst[n-6]='.'; dst[n-5]='s'; dst[n-4]='l'; dst[n-3]='o'; dst[n-2]='t'; dst[n-1]=0;
    return 1;
}

/* Preset wrapper slots (C — no original to forward to) */
void wrap_preset_noop(u64 self) { (void)self; }
u32  wrap_preset_getver(u64 self) { (void)self; return 1; }
int  wrap_preset_save(u64 self, const char* a, const char* b, u64 c) {
    (void)self; (void)a; (void)b; (void)c; return 0;   /* SavePreset unsupported */
}

int wrap_preset_load(u64 self, const char* filePath, const char* tintPath,
                     u64 actor, u32 applyTypes) {
    typedef u64 (*AllocFn)(u64);
    typedef void (*CtorFn)(u64);
    typedef int  (*LoadFn)(u64, const char*, void*);
    typedef void (*ApplyFn)(u64, u64, void*, int, u32);
    typedef void (*TintFn)(void*, const char*);
    typedef void (*RefreshFn)(u64, int);
    u8* c;
    u64 g_morph;
    int err;
    char slotp[1152];
    AllocFn alloc; CtorFn ctor; LoadFn loadjson; LoadFn loadbin;
    ApplyFn apply; TintFn tintfn; RefreshFn refresh;

    (void)self; (void)applyTypes;   /* the recipe always applies 0xF */
    if (!g_installed || !filePath || !actor) return 0;
    blog_path("v10 LoadPreset: ", filePath);

    alloc    = (AllocFn)(g_skee_base + SKEE_ALLOC_RVA);
    ctor     = (CtorFn)(g_skee_base + SKEE_CTOR_RVA);
    loadjson = (LoadFn)(g_skee_base + SKEE_LOADJSON_RVA);
    loadbin  = (LoadFn)(g_skee_base + SKEE_LOADBIN_RVA);
    apply    = (ApplyFn)(g_skee_base + SKEE_APPLY_RVA);
    tintfn   = (TintFn)(g_skyrim_base + SKY_TINTASSIGN_DELTA);
    refresh  = (RefreshFn)(g_skyrim_base + SKY_REFRESH_DELTA);
    g_morph  = g_skee_base + SKEE_GMORPH_RVA;

    /* 1. std::make_shared<PresetData> replica */
    c = (u8*)alloc(0x170);
    if (!c) { blog("v10 LoadPreset: alloc failed"); return 0; }
    *(u64*)c = g_skee_base + SKEE_CONTAINER_VT_RVA;
    *(u32*)(c + 8) = 1;
    *(u32*)(c + 0xC) = 1;
    ctor((u64)(c + 0x10));

    /* 2. LoadJsonPreset (returns TRUE on error); .slot fallback like the
          Papyrus LoadCharacterEx recipe */
    {
        struct Pair pr = { c + 0x10, c };
        atomic_inc((u32*)(c + 8));
        err = loadjson(g_morph, filePath, &pr);
    }
    if (err && make_slot_path(slotp, filePath)) {
        struct Pair pr = { c + 0x10, c };
        atomic_inc((u32*)(c + 8));
        err = loadbin(g_morph, slotp, &pr);
    }
    if (err) { release_container(c); blog("v10 LoadPreset: file load failed"); return 0; }

    /* 3. tint texture (BSFixedString assign on the skyrim intern helper) */
    if (tintPath && tintPath[0]) {
        u64 interned = 0;
        tintfn(&interned, tintPath);
        *(u64*)(c + 0x10 + 0xB8) = interned;
    }

    /* 4. ApplyPresetData(actor, pair, setSkinColor=1, applyType=0xF) */
    {
        struct Pair pr = { c + 0x10, c };
        atomic_inc((u32*)(c + 8));
        apply(g_morph, actor, &pr, 1, 0xF);
    }

    /* 5. refresh the actor's 3D exactly like skee64's own preset-load */
    refresh(actor, 1);

    /* 6. release */
    release_container(c);
    blog("v10 LoadPreset: applied");
    return 1;
}

u64 g_wrap_preset_vt[8] = {
    (u64)(void*)wrap_preset_noop,     /* 0 dtor          */
    (u64)(void*)wrap_preset_getver,   /* 1 GetVersion -> 1 */
    (u64)(void*)wrap_preset_noop,     /* 2 Revert        */
    (u64)(void*)wrap_preset_save,     /* 3 SavePreset -> false */
    (u64)(void*)wrap_preset_load,     /* 4 LoadPreset -> recipe */
    (u64)(void*)wrap_preset_noop, (u64)(void*)wrap_preset_noop, (u64)(void*)wrap_preset_noop,
};
u64 g_wrap_preset_obj = (u64)(void*)g_wrap_preset_vt;

/* ---- installation ---- */
void bridge_install(u64 map, u64 orm_base, u32 bridge_rva) {
    u64 mvt, skee, sky, bstart, rarea, delta;
    u32 img_size, i, count;
    QueryFn query; AddFn add; RemoveFn remove;

    g_orm_base = orm_base;
    if (g_installed) return;

    /* single-flight: wait for a concurrent install to finish, then leave */
    while (__atomic_exchange_n(&g_installing, 1, __ATOMIC_ACQUIRE))
        while (g_installing) {}
    if (g_installed) { __atomic_store_n(&g_installing, 0, __ATOMIC_RELEASE); return; }

    if (!map) { blog("v10: exchange map is NULL (skee64 did not answer)"); goto out; }

    /* Apply the bridge's own relocations exactly once. vtables hold
       preferred-base absolute pointers; delta moves them to the real ORM
       image. NO SCANNING (v10.0 bug): the table address comes from the
       builder-patched g_reloc_table_rva, every access is bounds-checked
       against the 0xA000 section size, and the validate-then-apply order
       makes a second application impossible (post-apply values are no
       longer preferred-base pointers). */
    bstart = orm_base + bridge_rva;
    if (!g_reloc_done) {
        u32 trva = (u32)(g_reloc_table_rva & 0xFFFFFFFFULL);
        if (g_reloc_table_rva == RELOC_RVA_SENTINEL ||
            (trva & 7) || trva < 0x1000 ||
            trva >= BRIDGE_SECTION_SIZE - 8 * (RELOC_MAX + 1)) {
            blog("v10: reloc table pointer not patched (build error)"); goto out;
        }
        rarea = bstart + trva;
        count = (u32)rd64v(rarea);
        if (count == 0 || count > RELOC_MAX) { blog("v10: reloc table invalid"); goto out; }
        for (i = 0; i < count; i++) {
            u64 rva = rd64v(rarea + 8 + i * 8);
            if (rva < 0x1000 || rva >= BRIDGE_SECTION_SIZE) {
                blog("v10: reloc entry out of bounds"); goto out;
            }
        }
        delta = bstart - ORM_BRIDGE_PREFERRED;
        for (i = 0; i < count; i++) {
            u64 rva  = rd64v(rarea + 8 + i * 8);
            u64 val  = rd64v(bstart + rva);
            if (val < ORM_BRIDGE_PREFERRED || val >= ORM_BRIDGE_PREFERRED + BRIDGE_SECTION_SIZE) {
                /* never expected on a clean build; bail WITHOUT installing
                   wrappers over a partially relocated image */
                blog("v10: reloc target not a preferred-base pointer (corrupt table?)");
                goto out;
            }
            *(u64*)(bstart + rva) = val + delta;
        }
        g_reloc_done = 1;
    }

skee_checks:

    /* derive skee64's base from the map object's vtable pointer */
    mvt = rd64v(map);
    skee = mvt - SKEE_MAP_VTABLE_RVA;
    if (!is_mz(skee)) { blog_hex("v10: bad skee64 base ", skee); goto out; }
    if (rd64v(skee + SKEE_MAP_VTABLE_RVA) != skee + SKEE_MAP_QUERY_RVA) {
        blog("v10: map vtable mismatch (different skee64 build?)"); goto out;
    }
    if (!anchors_ok(skee + SKEE_ALLOC_RVA, A_FE174, sizeof(A_FE174)) ||
        !anchors_ok(skee + SKEE_CTOR_RVA, A_66080, sizeof(A_66080)) ||
        !anchors_ok(skee + SKEE_LOADJSON_RVA, A_661E0, sizeof(A_661E0)) ||
        !anchors_ok(skee + SKEE_LOADBIN_RVA, A_693E0, sizeof(A_693E0)) ||
        !anchors_ok(skee + SKEE_APPLY_RVA, A_5B340, sizeof(A_5B340))) {
        blog("v10: skee64 anchor mismatch (different skee64 build?)"); goto out;
    }
    sky = rd64v(skee + SKEE_SKYRIM_BASE_SLOT);
    if (!is_mz(sky)) { blog_hex("v10: bad skyrim base ", sky); goto out; }

    img_size = pe_size_of_image(orm_base);
    if (!img_size) { blog("v10: cannot parse ORM PE header"); goto out; }
    g_orm_end = orm_base + img_size;
    g_skee_base = skee;
    g_skyrim_base = sky;

    query  = (QueryFn)rd64v(mvt);
    add    = (AddFn)rd64v(mvt + 8);
    remove = (RemoveFn)rd64v(mvt + 16);

    g_orig_override    = query(map, "Override");
    g_orig_nitransform = query(map, "NiTransform");
    g_orig_bodymorph   = query(map, "BodyMorph");
    g_orig_overlay     = query(map, "Overlay");
    if (!g_orig_override || !g_orig_nitransform || !g_orig_bodymorph || !g_orig_overlay) {
        blog("v10: skee64 did not expose the 4 base interfaces"); goto out;
    }

    /* swap in the wrappers (Add refuses duplicates -> Remove first; restore on
       failure so other plugins are never left without an interface) */
    #define SWAP(name, objvar)                                        \
        do {                                                          \
            u64 _old = query(map, name);                              \
            int _ok;                                                  \
            remove(map, name);                                        \
            _ok = add(map, name, objvar);                             \
            if (!_ok && _old) add(map, name, _old);                   \
            if (!_ok) { blog("v10: AddInterface failed for " name); goto out; } \
        } while (0)
    SWAP("Override",    (u64)(void*)&g_wrap_ovr_obj);
    SWAP("NiTransform", (u64)(void*)&g_wrap_ntf_obj);
    SWAP("BodyMorph",   (u64)(void*)&g_wrap_bmi_obj);
    SWAP("Overlay",     (u64)(void*)&g_wrap_ovl_obj);
    #undef SWAP
    if (!add(map, "Preset", (u64)(void*)&g_wrap_preset_obj)) {
        /* another "Preset" already registered (not on 0.4.16) — keep theirs */
        blog("v10: AddInterface(Preset) refused (unexpected)");
    }

    g_installed = 1;
    blog_hex("v10 bridge installed. orm=", orm_base);
    blog_hex("v10 skee64=", skee);
    blog_hex("v10 skyrim=", sky);
    blog("v10: OpenRaceMenu now sees Preset 1 / Override 2 / NiTransform 3 / BodyMorph 5 / Overlay 2");

out:
    __atomic_store_n(&g_installing, 0, __ATOMIC_RELEASE);
}
