#ifndef SB_SERVICE_CLOCK_H
#define SB_SERVICE_CLOCK_H

#include <stdint.h>
#include <time.h>

static inline uint64_t service_clock_ms(void) {
  struct timespec now;
  clock_gettime(CLOCK_MONOTONIC, &now);
  return (uint64_t)now.tv_sec * 1000 + (uint64_t)now.tv_nsec / 1000000;
}

#endif
