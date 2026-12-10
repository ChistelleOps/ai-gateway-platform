# Rebuild the lab from scratch

The AWS lab was decommissioned on December 10, 2026 (see [teardown.md](teardown.md)).
This guide rebuilds the final platform: one k3s server on EC2, deployed from Git with Argo CD.
The data (API keys, users, chats) starts empty: it is a fresh install, not a restore.

Allow about **1 hour**. The k3s server is a `t3.xlarge` (4 vCPU, 16 GB): stop it when you are not using it.

## 0. Prerequisites

- AWS CLI configured for the account, Terraform, `kubectl`, `helm`, `gh`
- An SSH key pair, and your public IP (the security groups only allow SSH from it)

## 1. Foundation (`terraform/bootstrap`)

The state bucket and the budget alert were **kept** during the teardown, so there is nothing to do.
Only if they were deleted too:

```bash
cd terraform/bootstrap
cp terraform.tfvars.example terraform.tfvars   # then edit
terraform init && terraform apply
```

## 2. Servers and CI resources (`terraform/envs/dev`)

```bash
cd terraform/envs/dev
cp terraform.tfvars.example terraform.tfvars   # your IP (/32) and your SSH public key
cp backend.hcl.example backend.hcl             # the state bucket name
terraform init -backend-config=backend.hcl
terraform plan
terraform apply
```

This creates the k3s server (k3s is installed by cloud-init at first boot), the Swarm server, the migration network rule, and the CI resources (ECR repository, GitHub OIDC provider and role).

**Only need the final platform?** The Swarm server (`module "lab_server"`) and `migration.tf` are only needed to replay the Swarm → k3s migration. You can stop the Swarm server right after the apply.

## 3. Reach the cluster

The Kubernetes API is never open to the internet. Copy the kubeconfig from the server and use an SSH tunnel:

```bash
terraform output k3s_ssh                       # the SSH command for the k3s server
scp ec2-user@<k3s-ip>:/etc/rancher/k3s/k3s.yaml ~/.kube/ai-k3s.yaml
ssh -N -L 6443:127.0.0.1:6443 ec2-user@<k3s-ip> &
export KUBECONFIG=~/.kube/ai-k3s.yaml          # in every new terminal
kubectl get nodes                              # Ready after a few minutes
```

## 4. Secrets (never in Git)

Fill the two env files from their examples, then create the Kubernetes Secrets:

```bash
cp k8s/aigw/secrets.env.example k8s/aigw/secrets.env                       # then edit
cp k8s/aigw/librechat-secrets.env.example k8s/aigw/librechat-secrets.env   # then edit
kubectl apply -f k8s/aigw/namespace.yaml
kubectl -n aigw create secret generic aigw-secrets --from-env-file=k8s/aigw/secrets.env
kubectl -n aigw create secret generic librechat-secrets --from-env-file=k8s/aigw/librechat-secrets.env
```

Use long random values (`openssl rand -hex 32`). The real `.env` files are ignored by Git.

## 5. Argo CD and the applications

```bash
kubectl create namespace argocd
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.3/manifests/install.yaml
kubectl -n argocd rollout status deploy/argocd-server
```

Grafana needs its admin Secret first. Its password must mix upper case, lower case, digits and a symbol (Grafana's password policy rejects simpler ones without a visible error):

```bash
kubectl create namespace monitoring
GRAFANA_PW="$(openssl rand -base64 18 | tr -d '/+=')"'Aa1#'
kubectl -n monitoring create secret generic grafana-admin \
  --from-literal=admin-user=admin --from-file=admin-password=<(printf %s "$GRAFANA_PW")
```

Deploy the monitoring stack first, because the platform uses its `Probe` and `PrometheusRule` types:

```bash
kubectl apply -f k8s/argocd/monitoring.yaml
kubectl -n monitoring get pods -w            # wait until all are Running
kubectl apply -f k8s/argocd/aigw.yaml
kubectl -n aigw get pods -w
```

## 6. Models and the synthetic check

Pull the models into Ollama (they are stored on its volume):

```bash
kubectl -n aigw exec deploy/ollama -- ollama pull qwen2.5:0.5b
kubectl -n aigw exec deploy/ollama -- ollama pull llama3.2:1b
```

The blackbox exporter needs a dedicated LiteLLM key, stored as a Secret file:

```bash
kubectl -n aigw port-forward svc/litellm 4000:4000 &
MASTER=$(grep '^LITELLM_MASTER_KEY=' k8s/aigw/secrets.env | cut -d= -f2-)
curl -s http://localhost:4000/key/generate -H "Authorization: Bearer $MASTER" \
  -H 'Content-Type: application/json' \
  -d '{"key_alias":"synthetic-probe","rpm_limit":10,"metadata":{"owner":"monitoring"}}' \
  | jq -r .key | tr -d '\n' > /tmp/probe.key
kubectl -n monitoring create secret generic blackbox-probe-key --from-file=key=/tmp/probe.key
rm /tmp/probe.key
kubectl apply -f k8s/argocd/blackbox.yaml
```

LibreChat needs its own LiteLLM key (`LITELLM_API_KEY` in `librechat-secrets.env`): create one the same way with the alias `librechat-app`, update the Secret, and restart LibreChat.

## 7. Check

Follow section 2 of [demo.md](demo.md): node Ready, the three Argo CD applications Synced and Healthy, every pod Running, and `probe_success` at 1 in Prometheus.

When you are done: `./scripts/lab-stop.sh`, or [teardown.md](teardown.md) to remove everything again.
