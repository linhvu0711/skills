# What reads each provider

Each command here only reads, and comes from the provider's docs as of 2027-01-01. One that fails or is gone: read the docs page again, and trust it over this table. Every login here can be made by the user alone.

| Provider | Login check, and login | Usage and speed | Bill | Least access that reads it |
|---|---|---|---|---|
| [Vercel](https://vercel.com/docs/cli) | `vercel whoami`, `vercel login` | `vercel billing usage --json`; `vercel metrics schema`, then `vercel metrics <metric> --since 24h` (most need Observability Plus) | `vercel billing overview`, `vercel billing invoices list` | the Usage Viewer role; there is no read-only token |
| [Cloudflare](https://developers.cloudflare.com/analytics/graphql-api/) | `wrangler whoami`, `wrangler login` | `https://api.cloudflare.com/client/v4/graphql`: `workersInvocationsAdaptive`, `d1QueriesAdaptiveGroups`, `r2OperationsAdaptiveGroups`; `wrangler d1 insights <database>` | `GET /accounts/{account_id}/billable/usage` gives usage with no prices | a token with Account Analytics Read and Billing Read |
| [AWS](https://docs.aws.amazon.com/cli/latest/reference/) | `aws sts get-caller-identity`, `aws configure sso` | `aws cloudwatch get-metric-data`, **costs money** per call | `aws ce get-cost-and-usage`, **costs 0.01 USD** per request; `aws budgets describe-budgets` | `ce:GetCostAndUsage`, and read access to CloudWatch |
| [Google Cloud](https://docs.cloud.google.com/monitoring/api/ref_v3/rest/v3/projects.timeSeries/list) | `gcloud auth list`, `gcloud auth login` | `GET https://monitoring.googleapis.com/v3/projects/<id>/timeSeries`, **costs money** past the first million series a month | no command; the billing export in BigQuery, where a query **costs money** | `roles/monitoring.viewer`, `roles/billing.viewer` |
| [Railway](https://docs.railway.com/cli/usage) | `railway whoami`, `railway login` | `railway metrics --since 1h --http`, and `--cpu`, `--memory` | `railway usage`, `railway usage projects`, `railway usage limit status` | the login; there is no read-only token |
| [Fly.io](https://docs.fly.io/monitoring/metrics) | `fly auth whoami`, `fly auth login` | `GET https://api.fly.io/prometheus/<org>/api/v1/query_range` | no command; the Billing page | `fly tokens create readonly` |
| [Supabase](https://supabase.com/docs/reference/cli/supabase-inspect-db) | `supabase whoami`, `supabase login` | `supabase inspect db outliers --remote`, `supabase inspect db calls --remote`; `GET /v1/projects/{ref}/analytics/endpoints/usage.api-counts` | `GET /v2/organizations/{slug}/billing/invoices` (alpha) | a token with `analytics_usage_read` and `billing_read` |
| [Neon](https://neon.com/docs/reference/neon-cli) | `neon me`, `neon login` | `neon inspect db outliers`, `neon inspect db calls`; `GET https://console.neon.tech/api/v2/consumption_history/v2/projects` | `neon orgs spending-limit get`; no invoices | a project key; there is no read-only key |
| [PlanetScale](https://planetscale.com/docs/cli/insights) | `pscale auth check`, `pscale auth login` | `pscale insights queries <database> <branch> --org <org> --sort totalTime --period 24h --format json`, `pscale metrics report` | `pscale billing invoice list --org <org>` | a service token with `read_branch`, `read_database`, `read_invoices` |
| [MongoDB Atlas](https://www.mongodb.com/docs/atlas/cli/current/) | `atlas auth whoami`, `atlas auth login` | `atlas metrics processes <host:port> --granularity PT1H --period P30D`; `atlas performanceAdvisor slowQueryLogs list --processName <host:port>` | `atlas api invoices listInvoices --orgId <id>` | Project Read Only, Organization Billing Viewer; slow query logs need more |
| [Upstash](https://upstash.com/docs/devops/developer-api/redis/get_database_stats) | `upstash redis stats --db-id <id>` answers, `upstash login` | `GET https://api.upstash.com/v2/redis/stats/{id}?period=7d` | the same call: `total_monthly_billing` | an API key made Read Only |
| [Sentry](https://docs.sentry.io/api/) | `sentry info`, `sentry auth login` | `GET /api/0/organizations/{org}/events/` for slow spans, `GET /api/0/organizations/{org}/stats_v2/` for counts | none; the Subscription page | `org:read` |
| [Datadog](https://docs.datadoghq.com/api/latest/usage-metering/) | `GET /api/v1/validate`, `pup auth login` | `pup metrics query --query="<query>" --from="1h"`, `GET /api/v1/usage/summary` | `GET /api/v2/usage/estimated_cost` | `usage_read`, `billing_read`, `timeseries_query` |

## Postgres anywhere

With a read-only login to the database, the view `pg_stat_statements` holds `calls`, `mean_exec_time` in ms, and `rows` per query, when the extension is on. Plain `EXPLAIN` plans a query; `EXPLAIN ANALYZE` runs it, so it stays on the local copy.

## Any other provider

Look in its docs for its command line tool or its API, for the call that reads usage, metrics, or the bill, and for its narrowest read-only access. Found: use it as a row above. Not found: it is a login you lack, and the user can give a page or a file of its numbers.
