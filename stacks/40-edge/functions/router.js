// tetra-{env}-router  (CloudFront Function, runtime cloudfront-js-2.0, viewer request)
// 붙는 곳: multi-tenant distribution의 기본(*) behavior (S3 오리진, 오리진 경로 /events/live)
//
// 1. Host 앞 두 라벨 {slug}.{tenant_id} 로 KVS 조회
// 2. 키 없음 / active=false / 값 이상 → 404 본문 없음 (존재 여부를 드러내지 않음)
// 3. 확장자 없는 경로(/, /queue, /issue)는 /index.html 로
// 4. 앞에 /{event_id} 만 붙인다. /events/live 는 오리진 경로가 붙이므로 넣지 않는다
//
// 이 파일은 Terraform templatefile()로 읽는다. ${kvs_id} 만 치환되므로
// JS 템플릿 리터럴(백틱 + 달러 중괄호)은 쓰지 않는다.

import cf from 'cloudfront';

const kvs = cf.kvs('${kvs_id}');

// slug: event.slug CHAR(8) CSPRNG 소문자·숫자 / tenant_id: CHAR(12) 소문자·숫자
const SLUG_RE = /^[a-z0-9]{8}$/;
const TENANT_RE = /^[a-z0-9]{12}$/;

function notFound() {
  return { statusCode: 404, statusDescription: 'Not Found' };
}

async function handler(event) {
  const request = event.request;
  const host = request.headers.host;
  if (!host) return notFound();

  // {slug}.{tenant_id}.tetraops.cloud → 앞 두 라벨만 본다(루트 도메인은 보지 않음)
  const labels = host.value.toLowerCase().split('.');
  if (labels.length < 3) return notFound();
  const slug = labels[0];
  const tenantId = labels[1];
  // 형식이 다르면 KVS를 조회하지 않고 바로 차단
  if (!SLUG_RE.test(slug) || !TENANT_RE.test(tenantId)) return notFound();

  // KVS 값: {"eventId":1043,"active":true,"entryOpen":false}  (entryOpen은 api-gate만 읽음)
  let entry;
  try {
    entry = await kvs.get(slug + '.' + tenantId, { format: 'json' });
  } catch (e) {
    return notFound(); // 키 없음, JSON 파싱 실패, KVS 오류 모두 차단(fail closed)
  }
  if (!entry || entry.active !== true) return notFound();

  const eventId = entry.eventId;
  if (typeof eventId !== 'number' || eventId < 1 || eventId % 1 !== 0) return notFound();

  // 다른 이벤트 폴더로 빠져나가는 경로 차단
  let uri = request.uri;
  if (uri.indexOf('..') !== -1 || uri.indexOf('//') !== -1) return notFound();

  // SPA 복구: 마지막 세그먼트에 확장자가 없으면 index.html
  // (/event.json, /banner.png, /app-assets/... 는 그대로)
  const last = uri.substring(uri.lastIndexOf('/') + 1);
  if (last === '' || last.indexOf('.') === -1) uri = '/index.html';

  request.uri = '/' + eventId + uri;
  return request;
}
