/* EDuke32 PS4 & PS5 port: starts the game on the console.
 *
 * This file is part of the EDuke32 PS4 & PS5 port, and under the same license as
 * EDuke32: the GNU General Public License, version 2.
 */

#include <dirent.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/stat.h>
#include <unistd.h>

#define MAX_ADDCONT 64
#define MAX_ARGS    64


/* As on other systems: the default of the consoles is a lot smaller */
unsigned int sceUserMainThreadStackSize = 8 * 1024 * 1024;


/* The main() of EDuke32, see build.sh */
int eduke32_main(int argc, char **argv);


typedef struct {
  char data[17];
  char padding[3];
} entitlement_label_t;

typedef struct {
  entitlement_label_t label;
  unsigned int status;
} addcont_info_t;

typedef struct {
  char data[16];
} mount_point_t;

extern "C" {
int sceAppContentInitialize(const void *init, void *boot);
int sceAppContentGetAddcontInfoList(unsigned int service, addcont_info_t *list,
                                    unsigned int size, unsigned int *count);
int sceAppContentAddcontMount(unsigned int service,
                              const entitlement_label_t *label,
                              mount_point_t *mount_point);
}


/**
 * Mount the add-on content, and return the number of folders in dirs.
 **/
static int
mount_addcont(mount_point_t *dirs) {
  addcont_info_t list[MAX_ADDCONT];
  unsigned char init[32] = {0};
  unsigned char boot[40] = {0};
  unsigned int count = 0;
  int mounted = 0;
  int err;

  sceAppContentInitialize(init, boot);

  if((err=sceAppContentGetAddcontInfoList(0, list, MAX_ADDCONT, &count)) < 0) {
    printf("Couldn't list the add-on content: 0x%08x\n", err);
    return 0;
  }

  /* The list may have content that is not installed, which does not mount */
  for(unsigned int i=0; i<count && i<MAX_ADDCONT; i++) {
    if((err=sceAppContentAddcontMount(0, &list[i].label,
                                      &dirs[mounted])) < 0) {
      printf("Couldn't mount add-on content %.17s: 0x%08x\n",
             list[i].label.data, err);
      continue;
    }
    mounted++;
  }

  return mounted;
}


/**
 * Check if a folder has Duke Nukem 3D's game data.
 **/
static int
has_duke3d(const char *path) {
  struct dirent *ent;
  int found = 0;
  DIR *dir;

  if(!(dir=opendir(path))) {
    return 0;
  }

  while(!found && (ent=readdir(dir))) {
    found = !strcasecmp(ent->d_name, "duke3d.grp");
  }
  closedir(dir);

  return found;
}


/**
 * Copy the port's config, unless the game has saved one already.
 **/
static void
copy_config(const char *src, const char *dst) {
  char buf[1024];
  FILE *in, *out;
  size_t len;

  if(!access(dst, F_OK) || !(in=fopen(src, "rb"))) {
    return;
  }

  if((out=fopen(dst, "wb"))) {
    while((len=fread(buf, 1, sizeof(buf), in)) > 0) {
      fwrite(buf, 1, len, out);
    }
    fclose(out);
  }
  fclose(in);
}


/**
 * Remove the last line of the texture cache's index if it is incomplete, as it is
 * after the game was closed from the home screen. EDuke32 can crash on it.
 **/
static void
repair_index(const char *path) {
  char buf[4096];
  off_t size = 0;
  off_t end = 0;
  size_t len;
  FILE *fp;

  if(!(fp=fopen(path, "rb"))) {
    return;
  }

  while((len=fread(buf, 1, sizeof(buf), fp)) > 0) {
    for(size_t i=0; i<len; i++) {
      if(buf[i] == '\n') {
        end = size + i + 1;
      }
    }
    size += len;
  }
  fclose(fp);

  if(end != size) {
    truncate(path, end);
  }
}


extern "C" int
SDL_main(int argc, char **argv) {
  static mount_point_t dirs[MAX_ADDCONT];
  const char *args[MAX_ARGS + 2 * MAX_ADDCONT + 3] = {0};
  const char *config;
  char path[256];
  int duke3d = 0;
  int mounted;
  int fd;

  /* The game's log goes to the kernel log too */
  if((fd=open("/dev/console", O_WRONLY)) >= 0) {
    dup2(fd, STDOUT_FILENO);
    dup2(fd, STDERR_FILENO);
    close(fd);
  }

  /* The game's first search path */
  chdir("/app0");

  /* The config, the savegames and the log are in $HOME/.config/eduke32. SDL has
   * set XDG_CONFIG_HOME to a .config folder that can be written to. */
  if((config=getenv("XDG_CONFIG_HOME"))) {
    snprintf(path, sizeof(path), "%s", config);
    if(strrchr(path, '/')) {
      *strrchr(path, '/') = 0;
    }
    setenv("HOME", path, 1);

    snprintf(path, sizeof(path), "%s/eduke32", config);
    mkdir(path, 0755);
    duke3d = has_duke3d(path);

    snprintf(path, sizeof(path), "%s/eduke32/eduke32.cfg", config);
    copy_config("/app0/eduke32.cfg", path);

    snprintf(path, sizeof(path), "%s/eduke32/texturecache.index", config);
    repair_index(path);
  }

  /* The music is made in a thread of SDL, which needs a big stack too */
  setenv("SDL_THREAD_STACK_SIZE", "4194304", 0);

  /* On a PS4 with a 4K screen, the console upscales. The PS5 is always in 4K. */
  setenv("VIDEOOUT_RESOLUTION", "1080", 0);

  if(argc > MAX_ARGS) {
    argc = MAX_ARGS;
  }
  memcpy(args, argv, argc * sizeof(char *));

  mounted = mount_addcont(dirs);
  for(int i=0; i<mounted; i++) {
    args[argc++] = "-j";
    args[argc++] = dirs[i].data;
    duke3d |= has_duke3d(dirs[i].data);
  }

  /* The shareware's game data has the same names as that of the full game */
  if(!duke3d) {
    args[argc++] = "-j";
    args[argc++] = "/app0/shareware";
  }

  return eduke32_main(argc, (char **)args);
}
