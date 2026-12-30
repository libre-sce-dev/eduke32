/* EDuke32 PS4 & PS5 port: the working directory.
 *
 * This file is part of the EDuke32 PS4 & PS5 port, and under the same license as
 * EDuke32: the GNU General Public License, version 2.
 */

/* The kernel does not let packages use relative paths, and does not always know
 * the working directory. EDuke32 needs both: it opens its config, savegames and
 * caches by their names only. The linker (--wrap) has it call the functions here,
 * which make the paths absolute. */

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdarg.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>


int __real_open(const char *path, int flags, ...);
FILE *__real_fopen(const char *path, const char *mode);
DIR *__real_opendir(const char *path);
int __real_stat(const char *path, struct stat *st);
int __real_access(const char *path, int mode);
int __real_mkdir(const char *path, mode_t mode);
int __real_unlink(const char *path);


static char workdir[PATH_MAX] = "/";


/**
 * Make a path absolute. Returns NULL, and sets errno, if it gets too long.
 **/
static const char *
absolute(const char *path, char *buf) {
  if(!path || !path[0] || path[0] == '/') {
    return path;
  }

  if(snprintf(buf, PATH_MAX, "%s/%s", workdir, path) >= PATH_MAX) {
    errno = ENAMETOOLONG;
    return NULL;
  }

  return buf;
}


int
__wrap_chdir(const char *path) {
  char buf[PATH_MAX];
  struct stat st;

  if(!(path=absolute(path, buf)) || __real_stat(path, &st)) {
    return -1;
  }

  if(!S_ISDIR(st.st_mode)) {
    errno = ENOTDIR;
    return -1;
  }

  if(strlen(path) >= sizeof(workdir)) {
    errno = ENAMETOOLONG;
    return -1;
  }

  strcpy(workdir, path);
  return 0;
}


char *
__wrap_getcwd(char *buf, size_t size) {
  if(!buf) {
    return strdup(workdir);
  }

  if(strlen(workdir) >= size) {
    errno = ERANGE;
    return NULL;
  }

  return strcpy(buf, workdir);
}


int
__wrap_open(const char *path, int flags, ...) {
  char buf[PATH_MAX];
  int mode = 0;
  va_list args;

  if(flags & O_CREAT) {
    va_start(args, flags);
    mode = va_arg(args, int);
    va_end(args);
  }

  return (path=absolute(path, buf)) ? __real_open(path, flags, mode) : -1;
}


FILE *
__wrap_fopen(const char *path, const char *mode) {
  char buf[PATH_MAX];

  return (path=absolute(path, buf)) ? __real_fopen(path, mode) : NULL;
}


DIR *
__wrap_opendir(const char *path) {
  char buf[PATH_MAX];

  return (path=absolute(path, buf)) ? __real_opendir(path) : NULL;
}


int
__wrap_stat(const char *path, struct stat *st) {
  char buf[PATH_MAX];

  return (path=absolute(path, buf)) ? __real_stat(path, st) : -1;
}


int
__wrap_access(const char *path, int mode) {
  char buf[PATH_MAX];

  return (path=absolute(path, buf)) ? __real_access(path, mode) : -1;
}


int
__wrap_mkdir(const char *path, mode_t mode) {
  char buf[PATH_MAX];

  return (path=absolute(path, buf)) ? __real_mkdir(path, mode) : -1;
}


int
__wrap_unlink(const char *path) {
  char buf[PATH_MAX];

  return (path=absolute(path, buf)) ? __real_unlink(path) : -1;
}
