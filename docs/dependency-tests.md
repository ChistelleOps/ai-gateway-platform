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
