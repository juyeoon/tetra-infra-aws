# CloudFront 추가 지표 (추가 모니터링 구독) — 캐시 적중률 · 오리진 지연 · 상태 코드별 오류율을 분 단위로 CloudWatch(us-east-1) 에 낸다
#   접근 로그(logs.tf)는 요청 하나하나의 기록이고, 이쪽은 Grafana 에서 실시간으로 보는 집계다 — 대시보드 "캐시 적중률은 추가 지표가 꺼져 있어 없다" 가 이 설정으로 채워진다.
#   WAF Count 모드의 오탐(정상 요청이 규칙에 걸린 비율) 확인에도 상태 코드별 오류율이 쓰인다.
#   소액의 월 비용이 든다(지표 수 × 배포 수 단위 — 정확한 단가는 AWS 요금표 확인).
#
# 2026-11-06 부하 시험 중 drs 가 CLI 로 먼저 켰다(aws cloudfront create-monitoring-subscription) → 코드로 가져온다(import).
#   멀티테넌트 배포도 API 가 허용함을 그 호출로 확인했다. 이미 켜져 있어서 import 블록 없이 apply 하면 "이미 있음" 으로 실패한다.
import {
  to = aws_cloudfront_monitoring_subscription.this
  id = "E4Z6V7C21VKLY" # 배포 ID — outputs.tf 의 distribution_id 와 같다
}

resource "aws_cloudfront_monitoring_subscription" "this" {
  distribution_id = aws_cloudfront_multitenant_distribution.this.id

  monitoring_subscription {
    realtime_metrics_subscription_config {
      realtime_metrics_subscription_status = "Enabled"
    }
  }
}
