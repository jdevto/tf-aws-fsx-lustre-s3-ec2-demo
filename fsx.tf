# =============================================================================
# FSX FOR LUSTRE FILESYSTEM
# =============================================================================

# Data source for Amazon Linux 2023 AMI
data "aws_ami" "amazon_linux_2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# FSx for Lustre File System
resource "aws_fsx_lustre_file_system" "this" {
  storage_capacity         = 1200 # Minimum required, but Intelligent-Tiering will charge only for actual usage
  storage_type             = "SSD"
  deployment_type          = "SCRATCH_2"
  file_system_type_version = "2.12" # Required for compatibility with AL2023 Lustre client 2.15.6
  subnet_ids               = [aws_subnet.private[0].id]
  security_group_ids       = [aws_security_group.fsx.id]

  # Data repository configuration for S3 integration (SCRATCH_2 requires this at creation)
  import_path = "s3://${module.s3.s3_bucket_name}"
  export_path = "s3://${module.s3.s3_bucket_name}"

  auto_import_policy = "NEW_CHANGED_DELETED"

  data_compression_type = "NONE"

  log_configuration {
    level = "WARN_ERROR"
  }

  tags = merge(local.tags, {
    Name = "${var.project_name}"
  })

  lifecycle {
    ignore_changes = [storage_capacity]
  }
}
