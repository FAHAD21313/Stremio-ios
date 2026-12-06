#include "core/update.h"
#include "platform/service.h"

/* The isolated probe does not start the legacy application or update subsystem. */
const char *update_current(void) {
  return "NativeServicesProbe";
}

const char *plat_device_name(void) {
  return "iOS Services Probe";
}

void plat_thread_background(int priority) {
  (void)priority;
}
