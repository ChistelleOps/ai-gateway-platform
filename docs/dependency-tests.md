The 4 failures
#	You break
1	One LiteLLM copy is killed	
There are 2 copies. What does Swarm do when one dies? Will the request loop show errors?

swarm try to restart a new one when another dies and we can check the logs. The request loop will not show error as one is still up.

No errors: the other copy serves, and Swarm starts a new one

Observed: Task failed with exit 137. Swarm started a replacement in the same minute. Loop: 0 errors.
User impact: None.
Recovery time: less than 1 minute (or your exact times, if you noted them)

"I killed one of the two gateway replicas during a request loop: zero failed requests, and Swarm replaced it automatically within a minute."


2	Redis is down
What does LiteLLM keep in Redis? Is Redis needed to answer a chat, or only to count?

Redis is needed for count, not to answer a chat. we can see on the lite llm ui logs that there is an issue with the count.

Chats still work; counting and rate limits are affected

When Redis went down, LiteLLM opened a circuit breaker and fast-failed Redis calls, so chats kept working with no extra latency.


3	Postgres is down
What does LiteLLM read from Postgres at each request? (Hint: the 4 checks.) And what does it write after?
postgres check 3 things: the key, the allowed model, budget. If it's down, the chat can still work but the costs are not going to be recorded as for redis that is for the count and rate limit.

Chats may still work; costs not recorded. To test: can you create a new key?

I expected Postgres to only affect cost tracking, but every virtual-key request failed with 503, because keys are verified in Postgres. Only the master key still worked. So Postgres is on the critical path, and in production it needs high availability, like RDS Multi-AZ. LiteLLM reconnected by itself when the database came back.

4	Ollama is down
Who makes the answers? Can the fallback to qwen-small help? (Hint: where does qwen-small run?)
Ollama is where both models run. so if it's down, there won't be connexion between it and liteLLM. There won't be any fall back to quen-small.

Errors for every chat; the fallback can't help (same server)
When the model backend went down, the gateway's health check stayed green, while every chat returned a 500. Health endpoints only check the gateway's own dependencies, so I add a synthetic check: a real test request on a schedule, which alerts on what users actually experience.

## Kubernetes (Day 7, k3s)

| Test | Result | Why |
| --- | --- | --- |
| D1 LiteLLM rollout restart | Virtual key still 200 | Keys live in Postgres; LiteLLM pods are stateless |
| D2 delete postgres-0 | Same pod name, same PVC/PV, key still 200 | StatefulSet reattaches data-postgres-0 |
| D3 Ollama rollout restart | Both models still listed, no download | Models live on the ollama-models PVC; Recreate only sets the order |
| D4 ConfigMap change, no restart | File in pod updated after ~1 min, /v1/models unchanged until rollout restart | LiteLLM reads its config only at startup |
| D5 Postgres scaled to 0 | LiteLLM 0/1 NotReady, 0 restarts, Service had no endpoints; back to 1/1 by itself | Readiness includes the DB, liveness does not |

Design question from D5: DB in readiness = whole gateway leaves the Service during a DB outage. Trade-off to decide.

## GitOps (Day 8, Argo CD)

| Drill | Result | Why |
| --- | --- | --- |
| E1 kubectl scale litellm to 1, manual sync | OutOfSync, Diff showed 1 live vs 2 in Git; nothing fixed until Sync | Manual sync only reports drift |
| E2 same, with automated + selfHeal | Desired count back to 2 in seconds, initiatedBy automated: true; pod ready after its startup probe | selfHeal re-applies Git |
| E3 Redis limit 128Mi -> 192Mi through PR #28 | New Redis pod; Argo revision = merge commit d94df55; no kubectl apply | The merge is the deploy |
| E4 bad image through PR #29, then kubectl rollout undo | Undo lasted seconds; selfHeal recreated a bad pod (czgw7) | Git still held the bad tag |
| E4 git revert through PR #30 | Bad pod removed, main-stable back; the 2 good pods never restarted | Rollback = git revert; maxUnavailable 0 kept zero downtime |

## HA and autoscaling (Day 9)

| Drill | Result | Why |
| --- | --- | --- |
| Drain node, LiteLLM only (PDB minAvailable 1) | 1 pod evicted, 2nd refused by the PDB; replacement Pending (node cordoned); 0 failed requests in 13 min | PDB limits voluntary disruptions; one node means drain can never finish |
| Manual scale LiteLLM to 1 | HPA restored 2 within seconds; Argo CD ignored it | HPA owns replicas (min/max in Git) |
| Load test, target 70% | No scale-up: CPU 65-71%, inside the 10% tolerance; load pod used 1.3 of 2 CPUs | Load generator on the same node starved the target |
| Target 50% via PR | 2 -> 3 pods; new pod Ready in ~70s; back to 2 about 2 min after the load stopped | ceil(2 x 68/50) = 3, capped by maxReplicas |
| LibreChat 2 replicas + Redis | Logs show Redis clients and pub/sub, no in-memory streams; pod deleted, user stayed logged in | JWT_SECRET shared, chats in MongoDB, streams in Redis |
| Delete a LiteLLM pod, no preStop | 3943 requests, 0 failures | Single node: endpoint update is very fast |
| Delete a LiteLLM pod, preStop 5s | 343 requests, 1 x 503 (0.3%) | Open: one run only; repeat with timestamps |

## Migration Swarm -> k3s (Day 10)

| Event | Downtime | Data |
| --- | --- | --- |
| Cutover (freeze 20:09:47 UTC -> last 502 at 20:14:00) | 4 min 13 s | Counts matched: 5 keys, 1 user, 4 chats; users stayed logged in |
| Rollback to Swarm (revert PR) | 0 failed requests | Divergence: Swarm 4 chats, k3s 5 (chat written after the cutover) |
| Forward again (revert of the revert) | (from probe) | k3s data back, 5 chats |

Where the cutover time went: dump + restore took seconds (357 KB + 96 KB); ~1 min 50 s freeze-to-start (including manual count checks); ~2 min app startup; 16 s Argo CD sync + front door rollout.
