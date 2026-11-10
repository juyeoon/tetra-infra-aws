# 로그 보관 기간 한 표 (일) — 스택마다 module "retention" { source = "../../modules/log-retention" } → module.retention.days.<키>
# remote state 가 아닌 이유: 10-network · 15-gitlab 이 20-platform 보다 먼저라 읽을 수 없다 (2026-11-02)
# CloudWatch Logs 보관은 허용 값만 된다(… 14 · 30 · 365 · 731 · 1827 …, 730 은 안 됨). S3 수명 주기 값(92 · 44)은 아무 숫자나 된다
# ops-workflows(다른 저장소)는 이 경로를 못 쓰므로 20-platform output log_retention_days 로 읽는다

output "days" {
  value = {
    audit           = 731  # 감사 로그 2년 — 개인정보 안전성 확보조치 기준 제8조(정보주체 5만 명 이상 2년)
    cloudtrail      = 731  # ISMS-P 2.9.4 + SSM 포트 포워딩 접속 기록(StartSession) 2년을 겸함 (2026-11-02)
    issuance_csv    = 1827 # 발급 이력 CSV 5년 — 전자상거래법 시행령 제6조 (WF5 테넌트 버킷, ops-workflows 참고용)
    reports         = 731  # 운영자 리포트 — 개인정보보호법 제21조 파기 원칙, 감사 로그보다 길지 않게
    ssm_sessions    = 731  # SSM 세션 로그 — 접속 로그 용도
    waf             = 365  # ISMS-P 2.9.4, AWS Config 기본 365. 11-04 적용(남은 링크 2건은 만료·무효 값)
    vpc_flow        = 365  # ISMS-P 2.9.4, AWS Config 기본 365
    eks_control     = 365  # ISMS-P 2.9.4, AWS Config 기본 365
    access_logs     = 92   # ALB · CloudFront 접근 로그(S3) — 통신비밀보호법 시행령 제41조 3개월(최대 92일)
    ecs_app         = 30   # 앱 로그 — 운영 목적
    rds_logs        = 30   # RDS error · slowquery — 운영 목적
    firehose_errors = 30   # Firehose 전달 오류 — 운영 목적
    workflow        = 14   # Lambda · Step Functions (ops-workflows)
    loki            = 30   # 실제 보관은 infra-k8s Loki compactor retention_period — S3 는 loki_bucket
    loki_bucket     = 44   # Loki S3 안전장치 = compactor 30 + 여유 14
    noncurrent      = 30   # 버전 관리 버킷의 이전 버전 (감사 버킷 제외 — 감사는 audit)
    abort_mpu       = 7    # 끝나지 않은 멀티파트 업로드 정리

    # 아래는 삭제가 아니라 저장 등급 전환 시점 — 20-platform 감사 · CloudTrail · 운영자 리포트 버킷만 (2026-11-10). Loki 44 · 접근 로그 92 는 90일보다 먼저 지워져 대상 아님
    glacier_ir_after = 90 # Console 월간 리포트가 지난달(최대 약 62일)을 읽은 뒤 + Glacier IR 최소 보관 90일 · IR은 복원 없이 바로 읽힘(리포트 · validate-logs)
  }
}
