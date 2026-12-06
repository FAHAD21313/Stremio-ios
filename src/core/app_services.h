#ifndef SB_APP_SERVICES_H
#define SB_APP_SERVICES_H

#include <stdint.h>

/* Run on the app's existing C owner. Returns network and metadata time in milliseconds. */
uint32_t app_services_pump(int foreground);

#endif
