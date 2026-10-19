# EC2 5대 — 모두 tools-a, 공인 IP 없음, SSH 없음(관리는 SSM), IMDSv2 강제
# 소프트웨어 설치(gitlab-ee · gitlab-runner)는 3-B 단계에서 SSM 세션으로 한다

locals {
  instance_sg = {
    gitlab           = "gitlab-ec2"
    runner-general   = "runner"
    runner-protected = "runner"
    runner-build     = "runner-build" # 전용 SG, 인바운드 없음 — GitLab(80)·인터넷(NAT)으로 나가기만. RDS · EKS 규칙 없음
    ssm-relay        = "ssm-relay"
  }
}

resource "aws_instance" "this" {
  for_each = var.instances

  ami                         = data.aws_ssm_parameter.al2023[each.value.arch].insecure_value
  instance_type               = each.value.type
  subnet_id                   = local.tools_a
  vpc_security_group_ids      = [aws_security_group.this[local.instance_sg[each.key]].id]
  iam_instance_profile        = aws_iam_instance_profile.this[each.key].name
  associate_public_ip_address = false

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 2 # Runner 의 Docker 컨테이너에서도 인스턴스 역할을 쓸 수 있게
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = each.value.disk_gb
    encrypted             = true
    delete_on_termination = each.key != "gitlab" # GitLab 디스크는 인스턴스를 지워도 남긴다

    # Backup=gitlab 태그가 붙은 디스크만 DLM 이 매일 스냅샷 (dlm.tf)
    tags = merge(
      { Name = "${local.name}-${each.key}" },
      each.key == "gitlab" ? { Backup = "gitlab" } : {},
    )
  }

  tags = { Name = "${local.name}-${each.key}" }

  lifecycle {
    # 새 AMI 가 나와도 다시 만들지 않는다 (OS 패치는 dnf 로)
    ignore_changes = [ami]
  }
}
