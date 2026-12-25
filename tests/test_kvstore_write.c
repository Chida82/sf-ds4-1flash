/* The disk checkpoint writer against stub sessions: one write inside the cache
 * directory, a correct header, and nothing left behind when any stage fails. */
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
static int save_fails;
static ds4_tokens live;

int ds4_engine_model_id(ds4_engine *e) { (void)e; return 1; }
int ds4_engine_routed_quant_bits(ds4_engine *e) { (void)e; return 2; }
int ds4_session_ctx(ds4_session *s) { (void)s; return 32768; }
void ds4_session_invalidate(ds4_session *s) { (void)s; }
const ds4_tokens *ds4_session_tokens(ds4_session *s) { (void)s; return &live; }
int ds4_session_load_payload(ds4_session *s, FILE *fp, uint64_t n, char *err, size_t len) {
    (void)s; (void)fp; (void)n; (void)err; (void)len; return 1;
}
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
    FILE *fp = fopen(path, "rb");
    CHECK(fp);
    ds4_kvstore_entry e = {0};
    uint32_t text_bytes = 0;
    CHECK(ds4_kvstore_read_header(fp, &e, &text_bytes));
    CHECK(e.payload_bytes == PAYLOAD && e.tokens == TOKENS && text_bytes == TOKENS);
    for (int i = 0; i < TOKENS; i++) CHECK(fgetc(fp) == 'a');
    for (int i = 0; i < PAYLOAD; i++) CHECK(fgetc(fp) == (i & 255));
    CHECK(fgetc(fp) == EOF);
    fclose(fp);

    unlink(path);
    ds4_kvstore_close(&kc);
    rmdir(dir);
    ds4_tokens_free(&live);
    puts("kvstore write: ok (save failure, barrier failure, over budget, stored file)");
    return 0;
}
