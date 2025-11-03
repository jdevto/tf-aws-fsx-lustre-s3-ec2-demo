# =============================================================================
# SECURITY GROUPS
# =============================================================================

# FSx for Lustre Security Group
resource "aws_security_group" "fsx" {
  name        = "${var.project_name}-fsx-sg"
  description = "Security group for FSx for Lustre filesystem"
  vpc_id      = aws_vpc.this.id

  ingress {
    description     = "Lustre client access"
    from_port       = 988
    to_port         = 988
    protocol        = "tcp"
    security_groups = [aws_security_group.ec2.id]
  }

  ingress {
    description     = "Lustre management ports"
    from_port       = 1021
    to_port         = 1023
    protocol        = "tcp"
    security_groups = [aws_security_group.ec2.id]
  }

  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.tags, {
    Name = "${var.project_name}-fsx-sg"
  })
}

# FSx self-referencing rule for Lustre LNET (required for FSx operation)
resource "aws_security_group_rule" "fsx_self" {
  type                     = "ingress"
  from_port                = 988
  to_port                  = 988
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.fsx.id
  security_group_id        = aws_security_group.fsx.id
  description              = "Lustre LNET port (required for FSx internal operation)"
}

# FSx VPC CIDR rule for Lustre LNET (may be required by AWS validation)
resource "aws_security_group_rule" "fsx_vpc" {
  type              = "ingress"
  from_port         = 988
  to_port           = 988
  protocol          = "tcp"
  cidr_blocks       = [aws_vpc.this.cidr_block]
  security_group_id = aws_security_group.fsx.id
  description       = "Lustre LNET port from VPC CIDR (required for FSx operation)"
}

# EC2 Security Group
resource "aws_security_group" "ec2" {
  name        = "${var.project_name}-ec2-sg"
  description = "Security group for EC2 instances"
  vpc_id      = aws_vpc.this.id

  ingress {
    description = "SSM Session Manager"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.tags, {
    Name = "${var.project_name}-ec2-sg"
  })
}
