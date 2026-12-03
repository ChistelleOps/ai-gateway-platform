#!/usr/bin/env bash
# Usage report: requests and tokens per key alias and model, for the last N days (default 7).
# Output: reports/usage-YYYY-MM-DD.csv (reports/ is gitignored).
set -euo pipefail
DAYS="${1:-7}"
[[ "$DAYS" =~ ^[0-9]+$ ]] || { echo "Usage: $0 [days]  (days must be a number)"; exit 1; }
cd "$(dirname "$0")/.."
mkdir -p reports
OUT="reports/usage-$(date -u +%Y-%m-%d).csv"
kubectl -n aigw exec -i postgres-0 -- sh -c \
  'psql -U "${POSTGRES_USER:-postgres}" -d "${POSTGRES_DB:-${POSTGRES_USER:-postgres}}" --csv -v days='"$DAYS"' -f -' \
  > "$OUT" <<'SQL'
SELECT COALESCE(v.key_alias, '(no alias)')         AS key_alias,
       s.model                                     AS model,
       COUNT(*)                                    AS requests,
       COALESCE(SUM(s.prompt_tokens), 0)           AS prompt_tokens,
       COALESCE(SUM(s.completion_tokens), 0)       AS completion_tokens,
       ROUND(COALESCE(SUM(s.spend), 0)::numeric, 4) AS spend_usd
FROM "LiteLLM_SpendLogs" s
LEFT JOIN "LiteLLM_VerificationToken" v ON v.token = s.api_key
WHERE s."startTime" > now() - make_interval(days => :days)
GROUP BY 1, 2
ORDER BY requests DESC;
SQL
echo "Report written to $OUT"
column -s, -t < "$OUT"
