#!/bin/sh
# Run with nginx and curl inside a disposable container.
set -eu
cd "$(dirname "$0")"
sed -e 's/__PORT__/10000/g' -e '/^http {/a\
    server { listen 127.0.0.1:8080; absolute_redirect off; location = /aem/start.html { if ($arg_session = "") { return 401; } return 200 "author:$request_uri"; } location = /go { return 302 /libs/login; } location = /local { return 302 http://127.0.0.1:8080/welcome; } location / { return 200 "author:$request_uri"; } }\
    server { listen 127.0.0.1:3000; location = /api/return { absolute_redirect off; return 303 /api/mercadolibre/status; } location / { return 200 "market:$request_method:$request_uri"; } }\
    server { listen 127.0.0.1:8081; return 200 "java:$request_uri"; }
' nginx.conf.template >/tmp/test.conf
nginx -t -c /tmp/test.conf
nginx -c /tmp/test.conf
trap 'nginx -s quit -c /tmp/test.conf' EXIT
base=http://127.0.0.1:10000
check() {
    result=$(curl -fsS "$base$1")
    [ "$result" = "$2" ] || { echo "$1 got $result, expected $2"; exit 1; }
}
redirect() {
    result=$(curl -fsS -o /dev/null -w '%{http_code} %{redirect_url}' "$base$1")
    [ "$result" = "$2 $base$3" ] || { echo "$1 got $result"; exit 1; }
}
curl -fsS "$base/" | grep -q 'href="/aem-author/"'
redirect '/aem-author?x=1' 308 '/aem-author/?x=1'
redirect /aem-author/go 302 /aem-author/libs/login
redirect /aem-author/local 302 /aem-author/welcome
redirect /aem-author/ 302 '/aem-author/libs/granite/core/content/login.html?resource=%2Faem-author%2Faem%2Fstart.html'
check '/aem-author/?session=ok' 'author:/aem/start.html?session=ok'
check /aem-author/libs/granite/core/content/login.html author:/libs/granite/core/content/login.html
check '/aem-author/editor.html/content/a.html?q=1' 'author:/editor.html/content/a.html?q=1'
check /aem-author/api/hello author:/api/hello
check /libs/login author:/libs/login
check /api java:/
check /api/hello java:/hello
redirect /arimarket360 308 /arimarket360/
redirect /arimarket360/api/return 303 /arimarket360/api/mercadolibre/status
check /arimarket360/api/hello market:GET:/api/hello
check '/arimarket360/api/mercadolibre/callback?code=x' 'market:GET:/api/mercadolibre/callback?code=x'
shop() { curl -sS -H 'Host: arimarket360.com' "$@"; }
[ "$(shop -o /dev/null -w '%{http_code}' "$base/aem-author/")" = 404 ]
[ "$(shop -o /dev/null -w '%{http_code}' "$base/libs/login")" = 404 ]
shop -D - -o /dev/null "$base/?campaign=1" | grep -Fi 'Location: /arimarket360/?campaign=1'
shop "$base/arimarket360/" | grep -q 'Tienda demo'
curl -fsS "$base/arimarket360/app.js" | grep -Fq './api/hello'
[ "$(shop -X POST "$base/api/mercadolibre/notifications")" = market:POST:/api/mercadolibre/notifications ]
[ "$(shop "$base/api/hello")" = market:GET:/api/hello ]
echo "Demo Lab routing OK"
