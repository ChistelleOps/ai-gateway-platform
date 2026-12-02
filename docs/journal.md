# Journal

## Day 1 (Mon 11/23)

- 
- Created public repo with folder structure, .gitignore, design doc and plan
- Turned on secret scanning and push protection
- Created project board and Sprint 1 issues (#1-#7)
- Tomorrow 5:00: Terraform remote state (#1) and budget alert (#2)

## Tue 11/24 — Ticket #1 remote state
- State migrated to S3 (bootstrap/terraform.tfstate). Plan = No changes.
- envs/dev backend initialized (key envs/dev/terraform.tfstate).
- Lock test: terraform console did not block. Held the lock with apply at the
  approval prompt instead. Second plan got 412 PreconditionFailed + Lock Info.
  .tflock file seen in S3, then released automatically.

## Tue 11/24 — Ticket #2 budget import
- Budget "billing-Budget" ($10/month) was created by hand in the console.
- Imported with an import block + plan -generate-config-out.
- Cleaned the generated draft: removed computed attributes (arn, id, tags_all),
  account ID, and moved the email to a variable (terraform.tfvars, gitignored).
- Plan = 1 to import, 0 to change. Then No changes.
- prevent_destroy tested with plan -destroy: blocked.

## Fri 11/27 — Day 4
- 4G swap via cloud-init (new server, hostname still OK).
- Docker redo: layers, namespaces, user network DNS, volumes.
- Ollama: 2 models, cold start 6.0s vs warm 2.1s, token usage.
- LiteLLM + Postgres + Redis + Ollama with Compose: all healthy,
  chat through the gateway, fallback tested, spend logged in Postgres.

## Sat 11/28 — Day 5 Parts A and B
- Virtual keys: team budget, allowed models (403), rate limit (429),
  budget (422, soft edge: 0.000242 for 0.0002), block (401).
- LibreChat + MongoDB + Meilisearch behind the gateway, own key librechat-app.
- Proof in LiteLLM logs: per-user attribution (End User), prompt tokens grow
  with the conversation, title generation = 2nd request per new chat.
- Memory: Ollama 1.18 GiB, LiteLLM 1.1 GiB, 4.4 GiB available, swap unused.

After moving to Swarm, curl to localhost:4000 hung, but the service was healthy. The logs showed health checks passing inside the containers, so the problem was the path in. curl -v showed localhost resolved to ::1 (IPv6) first. Swarm's routing mesh only forwards IPv4. With 127.0.0.1 it answered at once.

- Swarm: same 3 keys and chats after the move (external volumes).
- Secrets as files in /run/secrets; config v1 -> v2 rolled with zero failed requests.
- Broken image on purpose: rollback_completed, loop stayed at 200.
- Bug: curl localhost:4000 hung on Swarm. localhost resolved to ::1 (IPv6),
  and the routing mesh forwards IPv4 only. Fixed with 127.0.0.1 (also in the SSH tunnel).
- Zero downtime came from 3 settings together: 2 replicas, start-first ordering, and  a health check, so Swarm only removes an old replica once the new one is healthy. With parallelism 1, it does this one replica at a time.
- Dependency tests moved to Sunday.

## Day 6 (Mon 11/30): k3s cluster with Terraform

**Done**
- Refactored the lab-server module: cloud-init file is now an optional input (`coalesce`). Plan showed "No changes", so the refactor is safe.
- Second server from the same module, with a k3s cloud-init template. Node Ready.
- kubectl from my Mac through an SSH tunnel to 6443. Without the tunnel: connection refused (API server not open to the internet).
- Deployed `hello` (2 replicas, readiness + liveness, requests/limits).

**Drills**
- Self-healing: deleted a pod, the ReplicaSet created a new one.
- Rolling update 1.27 → 1.28: loop stayed 200 the whole time (`maxSurge: 1`, `maxUnavailable: 0`, readiness).
- Bad image tag: ImagePullBackOff, old pods kept serving, rollout stuck but safe. No automatic rollback in Kubernetes → `kubectl rollout undo`.
- port-forward: confirmed `nginx/1.28.3` is live.

**Problems and fixes**
- hello.yaml indentation error → fixed, use `--dry-run=client` before apply.
- Loop pod: `%{http_code}` not quoted, broken by 2 shells → quoted it.
- lab-start.sh: wrong `-chdir` path and `$IDS` printing one item → fixed.

**Learned**
- `rollout undo` makes the cluster differ from Git (drift). The lasting fix is in Git.
- Liveness must not check dependencies: a DB outage would restart every pod.

rollout undo is the fast emergency button, but it makes the cluster differ from Git. With Argo CD auto-sync, it can even be overwritten. The lasting fix is git revert: Git stays the source of truth, the change is reviewed and logged, and Argo CD rolls it out. In a real incident, I may do both: undo to stop the pain, then revert in Git right away.

Liveness answers one question: is this process stuck, so a restart would help? A DB outage is not fixed by a restart. If liveness checks the DB, one DB problem restarts every pod at once and turns a small outage into a big one. Dependencies go in readiness, or nowhere.

I run kubectl get endpoints. If it's empty, either the Service selector doesn't match the pod labels, or the pod isn't Ready, so I check the readiness probe. If the endpoints are there, I check that targetPort matches the container port.

**Next:** deploy the gateway stack on k3s (Helm, PVCs).

## Day 7 (Mon 11/30): gateway stack on k3s

**Done**
- Namespace `aigw`. Secret from a git-ignored `secrets.env` (example file committed).
- Postgres 16 as a StatefulSet with a local-path PVC (5Gi). Redis with password, no persistence.
- Ollama with a PVC for models (Recreate). Models: llama3.2:1b, qwen2.5:0.5b.
- LiteLLM: ConfigMap generated from `stack/litellm-config.yaml`, startup/readiness/liveness probes, 2 replicas.
- First chat completion through Kubernetes (port-forward → LiteLLM → Ollama).

**Problems and fixes**
- `.gitignore` line not working at first → `git check-ignore` caught it before any real value was written.
- Redis: Compose uses `--requirepass`, config reads `os.environ/REDIS_PASSWORD` → added to the Secret, Redis and LiteLLM.
- LiteLLM OOMKilled at 1Gi → raised to 2Gi; `kubectl top` shows ~1Gi at rest.
- `$MASTER` empty in another terminal window → `${#VAR}` to check length safely.
- SSH tunnel dropped when idle → `ServerAliveInterval 60`.

**Learned**
- Secrets are base64, not encrypted. `$(VAR)` works in args/env, not in probes.
- ConfigMap changes need a rollout restart.
- CPU limit throttles (compressible), memory limit kills (not compressible).
- Readiness with the DB: a DB outage removes every LiteLLM pod from the Service.

**Follow-ups:** pin image tags (no `latest`/`main-stable`), Secret encryption at rest, Retain reclaim policy and real storage instead of local-path.

**Next:** Day 8, LibreChat on k3s + Argo CD.

## Day 8 (Tue 12/1): LibreChat on k3s + Argo CD

**Done**
- Early block: Helm chart for hello; `--rollback-on-failure` rolled back a bad image by itself (Helm 4 renamed `--atomic`).
- B0: read Compose first. Names, MongoDB (no auth), LITELLM_API_KEY, baseURL all matched.
- MongoDB and Meilisearch as StatefulSets with PVCs. LibreChat with an initContainer (waits for MongoDB), envFrom Secret, config via subPath.
- LibreChat has its own LiteLLM virtual key (2 models only). First chat through Kubernetes worked.
- Argo CD <version> installed; admin password changed, initial secret deleted. Application `aigw` on `k8s/aigw`, `main`, auto-sync + selfHeal + prune.
- 5 GitOps drills (see dependency-tests.md).

**Problems and fixes**
- `.gitignore` sed didn't match → added `k8s/aigw/*.env` with printf; check-ignore showed both files.
- LibreChat key pasted in chat → rotated: new key, old key deleted, 401 confirmed.
- Memory: ~5.1 GB before Argo CD (Ollama 2.2 GB with a model loaded). Deleted the lab namespace to make room.

**Learned**
- Kubernetes has no depends_on: initContainer or app retries.
- With selfHeal, kubectl changes don't last; rollback = git revert.
- LibreChat keeps stream state in memory → needs shared state (Redis) before 2 replicas (Day 9).

**Follow-ups:** Secrets under GitOps (Sealed Secrets / External Secrets); Argo CD manages itself; pin images (LibreChat latest, LiteLLM main-stable, Ollama); MongoDB auth or NetworkPolicy; remove duplicate `.gitignore` line 18; update librechat.yaml config version.

**Next:** Day 9, HA and HPA.

## Day 9 (Wed 12/2): high availability and autoscaling

**Done**
- PDBs for LiteLLM and LibreChat (minAvailable 1).
- HPA for LiteLLM: 2-3 pods, 70% CPU. Argo CD ignores litellm replicas (ignoreDifferences + RespectIgnoreDifferences).
- LibreChat: 2 replicas, shared state in Redis (USE_REDIS, REDIS_URI with the existing password).
- LiteLLM: preStop pause of 5s.
- All changes through PRs; drills with kubectl on purpose.

**Learned**
- 10 pods on 1 node is scaling, not HA: the node is a single point of failure.
- A PDB makes drains safe, not fast. On one node, a drain can never finish.
- HPA has a 10% tolerance. My load test first failed because the load pod ran on the same node.
- ignoreDifferences ignores a field, not a person; the HPA's min/max in Git are the real limits. RBAC stops manual changes.
- Before scaling an app, check where it keeps state (LibreChat streams were in memory).

**Open:** one 503 out of 343 after adding preStop; repeat with timestamps.

**Limits (single node):** no node-level HA; Postgres, MongoDB, Redis single instance; local-path storage tied to one disk.

**Next:** Day 10, migration with live traffic and rollback drill.

## Day 10 (Wed 12/2): migration Swarm -> k3s with live traffic

**Done**
- B0 checks: stack `ai`, Postgres service `ai_db` (16.16 on both sides), module SG uses separate rule resources (safe to add one).
- Terraform: SG rule k3s -> Swarm on 4000/3080. Tested before (timeout, 000) and after (200).
- Front door (nginx in k3s) with X-Upstream header; users moved to it before the migration.
- Swarm secrets copied into k3s Secrets without printing them (salt, master, JWT, CREDS, LibreChat key).
- Rehearsal: dumps readable, 357 KB + 96 KB.
- Cutover runbook: Argo CD paused, k3s writers at 0, Swarm frozen, dump, restore, counts matched (5/1/4), apps started, Argo CD resumed, switch PR #41 merged.
- Downtime 4 min 13 s, measured by a probe every 0.5 s. Users stayed logged in.
- Rollback drill: 0 failed requests; data divergence 4 vs 5 chats. Forward again; Swarm frozen as fallback.

**Learned**
- The switch is instant when the target is warm; downtime comes from the copy and the cold start.
- Secrets must travel with the data, or keys and logins break.
- Rollback is cheap for traffic and expensive for data: decide a time limit before the window.

**To cut the downtime:** start the new apps before the freeze, script the go/no-go checks, replication for big data.

**Follow-ups:** decommission Swarm after the fallback period (remove migration.tf, then the module call); delete the *.before-day10.env backups and /tmp dumps.

**Next:** Day 11, monitoring and the synthetic check.
