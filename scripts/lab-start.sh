#!/usr/bin/env bash
 # Start the lab servers and print how to connect.
 set -euo pipefail
 cd "$(dirname "$0")/../terraform/envs/dev"
IDS=(
  "$(terraform output -raw lab_instance_id)"
  "$(terraform output -raw k3s_instance_id)"
)
 # Warn if your home IP changed (SSH would be blocked by the security group)
 MY_IP="$(curl -s https://checkip.amazonaws.com)/32"
 if ! grep -q "\"$MY_IP\"" terraform.tfvars; then
   echo "WARNING: your IP is now $MY_IP. Update my_ip_cidr in terraform.tfvars, then run terraform apply."
 fi
 echo "Starting ${IDS[*]} ..."
 aws ec2 start-instances --instance-ids "${IDS[@]}" --output text > /dev/null
 aws ec2 wait instance-running --instance-ids "${IDS[@]}" --output text > /dev/null
echo "Ready:"
echo "  lab: $(terraform output -raw lab_ssh)  (or: ssh ai-lab)"
echo "  k3s: $(terraform output -raw k3s_ssh)  (or: ssh ai-k3s, opens the 6443 tunnel)"
