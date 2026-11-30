#!/usr/bin/env bash
# Stop the lab servers (disk and Elastic IP are kept).
set -euo pipefail
cd "$(dirname "$0")/../terraform/envs/dev"
IDS=(
  "$(terraform output -raw lab_instance_id)"
  "$(terraform output -raw k3s_instance_id)"
)
echo "Stopping ${IDS[*]} ..."
aws ec2 stop-instances --instance-ids "${IDS[@]}" --output text > /dev/null
aws ec2 wait instance-stopped --instance-ids "${IDS[@]}"
echo "Stopped. Compute billing has stopped. The disk and Elastic IP still
cost a little."
