// tetra-{env}-api-gate  (CloudFront Function, runtime cloudfront-js-2.0, viewer request)
// 붙는 곳: cursor behavior(/api/issuance/events/*/queue/cursor)와 /api/* behavior 둘 다
//   (behavior는 처음 맞는 하나만 적용되므로 cursor에도 따로 붙여야 함)
//
// 경로는 바꾸지 않고 통과 / 차단만 한다. KVS는 router와 같은 것을 쓴다.
//   /api/issuance/time           → 게이트 판정 전에 Function 이 바로 답한다 (Host · KVS 를 보지 않음)
//     GET 200 {"now":<epoch ms>} application/json, HEAD 200 본문 없음, 그 밖의 메서드 405 Allow: GET, HEAD
//     화면이 서버 시각을 보정한다 — Pod 가 뜨기 전(준비 T-90 전)에도, 입장 전 · 종료 뒤에도 같은 응답 (2026-10-28)
//   키 없음, active != true      → 404  x-tetra-gate: closed        (종료와 없음을 구분하지 않음)
//   active=true, entryOpen!=true → 503  x-tetra-gate: entry-closed  + Retry-After
//     단, 세션 발급 경로(페이지 이동)는 302 Location: /?entry=pending
//   active=true, entryOpen=true  → 통과 + 헤더 x-tetra-event-id = eventId (사용자가 보낸 같은 헤더는 덮어씀)
//     발급 ALB 의 이벤트 규칙이 이 헤더로 이벤트 Pod 를 고른다 (CloudFront 가 /api/* 에 Host 를 넘기지 않으므로 — 2026-10-17)
// 게이트 응답은 모두 본문 없음. 시간 응답까지 모두 Cache-Control: no-store
// (viewer request에서 만든 응답은 CloudFront가 캐시하지 않음. no-store는 브라우저용)
//
// Terraform templatefile()로 읽는다. JS 템플릿 리터럴은 쓰지 않는다.

import cf from 'cloudfront';

const kvs = cf.kvs('${kvs_id}');

const SLUG_RE = /^[a-z0-9]{8}$/;
const TENANT_RE = /^[a-z0-9]{12}$/;

// 백엔드 실제 경로로 확인 필요 (지침: GET /api/issuance/session?JWT=)
const SESSION_PATH = '/api/issuance/session';
const PENDING_LOCATION = '/?entry=pending';
const RETRY_AFTER_SEC = '10'; // 프런트가 여기에 지터를 더해 재시도

// 서버 시각 응답 (issuance 웹 serverTime.ts 가 3번 묻고 왕복이 가장 짧은 값으로 보정)
const TIME_PATH = '/api/issuance/time';

function timeResponse(method) {
  const response = {
    statusCode: 200,
    statusDescription: 'OK',
    headers: {
      'content-type': { value: 'application/json' },
      'cache-control': { value: 'no-store' }
    }
  };
  // Date 는 한 번 실행하는 동안 Function 시작 시각으로 고정된다(밀리초)
  if (method === 'GET') response.body = { encoding: 'text', data: JSON.stringify({ now: Date.now() }) };
  return response;
}

function timeMethodNotAllowed() {
  return {
    statusCode: 405,
    statusDescription: 'Method Not Allowed',
    headers: {
      'cache-control': { value: 'no-store' },
      allow: { value: 'GET, HEAD' }
    }
  };
}

function gateResponse(statusCode, statusDescription, reason, extraHeaders) {
  const headers = {
    'cache-control': { value: 'no-store' },
    'x-tetra-gate': { value: reason }
  };
  if (extraHeaders) {
    for (const name in extraHeaders) headers[name] = extraHeaders[name];
  }
  return { statusCode: statusCode, statusDescription: statusDescription, headers: headers };
}

function closed() {
  return gateResponse(404, 'Not Found', 'closed');
}

function entryClosed(uri) {
  if (uri === SESSION_PATH || uri === SESSION_PATH + '/') {
    return gateResponse(302, 'Found', 'entry-closed', {
      location: { value: PENDING_LOCATION }
    });
  }
  return gateResponse(503, 'Service Unavailable', 'entry-closed', {
    'retry-after': { value: RETRY_AFTER_SEC }
  });
}

async function handler(event) {
  const request = event.request;

  // 시간 응답은 게이트보다 먼저 — 이벤트 상태와 상관없이 같은 응답이라 이벤트 존재 여부를 드러내지 않는다
  if (request.uri === TIME_PATH) {
    if (request.method === 'GET' || request.method === 'HEAD') return timeResponse(request.method);
    return timeMethodNotAllowed();
  }

  const host = request.headers.host;
  if (!host) return closed();

  const labels = host.value.toLowerCase().split('.');
  if (labels.length < 3) return closed();
  const slug = labels[0];
  const tenantId = labels[1];
  if (!SLUG_RE.test(slug) || !TENANT_RE.test(tenantId)) return closed();

  // KVS 값: {"eventId":1043,"active":true,"entryOpen":true}
  let entry;
  try {
    entry = await kvs.get(slug + '.' + tenantId, { format: 'json' });
  } catch (e) {
    return closed(); // 키 없음, 파싱 실패, KVS 오류 모두 차단(fail closed)
  }
  if (!entry || entry.active !== true) return closed();

  const eventId = entry.eventId;
  if (typeof eventId !== 'number' || eventId < 1 || eventId % 1 !== 0) return closed();

  if (entry.entryOpen !== true) return entryClosed(request.uri);

  // 라우팅 헤더 — 사용자가 같은 이름을 보냈어도 KVS 값으로 덮어쓴다(다른 이벤트로 보낼 수 없게)
  request.headers['x-tetra-event-id'] = { value: String(eventId) };
  return request; // 경로·쿼리 그대로 ALB로
}
