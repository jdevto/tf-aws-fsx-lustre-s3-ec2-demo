# =============================================================================
# EC2 INSTANCES - AUTO SCALING GROUP WITH LAUNCH TEMPLATE
# =============================================================================

# Launch Template for EC2 instances
resource "aws_launch_template" "client" {
  name_prefix   = "${var.project_name}-"
  image_id      = data.aws_ami.amazon_linux_2023.id
  instance_type = "t3.medium"

  vpc_security_group_ids = [aws_security_group.ec2.id]
  iam_instance_profile {
    name = aws_iam_instance_profile.ec2.name
  }

  user_data = base64encode(templatefile("${path.module}/user_data.sh", {
    fsx_dns_name       = aws_fsx_lustre_file_system.this.dns_name
    fsx_mount_name     = aws_fsx_lustre_file_system.this.mount_name
    fsx_file_system_id = aws_fsx_lustre_file_system.this.id
  }))

  tag_specifications {
    resource_type = "instance"
    tags = merge(local.tags, {
      Name = var.project_name
    })
  }

  lifecycle {
    create_before_destroy = true
  }
}

# Auto Scaling Group
resource "aws_autoscaling_group" "client" {
  name                      = "${var.project_name}-asg"
  vpc_zone_identifier       = aws_subnet.private[*].id
  min_size                  = 2
  max_size                  = 2
  desired_capacity          = 2
  health_check_type         = "EC2"
  health_check_grace_period = 300

  launch_template {
    id      = aws_launch_template.client.id
    version = "$Latest"
  }

  tag {
    key                 = "Name"
    value               = var.project_name
    propagate_at_launch = true
  }

  dynamic "tag" {
    for_each = local.tags
    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = true
    }
  }

  depends_on = [
    aws_fsx_lustre_file_system.this
  ]
}
