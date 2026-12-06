#ifndef SB_PLATFORM_SERVICE_H
#define SB_PLATFORM_SERVICE_H

/* Device name for logs, and the worker's relative priority. Neither requires a window. */
const char *plat_device_name(void);
void plat_thread_background(int priority);

#endif
