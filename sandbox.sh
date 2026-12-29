#!/usr/bin/env bash
# Run only on a disposable Ubuntu runner with Pulse listening on port 8000.
set -euo pipefail
work=$(mktemp -d)
trap 'docker rm -f pulse-proxy >/dev/null 2>&1 || true; rm -rf "$work"' EXIT
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=pulse.example.org -addext 'subjectAltName=DNS:pulse.example.org' -keyout "$work/privkey.pem" -out "$work/fullchain.pem" 2>/dev/null
docker run --detach --name pulse-proxy --network host \
  -v "$PWD/nginx.conf:/etc/nginx/conf.d/default.conf:ro" \
  -v "$work:/etc/letsencrypt/live/pulse.example.org:ro" nginx:stable-alpine
docker exec pulse-proxy nginx -t
request=(curl --silent --show-error --noproxy '*' --resolve pulse.example.org:443:127.0.0.1 --cacert "$work/fullchain.pem")
"${request[@]}" --retry 5 --retry-connrefused -f https://pulse.example.org/health | grep -i true
test "$("${request[@]}" -o /dev/null -w '%{http_code}' https://pulse.example.org/metrics)" = 404
"${request[@]}" -I https://pulse.example.org/ | grep -i 'max-age=60'
test "$(curl -s --noproxy '*' -o /dev/null -w '%{http_code}' --resolve pulse.example.org:80:127.0.0.1 http://pulse.example.org/)" = 301
echo 'TLS proxy, readiness, metrics isolation, caching and redirect passed.'
