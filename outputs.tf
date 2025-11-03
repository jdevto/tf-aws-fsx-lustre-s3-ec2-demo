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
  description = "Command to mount FSx filesystem (with proper mount options per AWS documentation)"
  value       = "sudo mount -t lustre -o relatime,flock ${aws_fsx_lustre_file_system.this.dns_name}@tcp:/${aws_fsx_lustre_file_system.this.mount_name} /mnt/fsx"
}

output "fsx_file_system_id" {
  description = "File system ID for export tasks"
  value       = aws_fsx_lustre_file_system.this.id
}

output "import_from_s3_command" {
  description = "Command to manually import existing S3 files to FSx (for files that existed before DRA creation)"
  value       = "aws fsx create-data-repository-task --file-system-id ${aws_fsx_lustre_file_system.this.id} --type IMPORT_METADATA_FROM_REPOSITORY --paths '[\"/\"]'"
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

    # 3. Read any file (triggers lazy load from S3 - first read is slower)
    # Replace <file-path> with actual file path from your S3 bucket
    FILE=$(find /mnt/fsx -type f | head -1)
    [ -n "$FILE" ] && time cat "$FILE" > /dev/null || echo "No files found - trigger import first"

    # 4. Read same file again (cached in Lustre - subsequent reads are faster)
    [ -n "$FILE" ] && time cat "$FILE" > /dev/null || echo "No files found"

    # 5. Create new file in FSx
    echo "test content" > /mnt/fsx/test-file.txt

    # 6. Verify file exists
    ls -lah /mnt/fsx/test-file.txt
    cat /mnt/fsx/test-file.txt

    # 7. Import existing S3 files to FSx (files existing before DRA creation need manual import)
    # Note: Automatic import only imports NEW files added after DRA creation
    # For existing files, trigger a manual import:
    FSX_ID="$(terraform output -raw fsx_file_system_id)"
    aws fsx create-data-repository-task \
      --file-system-id $FSX_ID \
      --type IMPORT_METADATA_FROM_REPOSITORY \
      --paths '["/"]'

    # Wait for import to complete (files appear as metadata, data loads on first access)

    # 8. Verify files imported from S3 (metadata appears immediately)
    ls -lah /mnt/fsx/
    # Files exist as metadata - actual data loads lazily on first read

    # 9. Test lazy loading (first read loads from S3, slower)
    # Find any file and read it - first read loads from S3
    TEST_FILE=$(find /mnt/fsx -type f | head -1)
    [ -n "$TEST_FILE" ] && time cat "$TEST_FILE" > /dev/null || echo "No files available - import may still be in progress"

    # 10. Test cached read (subsequent reads from FSx cache, faster)
    # Read the same file again - should be faster (cached in FSx)
    [ -n "$TEST_FILE" ] && time cat "$TEST_FILE" > /dev/null || echo "No files available"

    # 11. Test multi-instance access (connect to second EC2 instance)
    SECOND_INSTANCE=$(echo $INSTANCE_IDS | tail -n1)
    aws ssm start-session --target $SECOND_INSTANCE

    # On second instance, verify it sees the same files
    ls -lah /mnt/fsx/
    cat /mnt/fsx/test-file.txt

    # 12. Modify file from second instance and verify sync
    echo "modified from instance 2" >> /mnt/fsx/test-file.txt
  EOT
}
