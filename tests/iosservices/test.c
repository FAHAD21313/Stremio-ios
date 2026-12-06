#include "ServiceProbe.h"
#include "core/net.h"
#include "core/service_clock.h"
#include <assert.h>
#include <pthread.h>
#include <string.h>

static int received_http;

static void received(int status, const unsigned char *body, size_t len, void *context) {
  assert(pthread_equal(*(pthread_t *)context, pthread_self()));
  assert(status == 200 && len == 2 && memcmp(body, "ok", 2) == 0);
  ++received_http;
}

int main(int argc, char **argv) {
  assert(argc == 4 || argc == 5);
  assert(sb_probe_pump() == SBProbePending);
  assert(sb_probe_start(argv[1], NULL, argv[2]) == SBProbePending);
  assert(sb_probe_start(argv[1], NULL, argv[2]) == SBProbePending);

  pthread_t owner = pthread_self();
  if (argc == 5) net_get_timeout(argv[4], 5000, received, &owner);

  SBProbeResult expected = strcmp(argv[3], "pass") == 0 ? SBProbePassed : SBProbeFailed;
  uint64_t deadline = service_clock_ms() + 10000;
  SBProbeResult result;
  do {
    result = sb_probe_pump();
    if (result != SBProbePending) {
      if (argc != 5 || received_http) break;
      net_pump();
    }
    struct timespec pause = { .tv_nsec = 10000000 };
    nanosleep(&pause, NULL);
  } while (service_clock_ms() < deadline);

  assert(result == expected);
  assert(received_http == (argc == 5));
  assert(sb_probe_pump() == expected);
  return 0;
}
