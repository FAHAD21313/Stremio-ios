/* iOS: the libraries the app loads by name elsewhere (curl, the torrent engine, the downloader, the seek previews'
   decoders) are linked into the app itself here, so an install tool has one program to sign. This header goes in
   front of every app source (-include): dlopen and dlsym by those names answer from a table (dlshim.c); any other
   name goes to the system's own. */
#ifndef SB_IOS_DLSHIM_H
#define SB_IOS_DLSHIM_H
#ifndef __ASSEMBLER__
#ifdef __cplusplus
extern "C" {
#endif
void *sb_ios_dlopen(const char *path, int mode);
void *sb_ios_dlsym(void *handle, const char *symbol);
int sb_ios_dlclose(void *handle);
#ifdef __cplusplus
}
#endif
#define dlopen sb_ios_dlopen
#define dlsym sb_ios_dlsym
#define dlclose sb_ios_dlclose
#endif
#endif
