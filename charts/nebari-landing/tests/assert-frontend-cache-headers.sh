#!/usr/bin/env bash
# Runs nginx with the chart-rendered nginx.conf and checks the Cache-Control
# header on real responses. Requires helm, ruby, docker, and curl.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
image="$(awk '$1 == "FROM" && $2 ~ /^nginx:/ { print $2 }' "$root/frontend/Dockerfile")"
work="$(mktemp -d)"
container=""
cleanup() {
  if [ -n "$container" ]; then docker rm -f "$container" >/dev/null 2>&1 || true; fi
  rm -rf "$work"
}
trap cleanup EXIT

helm template nebari-landing "$root/charts/nebari-landing" --namespace nebari-system \
  --set frontend.port=8080 \
  --show-only templates/frontend/configmap.yaml >"$work/configmap.yaml"
mkdir -p "$work/html/assets"
ruby -ryaml -e '
  data = YAML.load_file(ARGV[0]).fetch("data")
  File.write(File.join(ARGV[1], "nginx.conf"), data.fetch("nginx.conf"))
  File.write(File.join(ARGV[1], "html/config.json"), data.fetch("config.json"))
' "$work/configmap.yaml" "$work"
echo '<!doctype html>' >"$work/html/index.html"
echo '1' >"$work/html/assets/index-abc123.js"
chmod -R a+rX "$work"

# nginx resolves the webapi host at startup, so it needs an address.
container="$(docker run -d -p 127.0.0.1::8080 \
  --add-host nebari-landing-webapi.nebari-system.svc.cluster.local:127.0.0.1 \
  -v "$work/nginx.conf:/etc/nginx/nginx.conf:ro" \
  -v "$work/html:/usr/share/nginx/html:ro" "$image")"
base="http://$(docker port "$container" 8080/tcp | head -n 1)"

if ! curl -sf --retry 20 --retry-delay 1 --retry-all-errors -o /dev/null "$base/healthz"; then
  echo "nginx did not start:" >&2
  docker logs "$container" >&2
  exit 1
fi

failed=0
check() {
  local path="$1" want="$2" got
  got="$(curl -sf -D - -o /dev/null "$base$path" | tr -d '\r' \
    | awk -F': ' 'tolower($1) == "cache-control" { print $2 }' | paste -sd ';' -)"
  if [ "$got" = "$want" ]; then
    echo "ok: $path -> $got"
  else
    echo "FAIL: $path: Cache-Control is '$got', want '$want'" >&2
    failed=1
  fi
}

check / "no-cache"
check /index.html "no-cache"
check /some/spa/route "no-cache"
check /config.json "no-cache"
check /assets/index-abc123.js "max-age=31536000;public, immutable"

# Revalidation must stay cheap: an unchanged page answers 304.
etag="$(curl -sf -D - -o /dev/null "$base/" | tr -d '\r' | awk -F': ' 'tolower($1) == "etag" { print $2 }')"
status="$(curl -s -o /dev/null -w '%{http_code}' -H "If-None-Match: $etag" "$base/")"
if [ "$status" = 304 ]; then
  echo "ok: unchanged / revalidates with 304"
else
  echo "FAIL: conditional GET / returned $status, want 304" >&2
  failed=1
fi
exit "$failed"
