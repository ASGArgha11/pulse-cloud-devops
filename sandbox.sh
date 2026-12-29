#!/usr/bin/env bash
# Run only on a disposable Ubuntu runner with Pulse listening on port 8000.
set -euo pipefail
work=$(mktemp -d)
trap 'docker rm -f pulse-proxy >/dev/null 2>&1 || true; rm -rf "$work"' EXIT
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=pulse.example.org -addext 'subjectAltName=DNS:pulse.example.org' -keyout "$work/privkey.pem" -out "$work/fullchain.pem" 2>/dev/null
# Keep test listeners separate from any services preinstalled on the runner.
sed -e 's/listen 80;/listen 127.0.0.1:18080;/' -e 's/listen 443 ssl;/listen 127.0.0.1:18443 ssl;/' nginx.conf > "$work/test.conf"
docker run --detach --name pulse-proxy --network host \
  -v "$work/test.conf:/etc/nginx/conf.d/default.conf:ro" \
  -v "$work:/etc/letsencrypt/live/pulse.example.org:ro" nginx:stable-alpine
docker exec pulse-proxy nginx -t
trap 'docker logs pulse-proxy 2>&1 | tail -30' ERR
request=(curl --silent --show-error --noproxy '*' --resolve pulse.example.org:18443:127.0.0.1 --cacert "$work/fullchain.pem")
"${request[@]}" --retry 5 --retry-connrefused -f https://pulse.example.org:18443/health | grep -i true
test "$("${request[@]}" -o /dev/null -w '%{http_code}' https://pulse.example.org:18443/metrics)" = 404
"${request[@]}" -I https://pulse.example.org:18443/ | grep -i 'max-age=60'
test "$(curl -s --noproxy '*' -o /dev/null -w '%{http_code}' --resolve pulse.example.org:18080:127.0.0.1 http://pulse.example.org:18080/)" = 301
echo 'TLS proxy, readiness, metrics isolation, caching and redirect passed.'
