#!/bin/bash
set -euo pipefail

# Log all output
exec > >(tee /var/log/user-data.log|logger -t user-data -s 2>/dev/console) 2>&1

echo "Starting user data script execution..."

# On Amazon Linux 2023, install lustre-client package
echo "Installing Lustre client package..."
dnf install -y lustre-client

# Load Lustre kernel modules
echo "Loading Lustre kernel modules..."
modprobe lustre || echo "Note: lustre module load failed, will try during mount"
modprobe ksocklnd || echo "Note: ksocklnd module load failed, will try during mount"

# Verify Lustre support
echo "Checking Lustre support..."
if [ -f /sbin/mount.lustre ] || command -v mount.lustre &> /dev/null; then
  echo "SUCCESS: Lustre client is available"
else
  echo "WARNING: Lustre mount helper not found after installation"
  lsmod | grep lustre || echo "Note: Checking kernel modules..."
fi

# Wait for FSx to be ready and get DNS name
FSX_DNS="${fsx_dns_name}"
echo "FSx DNS name: ${fsx_dns_name}"

# Create mount point
echo "Creating mount point /mnt/fsx..."
mkdir -p /mnt/fsx

# Wait for FSx to be available and mount with retry
MAX_RETRIES=30
RETRY_COUNT=0

echo "Attempting to mount FSx Lustre filesystem..."
echo "Mount name: ${fsx_mount_name}"
while [ $${RETRY_COUNT} -lt $${MAX_RETRIES} ]; do
  if mount -t lustre -o relatime,flock ${fsx_dns_name}@tcp:/${fsx_mount_name} /mnt/fsx; then
    echo "SUCCESS: FSx Lustre mounted successfully at /mnt/fsx"
    break
  else
    RETRY_COUNT=$$((RETRY_COUNT + 1))
    echo "Mount attempt $${RETRY_COUNT}/$${MAX_RETRIES} failed, retrying in 10 seconds..."
    sleep 10
  fi
done

# Verify mount was successful
if mountpoint -q /mnt/fsx; then
  echo "Mount point verification successful"

  # Create test directory
  echo "Creating test directory /mnt/fsx/test..."
  mkdir -p /mnt/fsx/test

  # Add to /etc/fstab for persistence
  echo "Adding FSx mount to /etc/fstab for persistence..."
  echo "${fsx_dns_name}@tcp:/${fsx_mount_name} /mnt/fsx lustre defaults,relatime,flock,_netdev,x-systemd.automount,x-systemd.requires=network.service 0 0" >> /etc/fstab

  echo "SUCCESS: FSx Lustre setup completed successfully"
  echo "Mount point: /mnt/fsx"
  echo "Test directory: /mnt/fsx/test"
  echo "Automatic export: Real-time via Data Repository Association (native AWS)"
else
  echo "ERROR: Failed to mount FSx Lustre after $${MAX_RETRIES} attempts"
  exit 1
fi

echo "User data script execution completed."
