#include "ServiceProbe.h"
#include "core/net.h"
#include "core/service_clock.h"
#include "core/store.h"
#include <stdio.h>
#include <string.h>

static const char *const probe_key = "nativeServicesProbe";
static SBProbeResult result = SBProbePending;
static int started, checking_store;
static uint64_t next_read;
static char state_path[1100];
static const char *expected_value;

static void fixture_loaded(int status, const unsigned char *body, size_t len, void *context) {
  (void)len;
  (void)context;
  cJSON *json = status == 200 ? net_json(body) : NULL;
  int valid = cJSON_IsTrue(cJSON_GetObjectItemCaseSensitive(json, "ok"));
  net_json_free(json);
  if (!valid) {
    result = SBProbeFailed;
    return;
  }

  /* Expect a different value on each launch, including when an earlier state file exists. */
  const char *previous = store_get(probe_key, "");
  expected_value = strcmp(previous, "1") == 0 ? "0" : "1";
  store_set(probe_key, expected_value);
  checking_store = 1;
  next_read = service_clock_ms() + 1600;
}

static void state_loaded(int status, const unsigned char *body, size_t len, void *context) {
  (void)len;
  (void)context;
  cJSON *json = status == 200 ? net_json(body) : NULL;
  const char *value = cJSON_GetStringValue(cJSON_GetObjectItemCaseSensitive(json, probe_key));
  if (value && strcmp(value, expected_value) == 0) {
    result = SBProbePassed;
  } else {
    /* Serialization is scheduled by store_pump. The writer can finish after that tick. */
    next_read = service_clock_ms() + 250;
  }
  net_json_free(json);
}

SBProbeResult sb_probe_start(const char *directory, const char *ca_file, const char *fixture) {
  if (started) return result;
  started = 1;
  if (strlen(directory) >= 1024 || !net_init(ca_file)) {
    result = SBProbeFailed;
    return result;
  }

  snprintf(state_path, sizeof state_path, "%s/state.json", directory);
  store_init(directory);
  net_file(fixture, fixture_loaded, NULL);
  return result;
}

SBProbeResult sb_probe_pump(void) {
  if (!started || result != SBProbePending) return result;
  net_pump();
  store_pump();
  if (result == SBProbePending && checking_store && next_read && service_clock_ms() >= next_read) {
    next_read = 0;
    net_file(state_path, state_loaded, NULL);
  }
  return result;
}
