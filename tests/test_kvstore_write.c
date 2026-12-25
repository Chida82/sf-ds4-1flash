/* The disk checkpoint writer against stub sessions: one write inside the cache
 * directory, a correct header, and nothing left behind when any stage fails.
 * Then the RAM tier shared by two stores: one budget, separate entries. */
#include <fcntl.h>
#include <unistd.h>
static int barrier_fails;
static int test_barrier(void) { return barrier_fails ? -1 : 0; }
#define fcntl(fd, cmd) ((void)(fd), test_barrier())
#define fsync(fd) ((void)(fd), test_barrier())
#include "../ds4_kvstore.c"
#undef fcntl
#undef fsync

#define CHECK(x) do { if (!(x)) { \
    fprintf(stderr, "%s:%d: %s\n", __FILE__, __LINE__, #x); exit(1); } } while (0)

enum { PAYLOAD = 100000, TOKENS = 600 };
static int save_fails, load_works;
static ds4_tokens live;

int ds4_engine_model_id(ds4_engine *e) { (void)e; return 1; }
int ds4_engine_routed_quant_bits(ds4_engine *e) { (void)e; return 2; }
int ds4_session_ctx(ds4_session *s) { (void)s; return 32768; }
void ds4_session_invalidate(ds4_session *s) { (void)s; }
const ds4_tokens *ds4_session_tokens(ds4_session *s) { (void)s; return &live; }
int ds4_session_load_payload(ds4_session *s, FILE *fp, uint64_t n, char *err, size_t len) {
    (void)s; (void)fp; (void)n; (void)err; (void)len; return !load_works;
}
uint64_t ds4_session_payload_bytes(ds4_session *s) { (void)s; return PAYLOAD; }
int ds4_session_save_payload(ds4_session *s, FILE *fp, char *err, size_t len) {
    (void)s;
    for (int i = 0; i < (save_fails ? PAYLOAD / 2 : PAYLOAD); i++) fputc(i & 255, fp);
    if (save_fails) snprintf(err, len, "stub save failure");
    return save_fails;
}
char *ds4_token_text(ds4_engine *e, int token, size_t *len) {
    (void)e; (void)token; *len = 1; return strdup("a");
}
void ds4_tokenize_rendered_chat_ranges(ds4_engine *e, const char *text, size_t offset,
                                       const ds4_text_range *r, int n, ds4_tokens *out) {
    (void)e; (void)text; (void)offset; (void)r; (void)n; (void)out;
}
void ds4_tokens_push(ds4_tokens *t, int v) {
    if (t->len == t->cap) {
        t->cap = t->cap ? t->cap * 2 : 64;
        t->v = realloc(t->v, (size_t)t->cap * sizeof(*t->v));
        CHECK(t->v);
    }
    t->v[t->len++] = v;
}
void ds4_tokens_free(ds4_tokens *t) { free(t->v); memset(t, 0, sizeof(*t)); }
void ds4_tokens_copy(ds4_tokens *d, const ds4_tokens *s) {
    d->len = 0;
    for (int i = 0; i < s->len; i++) ds4_tokens_push(d, s->v[i]);
}
bool ds4_tokens_starts_with(const ds4_tokens *t, const ds4_tokens *p) {
    return t->len >= p->len && !memcmp(t->v, p->v, (size_t)p->len * sizeof(*p->v));
}

static int files_in(const char *dir, char *first, size_t len) {
    int n = 0;
    DIR *d = opendir(dir);
    CHECK(d);
    for (struct dirent *e; (e = readdir(d));) {
        if (e->d_name[0] == '.') continue;
        if (!n++) snprintf(first, len, "%s/%s", dir, e->d_name);
    }
    closedir(d);
    return n;
}

static bool store(ds4_kvstore *kc, char *err, size_t len) {
    err[0] = '\0';
    return ds4_kvstore_store_live_prefix(kc, NULL, NULL, &live, live.len, "cold", NULL, err, len);
}

static void check_file(const char *path, uint32_t tokens, uint32_t hits) {
    FILE *fp = fopen(path, "rb");
    CHECK(fp);
    ds4_kvstore_entry e = {0};
    uint32_t text_bytes = 0;
    CHECK(ds4_kvstore_read_header(fp, &e, &text_bytes));
    CHECK(e.payload_bytes == PAYLOAD && e.tokens == tokens && text_bytes == tokens && e.hits == hits);
    for (uint32_t i = 0; i < tokens; i++) CHECK(fgetc(fp) == 'a');
    for (int i = 0; i < PAYLOAD; i++) CHECK(fgetc(fp) == (i & 255));
    CHECK(fgetc(fp) == EOF);
    fclose(fp);
}

/* The stub renders n tokens as n letters. */
static void store_n(ds4_kvstore *kc, int n) {
    char err[256];
    live.len = n;
    CHECK(store(kc, err, sizeof(err)));
    CHECK(kc->ram->bytes <= kc->ram->budget);
}
static int load_n(ds4_kvstore *kc, int n) {
    char text[TOKENS + 1];
    memset(text, 'a', (size_t)n);
    text[n] = '\0';
    live.len = n;
    return ds4_kvstore_try_load_text(kc, NULL, NULL, text, NULL, 0, NULL, NULL, NULL, false);
}
static void wait_writer(ds4_kvstore *kc) {
    for (bool busy = true; busy; usleep(1000)) {
        busy = false;
        pthread_mutex_lock(&kc->ram->mu);
        for (int i = 0; i < kc->ram->len; i++)
            busy |= kc->ram->v[i]->state == KV_RAM_QUEUED || kc->ram->v[i]->state == KV_RAM_WRITING;
        pthread_mutex_unlock(&kc->ram->mu);
    }
}

static void test_shared_ram(void) {
    char da[] = "/tmp/sf-kvstore-ram-a.XXXXXX", db[] = "/tmp/sf-kvstore-ram-b.XXXXXX", path[1024];
    CHECK(mkdtemp(da) && mkdtemp(db));
    ds4_kvstore a, b;
    CHECK(ds4_kvstore_open(&a, da, 64, false, ds4_kvstore_default_options(), "test", NULL, NULL));
    CHECK(ds4_kvstore_open(&b, db, 64, false, ds4_kvstore_default_options(), "test", NULL, NULL));
    CHECK(ds4_kvstore_enable_ram(&a, 3 * PAYLOAD + PAYLOAD / 2));
    ds4_kvstore_share_ram(&a, &b);
    CHECK(a.ram && a.ram == b.ram);
    load_works = 1;

    /* Each store finds only its own entries, and writes to its own directory. */
    store_n(&a, 520);
    store_n(&b, 530);
    CHECK(files_in(da, path, sizeof(path)) == 0 && files_in(db, path, sizeof(path)) == 0);
    CHECK(load_n(&b, 525) == 0 && load_n(&a, 520) == 520);
    wait_writer(&a);
    CHECK(files_in(db, path, sizeof(path)) == 0 && files_in(da, path, sizeof(path)) == 1);
    check_file(path, 520, 1);
    CHECK(load_n(&a, 520) == 520); /* now from its file */
    check_file(path, 520, 2);

    /* One budget: what one store adds pushes out what the other left. */
    for (int n = 540; n < 545; n++) store_n(&a, n);
    CHECK(load_n(&b, 530) == 0);
    CHECK(files_in(da, path, sizeof(path)) == 1);

    /* A move that cannot reach the drive leaves the entry usable in RAM. */
    store_n(&b, 550);
    barrier_fails = 1;
    CHECK(load_n(&b, 550) == 550);
    wait_writer(&b);
    CHECK(files_in(db, path, sizeof(path)) == 0);
    CHECK(load_n(&b, 550) == 550);
    barrier_fails = 0;

    /* A long entry of one store is written when the other one closes the tier. */
    b.opt.ram_keep_tokens = 560;
    a.opt.ram_keep_tokens = 560;
    store_n(&b, 560);
    ds4_kvstore_close(&a);
    CHECK(!b.ram && files_in(db, path, sizeof(path)) == 1);
    check_file(path, 560, 0);
    unlink(path);
    ds4_kvstore_close(&b);
    CHECK(files_in(da, path, sizeof(path)) == 1);
    unlink(path);
    rmdir(da);
    rmdir(db);
    live.len = TOKENS;
}

int main(void) {
    char dir[] = "/tmp/sf-kvstore-write.XXXXXX", path[1024], err[256];
    CHECK(mkdtemp(dir));
    for (int i = 0; i < TOKENS; i++) ds4_tokens_push(&live, i);
    ds4_kvstore kc = {0};
    CHECK(ds4_kvstore_open(&kc, dir, 64, false, ds4_kvstore_default_options(), "test", NULL, NULL));

    save_fails = 1;
    CHECK(!store(&kc, err, sizeof(err)));
    CHECK(!strcmp(err, "stub save failure"));
    CHECK(files_in(dir, path, sizeof(path)) == 0);
    save_fails = 0;

    barrier_fails = 1;
    CHECK(!store(&kc, err, sizeof(err)));
    CHECK(files_in(dir, path, sizeof(path)) == 0);
    barrier_fails = 0;

    const uint64_t budget = kc.budget_bytes;
    kc.budget_bytes = PAYLOAD / 2;
    CHECK(!store(&kc, err, sizeof(err)));
    CHECK(files_in(dir, path, sizeof(path)) == 0);
    kc.budget_bytes = budget;

    CHECK(store(&kc, err, sizeof(err)));
    CHECK(files_in(dir, path, sizeof(path)) == 1);
    check_file(path, TOKENS, 0);

    unlink(path);
    ds4_kvstore_close(&kc);
    rmdir(dir);
    test_shared_ram();
    ds4_tokens_free(&live);
    puts("kvstore write: ok (save failure, barrier failure, over budget, stored file, shared RAM tier)");
    return 0;
}
