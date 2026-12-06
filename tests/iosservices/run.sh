#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
bridge="$root/ios/Native/Bridge"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT

if [[ "$(uname -s)" == Darwin ]]; then
  curl_flags=(-lcurl)
  platform_flags=(-D_DARWIN_C_SOURCE -DSB_MAC)
else
  curl_flags=(-ldl)
  platform_flags=(-D_GNU_SOURCE)
fi

"${CC:-cc}" -std=c11 -pthread "${platform_flags[@]}" \
  -I"$root/src" -I"$root/third_party/cjson" -I"$bridge" \
  "$root/tests/iosservices/test.c" "$bridge/ServiceProbe.c" "$bridge/ServicePlatform.c" \
  "$root/src/core/net.c" "$root/src/core/store.c" "$root/third_party/cjson/cJSON.c" \
  "${curl_flags[@]}" -lm -o "$work/test"

"${CC:-cc}" -std=c11 "${platform_flags[@]}" -DSB_PHONE=1 -I"$root/src" -I"$root/third_party/cjson" \
  "$root/tests/iosservices/lifecycle.c" "$root/src/core/app_services.c" -o "$work/lifecycle"
"$work/lifecycle"

mkdir "$work/data"
fixture="$root/ios/Native/Resources/ServiceProbe.json"
python3 - "$work/test" "$work/data" "$fixture" <<'PY'
from http.server import BaseHTTPRequestHandler, HTTPServer
import subprocess
import sys
from threading import Thread


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Length", "2")
        self.end_headers()
        self.wfile.write(b"ok")


with HTTPServer(("127.0.0.1", 0), Handler) as server:
    worker = Thread(target=server.serve_forever)
    worker.start()
    try:
        subprocess.run(
            [*sys.argv[1:], "pass", f"http://127.0.0.1:{server.server_port}/"],
            check=True,
            timeout=15,
        )
    finally:
        server.shutdown()
        worker.join()
PY
"$work/test" "$work/data" "$fixture" pass
python3 - "$work/data/state.json" <<'PY'
import json
import sys

with open(sys.argv[1]) as f:
    assert json.load(f)["nativeServicesProbe"] == "0"
PY
"$work/test" "$work/data" "$work/missing.json" fail
printf '{"ok": false}\n' > "$work/bad.json"
"$work/test" "$work/data" "$work/bad.json" fail
echo "C service order, callback delivery and disk persistence passed with no SDL or render loop"
