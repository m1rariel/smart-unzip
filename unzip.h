#include <stddef.h>
#include <stdint.h>
struct archive;
struct archive *zip_open(const char *path);
int zip_next(struct archive *reader, const char **path);
long zip_read(struct archive *reader, void *bytes, size_t size);
int zip_close(struct archive *reader);
int preserve_quarantine(const char *source, const char *target);
