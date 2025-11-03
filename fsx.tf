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

# FSx for Lustre File System (PERSISTENT_1 for real-time automatic export)
resource "aws_fsx_lustre_file_system" "this" {
  storage_capacity            = 1200
  storage_type                = "SSD"
  deployment_type             = "PERSISTENT_1"
  file_system_type_version    = "2.12" # Required for compatibility with AL2023 Lustre client 2.15.6
  per_unit_storage_throughput = 50     # Required for PERSISTENT_1 (50 MB/s per TiB)
  subnet_ids                  = [aws_subnet.private[0].id]
  security_group_ids          = [aws_security_group.fsx.id]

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

# Data Repository Association for automatic import/export
resource "aws_fsx_data_repository_association" "this" {
  file_system_id       = aws_fsx_lustre_file_system.this.id
  file_system_path     = "/"
  data_repository_path = "s3://${module.s3.s3_bucket_name}"

  s3 {
    # Automatic export policy - real-time sync from FSx to S3
    auto_export_policy {
      events = ["NEW", "CHANGED", "DELETED"]
    }
    # Automatic import policy - sync from S3 to FSx
    auto_import_policy {
      events = ["NEW", "CHANGED", "DELETED"]
    }
  }

  tags = merge(local.tags, {
    Name = "${var.project_name}-dra"
  })
}
