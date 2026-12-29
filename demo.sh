#!/bin/sh
set -eu
redis-server --bind 127.0.0.1 --port 6379 --dir /tmp --save "" --appendonly no --maxmemory 32mb --maxmemory-policy noeviction &
redis_pid=$!
python -m gunicorn --threads 4 --bind 0.0.0.0:8000 app:app &
web_pid=$!
trap 'kill "$web_pid" "$redis_pid" 2>/dev/null || true' TERM INT EXIT
wait "$web_pid"
