# Demo runbook

How to start the lab, check that everything is healthy, and show the platform in about 5 minutes.
Allow **30 minutes** of preparation before any live or recorded demo.

> The AWS lab was decommissioned on December 10, 2026. Rebuild it first with [rebuild.md](rebuild.md).

## 1. Start the lab

```bash
cd ai-gateway-platform
git checkout main && git pull
./scripts/lab-start.sh
```

Open the SSH tunnel to the k3s API (port 6443), then point `kubectl` at the lab cluster.
The `export` applies to the current terminal only: repeat it in every new terminal.

```bash
export KUBECONFIG=~/.kube/<k3s-kubeconfig>.yaml
kubectl config current-context
```

Wait about 3 minutes for the pods to start.

## 2. Check that everything is healthy

```bash
kubectl get nodes
kubectl -n argocd get applications
kubectl get pods -A | grep -v "Running\|Completed"
```

| Check | Expected |
|---|---|
| Node | `Ready` |
| Argo CD applications (`aigw`, `monitoring`, `blackbox`) | `Synced` / `Healthy` |
| Pods that are not Running or Completed | none (only the header line) |

## 3. Open the access paths

All in one terminal, in the background:

```bash
kubectl -n aigw port-forward svc/frontdoor 3080:3080 >/dev/null 2>&1 &
kubectl -n argocd port-forward svc/argocd-server 8080:443 >/dev/null 2>&1 &
kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090 >/dev/null 2>&1 &
```

| Tab | Address | Prepare |
|---|---|---|
| GitHub | this repository | README open |
| Argo CD | https://localhost:8080 | log in before the demo |
| LibreChat | http://localhost:3080 | log in, ask one warm-up question (the first answer is slow on a CPU-only model) |
| Prometheus | http://localhost:9090 | query `probe_success{job="litellm-synthetic"}` (Graph tab), and the Alerts page |

**Before recording or sharing a screen:** close other tabs, turn on Do Not Disturb, and never open `.env` files or print keys and passwords.

## 4. What to show (about 5 minutes)

| # | Show | Point |
|---|---|---|
| 1 | README | What the platform is: LiteLLM and LibreChat, migrated from Docker Swarm to Kubernetes |
| 2 | README architecture and results | Front door → LibreChat (MongoDB) → LiteLLM (Postgres) → model; 4 min 13 s migration downtime |
| 3 | Argo CD | Everything deployed from Git, Synced and Healthy |
| 4 | `kubectl -n aigw get pods` | Two replicas of LiteLLM and LibreChat, plus the data services |
| 5 | Images (command below) | Official images, pinned by version or digest |
| 6 | LibreChat | A question goes through LiteLLM to the model |
| 7 | `./scripts/usage-report.sh 1` | The same requests: key, model, tokens, estimated cost |
| 8 | Prometheus | The synthetic check: 1 = success; the alert rules are green |

```bash
kubectl -n aigw get pods -o jsonpath='{range .items[*]}{.metadata.name}{"  →  "}{.spec.containers[0].image}{"\n"}{end}'
```

**Note:** this platform does not build its own images. Image building and vulnerability scanning (Dockerfile, Trivy gate, push to ECR with OIDC) are in a separate repository, `container-security-lab`. Its ECR repository and OIDC role are managed in `terraform/envs/dev/ci.tf`.

## 5. Common problems

| Symptom | Cause | Fix |
|---|---|---|
| `kubectl` tries to reach another cluster (for example an old EKS address, "no such host") | Wrong kubeconfig or context in this terminal | `export KUBECONFIG=...` for the lab, or `kubectl config use-context ...` |
| `connection refused` from `kubectl` | SSH tunnel not open | Open the tunnel, then retry |
| A pod in `CrashLoopBackOff` | Read the reason first | `kubectl describe pod <pod> \| grep -A6 "Last State"` and `kubectl logs <pod> --previous` |
| Meilisearch `OOMKilled` at startup | It sized its memory from the node's RAM | Fixed in Git: `MEILI_MAX_INDEXING_MEMORY` and a 1Gi limit. Change limits through a pull request, never with `kubectl edit` (Argo CD selfHeal reverts it) |
| A browser tab stops working | The port-forward stopped when a pod was replaced | Start that port-forward again |
| Argo CD password forgotten | Changed after the first login | Reset the `admin.password` bcrypt hash in the `argocd-secret` Secret (Argo CD documentation) |
| The first LibreChat answer is slow | Cold start of a CPU-only model | Ask a warm-up question before the demo |

## 6. Stop everything

```bash
pkill -f "kubectl.*port-forward"
./scripts/lab-stop.sh
```

Always stop the EC2 instances after a demo, to control cost. To remove everything, see [teardown.md](teardown.md).
