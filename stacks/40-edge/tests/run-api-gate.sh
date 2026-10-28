#!/usr/bin/env bash
# api-gate Function 테스트 (도메인 연결 없이 실행 가능)
# 사용: ENV=dev ./run-api-gate.sh [DEVELOPMENT|LIVE]
# 사전 준비: run.sh 상단의 테스트 키 3개 (abcd1234 열림 / pend5678 입장 전 / zzzz9999 종료)
#   시간 응답(TIME_CASES)은 KVS 를 보지 않으므로 키 없이도 통과해야 한다
set -euo pipefail

ENV="${ENV:-dev}"
STAGE="${1:-DEVELOPMENT}"
NAME="tetra-${ENV}-api-gate"
ETAG=$(aws cloudfront describe-function --name "$NAME" --stage "$STAGE" --query ETag --output text)
TMP=$(mktemp -d)
FAIL=0
T=testtenant01.tetraops.cloud

# host | uri | 기대값: "pass <x-tetra-event-id>"(통과, uri 그대로 + 라우팅 헤더) 또는 "상태코드 x-tetra-gate [location|retry-after]"
# host 앞에 "spoof:" 를 붙이면 사용자가 x-tetra-event-id: 999 를 보낸 요청 — KVS 값으로 덮어써져야 한다
CASES=(
  "abcd1234.$T|/api/issuance/events/1/ticket|pass 1"
  "abcd1234.$T|/api/issuance/events/1/queue/cursor|pass 1"
  "abcd1234.$T|/api/issuance/session|pass 1"
  "spoof:abcd1234.$T|/api/issuance/events/1/ticket|pass 1"
  "spoof:pend5678.$T|/api/issuance/events/2/ticket|503 entry-closed 10"
  "pend5678.$T|/api/issuance/events/2/ticket|503 entry-closed 10"
  "pend5678.$T|/api/issuance/events/2/queue/cursor|503 entry-closed 10"
  "pend5678.$T|/api/issuance/session|302 entry-closed /?entry=pending"
  "pend5678.$T|/api/issuance/time/|503 entry-closed 10"
  "zzzz9999.$T|/api/issuance/events/3/ticket|404 closed -"
  "zzzz9999.$T|/api/issuance/session|404 closed -"
  "nokey999.$T|/api/issuance/events/1/ticket|404 closed -"
  "d111111abcdef8.cloudfront.net|/api/x|404 closed -"
)

for c in "${CASES[@]}"; do
  IFS='|' read -r host uri want <<< "$c"
  extra=""
  if [[ "$host" == spoof:* ]]; then host="${host#spoof:}"; extra=',"x-tetra-event-id":{"value":"999"}'; fi
  cat > "$TMP/ev.json" <<EOF
{"version":"1.0","context":{"eventType":"viewer-request"},"viewer":{"ip":"1.2.3.4"},
 "request":{"method":"GET","uri":"$uri","querystring":{"JWT":{"value":"x"}},"headers":{"host":{"value":"$host"}$extra},"cookies":{}}}
EOF
  out=$(aws cloudfront test-function --name "$NAME" --if-match "$ETAG" --stage "$STAGE" \
        --event-object "fileb://$TMP/ev.json" --query TestResult.FunctionOutput --output text)
  got=$(echo "$out" | jq -r '
    if .response then
      "\(.response.statusCode) \(.response.headers["x-tetra-gate"].value) \(
        .response.headers.location.value // .response.headers["retry-after"].value // "-")"
    else (if .request.uri == "'"$uri"'" then "pass \(.request.headers["x-tetra-event-id"].value // "-")" else "rewritten:" + .request.uri end) end')
  if [[ "$got" == "$want" ]]; then echo "OK   $host$uri -> $got"
  else echo "FAIL $host$uri -> $got (want $want)"; FAIL=1; fi
done

# 시간 응답 — 게이트보다 먼저라 Host · 이벤트 상태와 상관없이 같은 결과
# host | method | 기대값: "상태코드 content-type cache-control 나머지"
#   나머지 = now(본문 {"now":<정수>}) / -(본문 없음) / Allow 값(405)
TIME_CASES=(
  "abcd1234.$T|GET|200 application/json no-store now"
  "pend5678.$T|GET|200 application/json no-store now"
  "zzzz9999.$T|GET|200 application/json no-store now"
  "nokey999.$T|GET|200 application/json no-store now"
  "d111111abcdef8.cloudfront.net|GET|200 application/json no-store now"
  "abcd1234.$T|HEAD|200 application/json no-store -"
  "abcd1234.$T|POST|405 - no-store GET, HEAD"
)

for c in "${TIME_CASES[@]}"; do
  IFS='|' read -r host method want <<< "$c"
  cat > "$TMP/ev.json" <<EOF
{"version":"1.0","context":{"eventType":"viewer-request"},"viewer":{"ip":"1.2.3.4"},
 "request":{"method":"$method","uri":"/api/issuance/time","querystring":{},"headers":{"host":{"value":"$host"}},"cookies":{}}}
EOF
  res=$(aws cloudfront test-function --name "$NAME" --if-match "$ETAG" --stage "$STAGE" \
        --event-object "fileb://$TMP/ev.json" --query TestResult --output json)
  cu=$(echo "$res" | jq -r '.ComputeUtilization')
  got=$(echo "$res" | jq -r '.FunctionOutput | fromjson |
    if .response then .response as $r |
      ($r.body | if type == "object" then .data elif type == "string" then . else null end) as $b |
      "\($r.statusCode) \($r.headers["content-type"].value // "-") \($r.headers["cache-control"].value // "-") \(
        if $r.headers.allow then $r.headers.allow.value
        elif $b == null then "-"
        else ($b | try fromjson catch {} | if (.now | type) == "number" and .now == (.now | floor) then "now" else "bad-body:" + $b end)
        end)"
    else "pass:" + .request.uri end')
  if [[ "$got" == "$want" ]]; then echo "OK   $method $host/api/issuance/time -> $got (compute $cu)"
  else echo "FAIL $method $host/api/issuance/time -> $got (want $want)"; FAIL=1; fi
done

rm -rf "$TMP"
exit $FAIL
