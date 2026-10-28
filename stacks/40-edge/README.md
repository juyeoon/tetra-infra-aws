# 40-edge

CloudFront 멀티테넌트 배포(dev `E4Z6V7C21VKLY`) · VPC Origin · KVS · Function · WAF · 로그.
CI: `stacks/40-edge/**` 나 `.gitlab-ci.yml` 이 바뀌면 MR 에서 `plan:edge`, main 에서 `plan:edge` → 수동 `apply:edge`.

## 배포 속성을 바꾸는 MR

aws provider 버그로 Terraform 이 배포(`aws_cloudfront_multitenant_distribution.this`)를 **수정하지 못한다**. 생성은 된다.

- 이슈 [#48288](https://github.com/hashicorp/terraform-provider-aws/issues/48288), 수정 PR [#49251](https://github.com/hashicorp/terraform-provider-aws/pull/49251) 미머지 — 6.70.0 까지 같은 코드 (2026-10-28 확인)
- 배포 Update 요청에서 `custom_error_response` 의 빈 `ResponseCode` · `ResponsePagePath` 를 빼고 보낸다 →
  `IllegalUpdate: The specified list of custom error responses does not exist or is not valid.` (2026-10-20 CI apply 실패)
- 블록을 지우거나 `""` 를 넣어 우회하지 않는 이유는 `distribution.tf` 의 custom_error_response 주석
- 그동안 CLI 로 바꾼 것: 10-20 커서 오리진 요청 정책 · 10-26 WAF 해제 · 10-28 WAF 재연결 — 모두 코드에 있고 10-28 plan `No changes`

### 실패하는 변경 · 안전한 변경

Terraform 은 배포 자체 속성이 바뀔 때만 배포 Update 를 보낸다. plan 에 `aws_cloudfront_multitenant_distribution.this will be updated in-place` 가 있으면 실패한다.

| 실패 — 배포 Update | 안전 — 배포를 건드리지 않음 |
|---|---|
| `comment` · `enabled` · `http_version` · `web_acl_id` | 함수 코드 (이름이 같으면 ARN 그대로) |
| `origin` · `cache_behavior` · `default_cache_behavior` (정책 ID · 함수 연결 · 메서드 등) | 캐시 정책 · 오리진 요청 정책의 내용 |
| `custom_error_response` · `viewer_certificate` · `restrictions` · `tenant_config` | WAF 규칙 · KVS · 로그 · 템플릿 버킷 |
| 간접: 참조 대상이 교체돼 ID · ARN 이 바뀜 — 함수 · 정책 · WAF ACL · VPC Origin · OAC 교체, 발급 ALB DNS(`data.aws_lb.issuance`) 변경 | 태그 (배포 Update 와 따로 간다) |

### 절차

1. MR 의 `plan:edge` 에 `aws_cloudfront_multitenant_distribution.this` 변경이 있으면 아직 머지하지 않는다
2. 머지 전에 같은 변경을 CLI 로 실제 배포에 넣는다
   ```bash
   aws cloudfront get-distribution-config --id E4Z6V7C21VKLY > cfg.json
   ETAG=$(jq -r .ETag cfg.json); jq .DistributionConfig cfg.json > dc.json
   # dc.json 에서 MR 과 같은 값만 고친다. CustomErrorResponses 의 "" 는 그대로 둔다
   aws cloudfront update-distribution --id E4Z6V7C21VKLY --if-match "$ETAG" --distribution-config file://dc.json
   aws cloudfront wait distribution-deployed --id E4Z6V7C21VKLY
   ```
   Windows Git Bash 에서는 `file://` 에 `C:/...` 경로를 쓴다(`cygpath -m`). aws 출력이 cp949 라 한글이 든 값을 되돌려 보내면 깨질 수 있다 (지금 배포 설정에는 한글이 없다 — 2026-10-28)
3. MR `plan:edge` 를 다시 돌려 배포 변경이 없는지 본다 (다른 리소스 변경만 남아야 한다)
4. 머지 → main `apply:edge` → 그다음 plan `No changes`

### 새 리소스를 참조할 때 — MR 두 개

배포가 같은 MR 에서 새로 만드는 리소스(예: 새 오리진 요청 정책)를 참조하면, 머지 전에는 그 리소스가 없어 2단계를 할 수 없다.

1. MR ①: 리소스만 추가 (배포에서 참조하지 않음) → 머지 · `apply:edge`
2. CLI 로 배포에 연결 (위 2단계)
3. MR ②: 배포 코드에 참조 추가 → `plan:edge` 에 배포 변경 없음 → 머지 · `apply:edge` → `No changes`

### 이 절차를 없애는 때

#49251 이 들어간 provider 가 릴리스되면 `versions.tf` 의 aws provider 를 그 버전 이상으로 올리고 `.terraform.lock.hcl` 을 갱신한다.
provider 만 올린 MR 의 plan 은 `No changes` 여야 한다(수정은 요청 생성만 바꾼다).
그 뒤 첫 배포 변경 MR 을 그대로 apply 해 성공하면 이 절과 `distribution.tf` 주석의 우회 설명을 지운다.
