<#
  GitLab 초기 구조 만들기 (GitLab_컨벤션.md 2·7절)
  - 그룹 tetra / 하위 그룹 app · infra · ops (Private)
  - 저장소 9개 (README 로 main 생성)
  - main 보호: 아무도 push 못 함 · 병합은 Maintainer (ops-values 만 Maintainer push 허용 — 봇이 직접 커밋)
  - 태그 v* 보호 (app 저장소 · infra-ci)
  - 병합 설정: squash 병합 · 스레드 해결 필수 · 병합 후 브랜치 삭제 · Auto DevOps 끔
  여러 번 실행해도 된다 (있으면 건너뛰고 설정만 다시 맞춘다)

  사용법 (PowerShell, 포트 포워딩이 켜진 상태):
    .\gitlab-bootstrap.ps1
  토큰은 실행 중에 물어본다 (화면에 표시되지 않고 기록에도 남지 않음)
#>
param(
  [string]$GitLabUrl = "http://gitlab.tetra"
)

$ErrorActionPreference = "Stop"
$api = "$GitLabUrl/api/v4"

$sec = Read-Host "GitLab 개인 액세스 토큰 (api 권한)" -AsSecureString
$token = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
$headers = @{ "PRIVATE-TOKEN" = $token }

function Invoke-GL([string]$Method, [string]$Path, [hashtable]$Body = $null) {
  $params = @{ Method = $Method; Uri = "$api$Path"; Headers = $headers }
  # PowerShell 5.1 은 PUT 의 hashtable 본문에 형식을 제대로 붙이지 않아 GitLab 이 "Invalid JSON format" 을 낸다 → 항상 JSON(UTF-8)으로 보낸다
  if ($Body) {
    $params.ContentType = "application/json; charset=utf-8"
    $params.Body = [Text.Encoding]::UTF8.GetBytes(($Body | ConvertTo-Json -Compress))
  }
  Invoke-RestMethod @params
}

function Get-OrNull([string]$Path) {
  try { return Invoke-GL GET $Path }
  catch {
    if ($_.Exception.Response -and [int]$_.Exception.Response.StatusCode -eq 404) { return $null }
    throw
  }
}

function Enc([string]$s) { [uri]::EscapeDataString($s) }

# ---------- 접속 확인 ----------
$me = Invoke-GL GET "/user"
Write-Host "접속: $($me.username) (admin=$($me.is_admin))" -ForegroundColor Cyan

# ---------- 그룹 ----------
function Ensure-Group([string]$Name, [string]$FullPath, $ParentId) {
  $g = Get-OrNull "/groups/$(Enc $FullPath)"
  if ($g) { Write-Host "그룹 있음   $FullPath"; return $g }
  $body = @{ name = $Name; path = $Name; visibility = "private"; auto_devops_enabled = "false" }
  if ($ParentId) { $body.parent_id = $ParentId }
  $g = Invoke-GL POST "/groups" $body
  Write-Host "그룹 생성   $FullPath" -ForegroundColor Green
  return $g
}

$root = Ensure-Group "tetra" "tetra" $null
$sub = @{}
foreach ($n in "app", "infra", "ops") { $sub[$n] = Ensure-Group $n "tetra/$n" $root.id }

# ---------- 저장소 ----------
$projects = [ordered]@{
  "app/issuance-api"  = @{ tag = $true;  botPush = $false }
  "app/issuance-web"  = @{ tag = $true;  botPush = $false }
  "app/portal"        = @{ tag = $true;  botPush = $false }
  "app/console"       = @{ tag = $true;  botPush = $false }
  "app/db-schema"     = @{ tag = $false; botPush = $false }  # Flyway 마이그레이션 (2026-10-16 추가)
  "infra/infra-aws"   = @{ tag = $false; botPush = $false }
  "infra/infra-k8s"   = @{ tag = $false; botPush = $false }
  "infra/infra-ci"    = @{ tag = $true;  botPush = $false }
  "ops/ops-workflows" = @{ tag = $false; botPush = $false }
  "ops/ops-values"    = @{ tag = $false; botPush = $true }   # 운영 자동화 봇(Maintainer)이 main 에 직접 커밋
}

foreach ($key in $projects.Keys) {
  $group, $name = $key.Split("/")
  $full = "tetra/$key"
  $opt = $projects[$key]

  $p = Get-OrNull "/projects/$(Enc $full)"
  if (-not $p) {
    $p = Invoke-GL POST "/projects" @{
      name = $name; path = $name; namespace_id = $sub[$group].id
      visibility = "private"; initialize_with_readme = "true"; default_branch = "main"
    }
    Write-Host "저장소 생성 $full" -ForegroundColor Green
  } else {
    Write-Host "저장소 있음 $full"
  }

  # 병합 설정 (컨벤션 6절). "파이프라인 성공해야 병합"은 .gitlab-ci.yml 이 생긴 뒤에 켠다 — 지금 켜면 병합이 막힌다
  Invoke-GL PUT "/projects/$($p.id)" @{
    squash_option                                    = "always"
    remove_source_branch_after_merge                 = "true"
    only_allow_merge_if_all_discussions_are_resolved = "true"
    auto_devops_enabled                              = "false"
  } | Out-Null

  # main 보호: 기존 기본 보호를 지우고 규칙대로 다시 건다 (0 = 아무도, 40 = Maintainer)
  # 저장소를 막 만든 직후에는 GitLab 이 README 커밋·기본 보호를 뒤에서 만들므로 "already exists" 가 나면 기다렸다 다시 한다
  $push = if ($opt.botPush) { "40" } else { "0" }
  for ($try = 1; ; $try++) {
    try {
      if (Get-OrNull "/projects/$($p.id)/protected_branches/main") {
        Invoke-GL DELETE "/projects/$($p.id)/protected_branches/main" | Out-Null
      }
      Invoke-GL POST "/projects/$($p.id)/protected_branches" @{
        name = "main"; push_access_level = $push; merge_access_level = "40"; allow_force_push = "false"
      } | Out-Null
      break
    } catch {
      if ($try -ge 10) { throw }
      Start-Sleep -Seconds 3
    }
  }

  # 태그 v* 보호 (Maintainer 만 생성)
  if ($opt.tag -and -not (Get-OrNull "/projects/$($p.id)/protected_tags/$(Enc 'v*')")) {
    Invoke-GL POST "/projects/$($p.id)/protected_tags" @{ name = "v*"; create_access_level = "40" } | Out-Null
  }

  $who = if ($opt.botPush) { "push=Maintainer(봇)" } else { "push=아무도" }
  Write-Host "  └ main 보호($who, merge=Maintainer) · squash · 스레드 해결 필수$(if ($opt.tag) { ' · 태그 v* 보호' })"
}

$token = $null
Write-Host "`n완료. 쓴 토큰은 GitLab 프로필 > Access tokens 에서 바로 Revoke 하세요." -ForegroundColor Cyan
