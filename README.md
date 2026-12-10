# AI Gateway Platform

A hands-on lab that rebuilds a small enterprise AI platform and migrates it from **Docker Swarm to Kubernetes** with live traffic.

- **The stack:** [LiteLLM](https://github.com/BerriAI/litellm) as the AI gateway (virtual keys, budgets, rate limits), [LibreChat](https://github.com/danny-avila/LibreChat) as the chat app, with Postgres, Redis, MongoDB, Meilisearch and a local model on Ollama.
- **The platform:** AWS (EC2) built with Terraform; Docker Compose → Docker Swarm → k3s; GitOps with Argo CD; Prometheus, Grafana and a synthetic check.
- **What it is:** a self-built lab, on single-node clusters and small local models (Ollama instead of a managed model service). The goal is the **process**: build it in code, migrate it safely, measure everything, and write down what was learned.

## Status

The AWS lab was **decommissioned on December 10, 2026**, to stop costs ([teardown.md](docs/teardown.md)). Everything can be rebuilt from this repository in about an hour ([rebuild.md](docs/rebuild.md)).

## Architecture (final state)

```
                 Users (browser, API clients)
                              |
                  front door (nginx, 2 replicas)
                     :3080          :4000
                       |               |
                LibreChat x2  ---->  LiteLLM x2 (HPA 2-3)  ---->  Ollama (PVC)
                 |    |    |            |        |
           MongoDB  Meili  Redis <------+     Postgres
          (PVC)    (PVC)  (shared state)    (keys, spend)

  namespace aigw on k3s (EC2, Terraform)  ·  Argo CD syncs k8s/aigw from main
  monitoring: kube-prometheus-stack + blackbox exporter (synthetic check every 30 s)
  egress: NetworkPolicy allows only DNS and in-namespace traffic
```

## Results (measured)

| What | Result |
|---|---|
| **Migration Swarm → k3s**, with live traffic through the front door | **4 min 13 s** of downtime during a planned write freeze; row counts matched (keys, users, chats); users stayed logged in (same secrets moved) |
| **Rollback drill** | **0 failed requests**; showed that data written after the cutover only exists on the new side |
| **Node drain** with a PodDisruptionBudget (minAvailable 1) | **0 failed requests** in 13 minutes |
| **Autoscaling** (HPA on CPU) | 2 → 3 LiteLLM pods under load, new pod ready in about **70 s** |
| **Bad release** under Argo CD | `kubectl rollout undo` was reverted by selfHeal; fixed with `git revert`, the old pods kept serving |
| **Pod deletion** during a request loop | **3,943** requests, 0 failures |
| **Synthetic check** (`/v1/models` through the front door, dedicated key) | 200 in **25 ms**; blocking the key gave a **401** and fired the alert |
| **Real usage vs. requests** (Prometheus) | LiteLLM used ~1 GiB with a 512Mi request → request raised to 1Gi |
| **Air-gap readiness** | 27 images from 5 registries inventoried; floating images pinned by digest; egress locked, the platform still works |

## Repository layout

| Path | What it holds |
|---|---|
| `terraform/bootstrap` | Remote state (S3, versioning, encryption, native locking) and an imported budget |
| `terraform/envs/dev` | The lab servers (one reusable `lab-server` module, used for Swarm and for k3s), the migration network rule, and CI resources (ECR, GitHub OIDC role) |
| `terraform/modules/lab-server` | EC2 with IMDSv2, encrypted disk, a security group from one IP, cloud-init |
| `stack/` | The original platform: Docker Compose and the Swarm stack file, LiteLLM and LibreChat configs |
| `k8s/aigw` | The platform on Kubernetes: StatefulSets for the databases, Deployments with probes, PDBs, HPA, front door, alerts, NetworkPolicy |
| `k8s/argocd` | Argo CD Applications: the platform, kube-prometheus-stack, the blackbox exporter |
| `scripts/` | `lab-start.sh` / `lab-stop.sh` (stop EC2 when not in use), `tf-init.sh`, `usage-report.sh` |
| `docs/` | Design, daily journal, dependency failure tests, demo, rebuild and teardown guides |

## How to run it

> Secrets are never in Git. Each `*.env.example` file lists the variables to fill in; the real `.env` files are ignored.

The full steps are in **[docs/rebuild.md](docs/rebuild.md)**. In short:

1. **AWS:** `terraform apply` in `terraform/envs/dev` (the state bucket and budget in `terraform/bootstrap` already exist).
2. **Reach the cluster:** an SSH tunnel to the k3s API (port 6443); the API is never open to the internet.
3. **Secrets:** create the Kubernetes Secrets from the filled `.env` files.
4. **Deploy:** install Argo CD, then apply the Applications in `k8s/argocd/`. From then on, every change is a pull request: Argo CD applies `main`.
5. **Use it:** `./scripts/lab-start.sh` / `./scripts/lab-stop.sh`, the demo in [docs/demo.md](docs/demo.md), and `./scripts/usage-report.sh 7` for usage per key and model.
6. **Remove it:** [docs/teardown.md](docs/teardown.md).

## What I learned (short)

- **Measure before setting limits.** LiteLLM and Grafana were both OOMKilled with guessed memory limits.
- **Readiness is not the whole path.** With the model down, health checks stayed green while chats failed, so the platform needs a synthetic check.
- **The data and the secrets are the migration.** Moving the same keys and salt kept every API key and login working.
- **Git is the source of truth.** With selfHeal on, the rollback is `git revert`, not a manual command.

## Production differences

| In this lab | In production on EKS |
|---|---|
| One k3s node | Managed node groups across 2–3 Availability Zones, plus Karpenter or Cluster Autoscaler |
| `local-path` storage | EBS CSI, or managed databases |
| nginx front door, port-forward | AWS Load Balancer Controller (ALB) |
| Ollama | A managed model service, reached with a pod IAM role (IRSA or Pod Identity) and a VPC endpoint |
| Secrets from `.env` files | AWS Secrets Manager + External Secrets Operator |
| Public registries | A mirrored internal registry, images pinned by digest |
| No receiver in Alertmanager | Alerts routed to on-call (email, Teams, PagerDuty) |

## Details

- [docs/design.md](docs/design.md): objectives, architecture, test plan
- [docs/journal.md](docs/journal.md): what was done each day, with the numbers and the problems solved
- [docs/dependency-tests.md](docs/dependency-tests.md): what happens when each dependency fails
- [docs/demo.md](docs/demo.md): how to start the lab and show the platform in about 5 minutes
- [docs/rebuild.md](docs/rebuild.md): rebuild the whole lab from scratch
- [docs/teardown.md](docs/teardown.md): what was destroyed on December 10, 2026, and how
