# =============================================================================
# IAM ROLE FOR EC2 INSTANCES
# =============================================================================

# IAM Role for EC2 instances
resource "aws_iam_role" "ec2" {
  name = "${var.project_name}-ec2-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = merge(local.tags, {
    Name = "${var.project_name}-ec2-role"
  })
}

# Attach SSM Managed Instance Core policy
resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ec2.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# Custom policy for FSx and S3 access
resource "aws_iam_role_policy" "fsx_s3" {
  name = "${var.project_name}-ec2-fsx-s3-policy"
  role = aws_iam_role.ec2.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowFSxDescribe"
        Effect = "Allow"
        Action = [
          "fsx:DescribeFileSystems",
          "fsx:DescribeDataRepositoryAssociations"
        ]
        Resource = "*"
      },
      {
        Sid    = "AllowFSxExportTasks"
        Effect = "Allow"
        Action = [
          "fsx:CreateDataRepositoryTask",
          "fsx:DescribeDataRepositoryTasks"
        ]
        Resource = "*"
      },
      {
        Sid    = "AllowS3ReadWriteForLustre"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:ListBucket"
        ]
        Resource = [
          module.s3.s3_bucket_arn,
          "${module.s3.s3_bucket_arn}/*"
        ]
      }
    ]
  })
}

# Instance profile for EC2
resource "aws_iam_instance_profile" "ec2" {
  name = "${var.project_name}-ec2-profile"
  role = aws_iam_role.ec2.name

  tags = merge(local.tags, {
    Name = "${var.project_name}-ec2-profile"
  })
}
