/* fake-root.c - a tiny LD_PRELOAD shim for tools/install-test/run.sh.
 *
 * The installer (assets/install-logical.sh) runs unchanged. This shim gives it
 * the decor it expects:
 *   - $FAKE_ROOT is a simulated root: /dev/block, /external_sd, /sdcard,
 *     /usb-otg and the installer log live under it;
 *   - the files under /dev/block/mapper/ and /dev/block/by-name/ are regular
 *     files, but stat() reports them as block devices, so the installer's
 *     [ -b ... ] test behaves as it would on a phone.
 *
 * Only the paths in `prefixes` are rewritten. Everything else (the zip, the
 * real /dev/zero, the shell itself) is left alone. Absolute paths outside the
 * prefixes are never touched.
 */
#define _GNU_SOURCE
#include <dirent.h>
#include <dlfcn.h>
#include <fcntl.h>
#include <limits.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define REAL(fn)                                  \
  static __typeof__(fn) *real_##fn;               \
  if (!real_##fn)                                 \
    real_##fn = (__typeof__(fn) *)dlsym(RTLD_NEXT, #fn)

static const char *root_dir(void) {
  static const char *r = NULL;
  if (!r) r = getenv("FAKE_ROOT");
  return (r && *r) ? r : NULL;
}

static int starts(const char *p, const char *prefix) {
  return strncmp(p, prefix, strlen(prefix)) == 0;
}

/* The installer must see these as block devices, as on a phone. */
static int fake_block(const char *p) {
  if (!p) return 0;
  return starts(p, "/dev/block/mapper/") || starts(p, "/dev/block/by-name/");
}

static const char *remap(const char *p, char *buf, size_t n) {
  static const char *prefixes[] = {
      "/dev/block",  "/external_sd", "/sdcard",
      "/usb-otg",    "/tmp/install-logical.log",
      "/tmp/OriginOS7-backup", NULL};
  const char *r = root_dir();
  int i;

  if (!r || !p || p[0] != '/') return p;
  for (i = 0; prefixes[i]; i++) {
    if (starts(p, prefixes[i])) {
      snprintf(buf, n, "%s%s", r, p);
      return buf;
    }
  }
  return p;
}

static void mark_mode(const char *orig, unsigned int *mode) {
  if (fake_block(orig)) *mode = (*mode & ~S_IFMT) | S_IFBLK;
}

int open(const char *path, int flags, ...) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(open);
  if (flags & O_CREAT) {
    va_list ap;
    int mode;
    va_start(ap, flags);
    mode = va_arg(ap, int);
    va_end(ap);
    return real_open(p, flags, (mode_t)mode);
  }
  return real_open(p, flags);
}

int open64(const char *path, int flags, ...) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(open64);
  if (flags & O_CREAT) {
    va_list ap;
    int mode;
    va_start(ap, flags);
    mode = va_arg(ap, int);
    va_end(ap);
    return real_open64(p, flags, (mode_t)mode);
  }
  return real_open64(p, flags);
}

int openat64(int dirfd, const char *path, int flags, ...) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(openat64);
  if (flags & O_CREAT) {
    va_list ap;
    int mode;
    va_start(ap, flags);
    mode = va_arg(ap, int);
    va_end(ap);
    return real_openat64(dirfd, p, flags, (mode_t)mode);
  }
  return real_openat64(dirfd, p, flags);
}

/* glibc's fopen opens through an internal symbol, so remap it here. */
FILE *fopen(const char *path, const char *mode) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(fopen);
  return real_fopen(p, mode);
}

FILE *fopen64(const char *path, const char *mode) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(fopen64);
  return real_fopen64(p, mode);
}

int openat(int dirfd, const char *path, int flags, ...) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(openat);
  if (flags & O_CREAT) {
    va_list ap;
    int mode;
    va_start(ap, flags);
    mode = va_arg(ap, int);
    va_end(ap);
    return real_openat(dirfd, p, flags, (mode_t)mode);
  }
  return real_openat(dirfd, p, flags);
}

int stat(const char *path, struct stat *st) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(stat);
  int rc = real_stat(p, st);
  if (rc == 0) mark_mode(path, &st->st_mode);
  return rc;
}

int lstat(const char *path, struct stat *st) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(lstat);
  int rc = real_lstat(p, st);
  if (rc == 0) mark_mode(path, &st->st_mode);
  return rc;
}

int fstatat(int dirfd, const char *path, struct stat *st, int flags) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(fstatat);
  int rc = real_fstatat(dirfd, p, st, flags);
  if (rc == 0) mark_mode(path, &st->st_mode);
  return rc;
}

/* dash and coreutils use the 64-bit aliases on x86_64. */
int stat64(const char *path, struct stat64 *st) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(stat64);
  int rc = real_stat64(p, st);
  if (rc == 0) mark_mode(path, &st->st_mode);
  return rc;
}

int lstat64(const char *path, struct stat64 *st) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(lstat64);
  int rc = real_lstat64(p, st);
  if (rc == 0) mark_mode(path, &st->st_mode);
  return rc;
}

int fstat64(int fd, struct stat64 *st) {
  REAL(fstat64);
  return real_fstat64(fd, st);
}

int statx(int dirfd, const char *path, int flags, unsigned int mask,
          struct statx *st) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(statx);
  int rc = real_statx(dirfd, p, flags, mask, st);
  if (rc == 0 && fake_block(path))
    st->stx_mode = (st->stx_mode & ~S_IFMT) | S_IFBLK;
  return rc;
}

int access(const char *path, int mode) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(access);
  return real_access(p, mode);
}

int faccessat(int dirfd, const char *path, int mode, int flags) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(faccessat);
  return real_faccessat(dirfd, p, mode, flags);
}

int mkdir(const char *path, mode_t mode) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(mkdir);
  return real_mkdir(p, mode);
}

int mkdirat(int dirfd, const char *path, mode_t mode) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(mkdirat);
  return real_mkdirat(dirfd, p, mode);
}

int chmod(const char *path, mode_t mode) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(chmod);
  return real_chmod(p, mode);
}

int unlink(const char *path) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(unlink);
  return real_unlink(p);
}

int rmdir(const char *path) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(rmdir);
  return real_rmdir(p);
}

int truncate(const char *path, off_t len) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(truncate);
  return real_truncate(p, len);
}

ssize_t readlink(const char *path, char *buf, size_t n) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(readlink);
  return real_readlink(p, buf, n);
}

ssize_t readlinkat(int dirfd, const char *path, char *buf, size_t n) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(readlinkat);
  return real_readlinkat(dirfd, p, buf, n);
}

DIR *opendir(const char *path) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  REAL(opendir);
  return real_opendir(p);
}

/* GNU realpath returns the simulated path; strip the root so the installer
 * keeps seeing /dev/block/mapper/<name>. */
char *realpath(const char *path, char *resolved) {
  char b[PATH_MAX];
  const char *p = remap(path, b, sizeof b);
  const char *r;
  char *out;
  size_t n;
  REAL(realpath);
  out = real_realpath(p, resolved);
  r = root_dir();
  if (!out || !r) return out;
  n = strlen(r);
  if (strncmp(out, r, n) == 0 && out[n] == '/')
    memmove(out, out + n, strlen(out + n) + 1);
  return out;
}
