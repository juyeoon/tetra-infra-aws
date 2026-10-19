#!/usr/bin/env bash
# CloudFront Function 테스트 (도메인 연결 없이 실행 가능)
# 사용: ENV=dev ./run.sh [DEVELOPMENT|LIVE]
#
# 사전 준비: dev KVS에 테스트 키 3개 (한 번만, router·api-gate 테스트 공용)
#   값은 항상 전체를 쓴다(put-key는 덮어쓰기, 부분 수정 없음)
#   KVS_ARN=$(aws cloudfront describe-key-value-store --name tetra-dev-router-kvs --query KeyValueStore.ARN --output text)
#   put() { ETAG=$(aws cloudfront-keyvaluestore describe-key-value-store --kvs-arn $KVS_ARN --query ETag --output text)
#           aws cloudfront-keyvaluestore put-key --kvs-arn $KVS_ARN --if-match $ETAG --key "$1" --value "$2"; }
#   put abcd1234.testtenant01 '{"eventId":1,"active":true,"entryOpen":true}'    # 입장 가능
#   put pend5678.testtenant01 '{"eventId":2,"active":true,"entryOpen":false}'   # 호스팅 중, 입장 전
#   put zzzz9999.testtenant01 '{"eventId":3,"active":false,"entryOpen":false}'  # 종료
set -euo pipefail

ENV="${ENV:-dev}"
STAGE="${1:-DEVELOPMENT}"
NAME="tetra-${ENV}-router"
ETAG=$(aws cloudfront describe-function --name "$NAME" --stage "$STAGE" --query ETag --output text)
TMP=$(mktemp -d)
FAIL=0

# host | uri | 기대값(재작성된 uri 또는 404)
CASES=(
  "abcd1234.testtenant01.tetraops.cloud|/|/1/index.html"
  "abcd1234.testtenant01.tetraops.cloud|/queue|/1/index.html"
  "abcd1234.testtenant01.tetraops.cloud|/issue|/1/index.html"
  "abcd1234.testtenant01.tetraops.cloud|/event.json|/1/event.json"
  "abcd1234.testtenant01.tetraops.cloud|/banner.png|/1/banner.png"
  "abcd1234.testtenant01.tetraops.cloud|/app-assets/index-a1b2c3.js|/1/app-assets/index-a1b2c3.js"
  "ABCD1234.TestTenant01.tetraops.cloud|/|/1/index.html"
  "pend5678.testtenant01.tetraops.cloud|/|/2/index.html"
  "pend5678.testtenant01.tetraops.cloud|/event.json|/2/event.json"
  "zzzz9999.testtenant01.tetraops.cloud|/|404"
  "nokey999.testtenant01.tetraops.cloud|/|404"
  "abcd1234.testtenant01.tetraops.cloud|/../2/index.html|404"
  "short.testtenant01.tetraops.cloud|/|404"
  "d111111abcdef8.cloudfront.net|/|404"
)

for c in "${CASES[@]}"; do
  IFS='|' read -r host uri want <<< "$c"
  cat > "$TMP/ev.json" <<EOF
{"version":"1.0","context":{"eventType":"viewer-request"},"viewer":{"ip":"1.2.3.4"},
 "request":{"method":"GET","uri":"$uri","querystring":{},"headers":{"host":{"value":"$host"}},"cookies":{}}}
EOF
  out=$(aws cloudfront test-function --name "$NAME" --if-match "$ETAG" --stage "$STAGE" \
        --event-object "fileb://$TMP/ev.json" --query TestResult.FunctionOutput --output text)
  if [[ "$want" == "404" ]]; then
    got=$(echo "$out" | jq -r '.response.statusCode // "pass"')
  else
    got=$(echo "$out" | jq -r '.request.uri // .response.statusCode')
  fi
  if [[ "$got" == "$want" ]]; then echo "OK   $host$uri -> $got"
  else echo "FAIL $host$uri -> $got (want $want)"; FAIL=1; fi
done

rm -rf "$TMP"
exit $FAIL
