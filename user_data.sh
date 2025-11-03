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
  if mount -t lustre ${fsx_dns_name}@tcp:/${fsx_mount_name} /mnt/fsx; then
    echo "SUCCESS: FSx Lustre mounted successfully at /mnt/fsx"
    break
  else
    RETRY_COUNT=$$(expr $${RETRY_COUNT} + 1)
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
  echo "${fsx_dns_name}@tcp:/${fsx_mount_name} /mnt/fsx lustre defaults,_netdev 0 0" >> /etc/fstab

  # Setup real-time export to S3 using inotify
  echo "Setting up real-time export to S3..."

  # Install inotify-tools
  dnf install -y inotify-tools

  cat > /usr/local/bin/fsx-export.sh <<EOF
#!/bin/bash
# Real-time FSx Lustre export to S3 (triggered on file changes)
FSX_ID="${fsx_file_system_id}"
LOG_FILE="/var/log/fsx-export.log"
LOCK_FILE="/var/run/fsx-export.lock"

# Debounce: only export if no task running and no recent export (within 30 seconds)
if [ -f "\$LOCK_FILE" ]; then
  LOCK_AGE=\$(expr \$(date +%s) - \$(stat -c %Y "\$LOCK_FILE" 2>/dev/null || echo 0))
  if [ "\$LOCK_AGE" -lt 30 ]; then
    exit 0
  fi
fi

# Check if export task is already running
RUNNING_TASKS=\$(aws fsx describe-data-repository-tasks \\
  --filters "Name=file-system-id,Values=\$FSX_ID" "Name=task-lifecycle,Values=PENDING,EXECUTING" \\
  --query 'DataRepositoryTasks[*].TaskId' \\
  --output text 2>/dev/null | wc -w)

if [ "\$RUNNING_TASKS" -eq 0 ]; then
  touch "\$LOCK_FILE"
  echo "\$(date): Starting export task..." >> "\$LOG_FILE"
  aws fsx create-data-repository-task \\
    --file-system-id "\$FSX_ID" \\
    --type EXPORT_TO_REPOSITORY \\
    >> "\$LOG_FILE" 2>&1
  rm -f "\$LOCK_FILE"
fi
EOF

  chmod +x /usr/local/bin/fsx-export.sh

  # Create inotify watcher service for real-time export
  cat > /usr/local/bin/fsx-export-watcher.sh <<'WATCHER_EOF'
#!/bin/bash
# Real-time filesystem watcher for FSx export
MOUNT_POINT="/mnt/fsx"
LOG_FILE="/var/log/fsx-watcher.log"

echo "$(date): Starting FSx export watcher on $MOUNT_POINT" >> "$LOG_FILE"

# Watch for file changes (create, modify, close_write, delete)
inotifywait -m -r "$MOUNT_POINT" \
  -e create \
  -e modify \
  -e close_write \
  -e delete \
  --exclude '^/mnt/fsx/\.' \
  --format '%w%f %e' \
  --outfile - | while read FILE EVENT; do
  echo "$(date): Detected $EVENT on $FILE" >> "$LOG_FILE"
  /usr/local/bin/fsx-export.sh
done
WATCHER_EOF

  chmod +x /usr/local/bin/fsx-export-watcher.sh

  # Create systemd service for the watcher
  cat > /etc/systemd/system/fsx-export-watcher.service <<'SERVICE_EOF'
[Unit]
Description=FSx Lustre Real-time Export Watcher
After=network.target

[Service]
Type=simple
ExecStart=/usr/local/bin/fsx-export-watcher.sh
Restart=always
RestartSec=10
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
SERVICE_EOF

  # Enable and start the service
  systemctl daemon-reload
  systemctl enable fsx-export-watcher.service
  systemctl start fsx-export-watcher.service

  echo "SUCCESS: FSx Lustre setup completed successfully"
  echo "Mount point: /mnt/fsx"
  echo "Test directory: /mnt/fsx/test"
  echo "Automatic export: Real-time (triggers on file changes)"
else
  echo "ERROR: Failed to mount FSx Lustre after $${MAX_RETRIES} attempts"
  exit 1
fi

echo "User data script execution completed."
