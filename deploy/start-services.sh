#!/bin/bash
set -Eeuo pipefail

public_port="${PORT:-8080}"
if ! [[ "$public_port" =~ ^[0-9]+$ ]] || (( public_port < 1 || public_port > 65535 || public_port == 4502 || public_port == 8081 )); then
    echo "PORT must be a valid TCP port other than 4502 or 8081" >&2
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

# Keep the base image launcher and JVM settings; change only AEM's HTTP port.
export AEM_START_OPTS="${AEM_START_OPTS//-p 8080/-p 4502}"
/aem/run-tini.sh &
pids+=("$!")
java -Xms16m -Xmx64m --add-modules jdk.httpserver -cp /opt/dummy-backend HelloWorldServer &
pids+=("$!")
nginx -c /tmp/aem-nginx.conf -g 'daemon off;' &
pids+=("$!")
echo "Proxy listening on port $public_port: /api -> Java, other paths -> AEM"

# Bind the public port promptly for Render's port discovery, then track AEM's
# slower first startup. The Java API is available while AEM initializes.
ready=false
deadline=$((SECONDS + 840))
next_report=$SECONDS
while ((SECONDS < deadline)); do
    for pid in "${pids[@]}"; do
        if ! kill -0 "$pid" 2>/dev/null; then
            echo "An upstream process exited during startup" >&2
            exit 1
        fi
    done
    aem_status=$(curl --noproxy '*' --silent --output /dev/null --write-out '%{http_code}' --max-time 2 \
        http://127.0.0.1:4502/libs/granite/core/content/login.html || true)
    if [[ "$aem_status" =~ ^[23][0-9][0-9]$ || "$aem_status" == 401 || "$aem_status" == 403 ]] \
        && curl --noproxy '*' --fail --silent --output /dev/null --max-time 2 http://127.0.0.1:8081/; then
        ready=true
        break
    fi
    if ((SECONDS >= next_report)); then
        echo "Waiting for AEM on port 4502 (HTTP $aem_status)"
        next_report=$((SECONDS + 30))
    fi
    sleep 1
done
if [[ "$ready" != true ]]; then
    echo "Timed out waiting for AEM and the dummy backend" >&2
    exit 1
fi

echo "AEM and Java backend are ready behind the proxy"
set +e
wait -n "${pids[@]}"
status=$?
set -e
# A critical process exiting, even successfully, should restart the container.
if ((status == 0)); then status=1; fi
exit "$status"
