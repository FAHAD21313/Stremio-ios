#ifndef SB_IOS_SERVICE_PROBE_H
#define SB_IOS_SERVICE_PROBE_H

/* These calls share one process-lifetime C runtime and require one serial owner. */
typedef enum {
  SBProbePending,
  SBProbePassed,
  SBProbeFailed
} SBProbeResult;

SBProbeResult sb_probe_start(const char *directory, const char *ca_file, const char *fixture);
SBProbeResult sb_probe_pump(void);

#endif
