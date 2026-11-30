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
