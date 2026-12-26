#!/bin/bash
set -Eeuo pipefail

public_port="${PORT:-10000}"
if ! [[ "$public_port" =~ ^[0-9]+$ ]] || (( public_port < 1 || public_port > 65535 || public_port == 3000 || public_port == 8080 || public_port == 8081 )); then
    echo "PORT must be a valid TCP port other than 3000, 8080 or 8081" >&2
    exit 1
fi

sed "s/__PORT__/$public_port/g" /opt/aem-proxy/nginx.conf.template > /tmp/aem-nginx.conf
nginx -t -c /tmp/aem-nginx.conf

pids=()
cleanup() {
    trap - TERM INT EXIT
    if ((${#pids[@]})); then
        kill -TERM "${pids[@]}" 2>/dev/null || true
        wait "${pids[@]}" 2>/dev/null || true
    fi
}
trap cleanup EXIT
trap 'exit 0' TERM INT

# Each loop owns one child. A slow or restarting Author must not take the shop down.
supervise() {
    trap - EXIT
    child=""
    stop_child() {
        if [[ -n "$child" ]]; then
            kill -TERM "$child" 2>/dev/null || true
            wait "$child" 2>/dev/null || true
        fi
        exit 0
    }
    trap stop_child TERM INT
    while true; do
        "$@" &
        child=$!
        wait "$child" || true
        child=""
        echo "$1 exited, restarting in 5s" >&2
        sleep 5
    done
}
supervise /aem/run-tini.sh &
pids+=("$!")
supervise java -Xms16m -Xmx64m --add-modules jdk.httpserver -cp /opt/dummy-backend HelloWorldServer &
pids+=("$!")
BIND_HOST=127.0.0.1 PORT=3000 supervise node --max-old-space-size=96 /opt/market-api/server.mjs &
pids+=("$!")
nginx -c /tmp/aem-nginx.conf -g 'daemon off;' &
proxy=$!
pids+=("$proxy")
echo "Demo Lab proxy listening on $public_port"

# Observe readiness without terminating healthy siblings during Author startup.
while kill -0 "$proxy" 2>/dev/null; do
    aem_status=$(curl --noproxy '*' --silent --output /dev/null --write-out '%{http_code}' --max-time 2 \
        http://127.0.0.1:8080/libs/granite/core/content/login.html || true)
    if [[ "$aem_status" =~ ^[23][0-9][0-9]$ || "$aem_status" == 401 || "$aem_status" == 403 ]]; then
        echo "AEM ready behind the proxy"
        break
    fi
    echo "Waiting for AEM on port 8080 (HTTP $aem_status)"
    for ((i=0; i<15; i++)); do
        kill -0 "$proxy" 2>/dev/null || break
        sleep 2
    done
done
wait "$proxy" || true
exit 1
