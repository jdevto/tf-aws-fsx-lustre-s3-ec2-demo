output "vpc_id" {
  description = "ID of the VPC"
  value       = aws_vpc.this.id
}

output "public_subnet_ids" {
  description = "IDs of the public subnets"
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "IDs of the private subnets"
  value       = aws_subnet.private[*].id
}

output "fsx_dns_name" {
  description = "DNS name of the FSx for Lustre filesystem"
  value       = aws_fsx_lustre_file_system.this.dns_name
}

output "fsx_mount_name" {
  description = "Mount name of the FSx for Lustre filesystem"
  value       = aws_fsx_lustre_file_system.this.mount_name
}

output "fsx_mount_command" {
  description = "Command to mount FSx filesystem"
  value       = "sudo mount -t lustre ${aws_fsx_lustre_file_system.this.dns_name}@tcp:/${aws_fsx_lustre_file_system.this.mount_name} /mnt/fsx"
}

output "fsx_file_system_id" {
  description = "File system ID for export tasks"
  value       = aws_fsx_lustre_file_system.this.id
}

output "export_to_s3_command" {
  description = "Command to manually export FSx files to S3 (SCRATCH_2 requires manual export)"
  value       = "aws fsx create-data-repository-task --file-system-id ${aws_fsx_lustre_file_system.this.id} --type EXPORT_TO_REPOSITORY"
}

output "autoscaling_group_name" {
  description = "Name of the Auto Scaling Group"
  value       = aws_autoscaling_group.client.name
}

output "launch_template_id" {
  description = "ID of the Launch Template"
  value       = aws_launch_template.client.id
}

output "get_instance_ids_command" {
  description = "Command to get EC2 instance IDs from the Auto Scaling Group"
  value       = "aws autoscaling describe-auto-scaling-instances --query 'AutoScalingInstances[?AutoScalingGroupName==\"${aws_autoscaling_group.client.name}\"].InstanceId' --output text"
}

output "get_instance_ids_for_ssm_command" {
  description = "Command to get EC2 instance IDs for SSM Session Manager"
  value       = "aws autoscaling describe-auto-scaling-instances --query 'AutoScalingInstances[?AutoScalingGroupName==\"${aws_autoscaling_group.client.name}\"].InstanceId' --output text | tr '\\t' '\\n' | xargs -I {} aws ssm start-session --target {}"
}

output "s3_bucket_name" {
  description = "Name of the S3 destination bucket"
  value       = module.s3.s3_bucket_name
}

output "test_commands" {
  description = "Test commands to demonstrate FSx Lustre functionality"
  value       = <<-EOT
    # First, get instance IDs from the Auto Scaling Group
    INSTANCE_IDS=$(aws autoscaling describe-auto-scaling-instances --query 'AutoScalingInstances[?AutoScalingGroupName==\"${aws_autoscaling_group.client.name}\"].InstanceId' --output text | tr '\t' '\n')
    FIRST_INSTANCE=$(echo $INSTANCE_IDS | head -n1)

    # Connect to first EC2 instance via SSM
    aws ssm start-session --target $FIRST_INSTANCE

    # Once connected, run these commands:

    # 1. Verify FSx mount
    df -h /mnt/fsx
    mount | grep lustre

    # 2. List imported files from S3 (metadata import - files appear instantly)
    ls -lah /mnt/fsx/

    # 3. Read a file (triggers lazy load from S3 - first read is slower)
    time cat /mnt/fsx/<file>

    # 4. Read same file again (cached in Lustre - subsequent reads are faster)
    time cat /mnt/fsx/<file>

    # 5. Create new file in FSx
    echo "test content" > /mnt/fsx/test-file.txt

    # 6. Verify file exists
    ls -lah /mnt/fsx/test-file.txt
    cat /mnt/fsx/test-file.txt

    # 7. Export files from FSx to S3 (SCRATCH_2 requires manual export tasks)
    # Note: FSx Lustre SCRATCH_2 does NOT automatically export to S3
    # You must manually trigger export tasks using:
    FSX_ID="$(terraform output -raw fsx_file_system_id)"
    aws fsx create-data-repository-task \
      --file-system-id $FSX_ID \
      --type EXPORT_TO_REPOSITORY

    # Wait for export to complete (check task status)
    # Export tasks can take several minutes depending on file size

    # 8. Verify file synced to S3 (from your local machine or another instance)
    aws s3 ls s3://${module.s3.s3_bucket_name}/test-file.txt
    aws s3 cp s3://${module.s3.s3_bucket_name}/test-file.txt -

    # 9. Test multi-instance access (connect to second EC2 instance)
    SECOND_INSTANCE=$(echo $INSTANCE_IDS | tail -n1)
    aws ssm start-session --target $SECOND_INSTANCE

    # On second instance, verify it sees the same files
    ls -lah /mnt/fsx/
    cat /mnt/fsx/test-file.txt

    # 10. Modify file from second instance and verify sync
    echo "modified from instance 2" >> /mnt/fsx/test-file.txt
  EOT
}
