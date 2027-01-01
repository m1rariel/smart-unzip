#include "unzip.h"
#include <errno.h>
#include <sys/stat.h>
#include <sys/xattr.h>

// macOS ships libarchive, but the Command Line Tools omit its public headers.
struct archive_entry;
extern struct archive *archive_read_new(void);
extern int archive_read_support_format_zip(struct archive *);
extern int archive_read_open_filename(struct archive *, const char *, size_t);
extern int archive_read_next_header(struct archive *, struct archive_entry **);
extern long archive_read_data(struct archive *, void *, size_t);
extern int archive_read_free(struct archive *);
extern const char *archive_entry_pathname(struct archive_entry *);
extern mode_t archive_entry_filetype(struct archive_entry *);
extern const char *archive_entry_hardlink(struct archive_entry *);
extern const char *archive_entry_symlink(struct archive_entry *);

struct archive *zip_open(const char *path) {
    struct archive *a = archive_read_new();
    if (!a) return NULL;
    if (archive_read_support_format_zip(a) || archive_read_open_filename(a, path, 65536)) {
        archive_read_free(a);
        return NULL;
    }
    return a;
}

int zip_next(struct archive *a, const char **path) {
    struct archive_entry *e = NULL;
    int status = archive_read_next_header(a, &e);
    if (status == 1) return 0; // ARCHIVE_EOF
    if (status || !e || archive_entry_hardlink(e) || archive_entry_symlink(e)) return -1;
    *path = archive_entry_pathname(e);
    mode_t type = archive_entry_filetype(e);
    return type == S_IFREG ? 1 : type == S_IFDIR ? 2 : -1;
}

long zip_read(struct archive *a, void *bytes, size_t size) {
    return archive_read_data(a, bytes, size);
}

int zip_close(struct archive *a) { return archive_read_free(a); }

int preserve_quarantine(const char *source, const char *target) {
    char value[4096];
    const char *key = "com.apple.quarantine";
    ssize_t size = getxattr(source, key, value, sizeof(value), 0, 0);
    if (size < 0) return errno == ENOATTR ? 0 : -1;
    return setxattr(target, key, value, (size_t)size, 0, XATTR_NOFOLLOW);
}
