# Teardown (decommission)

The AWS lab was decommissioned on **December 10, 2026**, to stop all compute costs.
Everything can be rebuilt from this repository: see [rebuild.md](rebuild.md).

## What was destroyed (`terraform/envs/dev`, 19 resources)

| Group | Resources |
|---|---|
| Swarm server (`module "lab_server"`) | EC2 instance, security group and its rules, key pair, Elastic IP |
| k3s server (`module "k3s_server"`) | EC2 instance, security group and its rules, key pair, Elastic IP |
| Migration (`migration.tf`) | The two rules that let k3s reach Swarm (ports 4000 and 3080) |
| CI (`ci.tf`) | ECR repository `container-security-lab` (with its images), registry scanning configuration, GitHub OIDC provider, IAM role and policy |

Everything inside the cluster went with the k3s server: the databases, the chats, the API keys and the metrics.

## What was kept (`terraform/bootstrap`)

| Resource | Why | Cost |
|---|---|---|
| S3 bucket for Terraform state | A rebuild is one `terraform apply` | A fraction of a cent per month |
| Monthly cost budget with email alerts | Keeps watching the account | Free |

## How to tear it down again

```bash
cd terraform/envs/dev
terraform plan -destroy        # read the list and the count first
terraform destroy              # type yes only after checking the count
```

`force_delete = true` on the ECR repository (in `ci.tf`) lets Terraform delete it even when it still holds images. Without it, the destroy stops with an error.

**Note:** the GitHub OIDC provider is shared by every GitHub Actions workflow in the account. After the teardown, no workflow can push to AWS until it is rebuilt.

## Check that nothing is left

```bash
terraform state list
aws ec2 describe-instances --filters "Name=tag:Project,Values=ai-gateway" \
  "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query "Reservations[].Instances[].InstanceId" --output text
aws ec2 describe-addresses --query "Addresses[].PublicIp" --output text
aws ecr describe-repositories --query "repositories[].repositoryName" --output text
```

All four commands should print nothing.

## Local cleanup (optional)

- Remove the lab kubeconfig: `rm ~/.kube/ai-k3s.yaml`
- Remove the old server entries from `~/.ssh/known_hosts` (the next servers get new host keys)
- Keep the `.env` files outside Git if you plan to rebuild with the same values

## Changes made for the teardown

- `force_delete = true` added to the ECR repository.
- `import-ci.tf` removed: its import blocks were one-time, and they would fail on a rebuild because the resources no longer exist.
