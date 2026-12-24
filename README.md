# mm-monitoring

The alert rules and the dashboards of the platform. **Git is the source of truth**: a change is a pull request, and merging publishes it to Grafana Cloud
(`scripts/load-grafana.sh`, run by `.github/workflows/monitoring.yml`). The cluster is not touched: the agent that collects the metrics and logs (Grafana Alloy) is
the role `alloy` of **mm-ansible** (its README, "Monitoring").

**The rules and dashboards depend on the metric and label names the agent and the services produce** (`job`, `namespace`, `pod`, `kube_*`, `grpc_*`).
A change to the agent values in mm-ansible (relabeling, `excludeMetrics`, the scrape setup) needs a matching pull request here, and the other way round.

```
rules/<name>.yaml          plain rule groups (Prometheus format); one Grafana rule namespace per file
dashboards/<name>.json     one dashboard per file; "uid" = the file name, "id": null, a `datasource` variable
tests/*_test.yaml          promtool tests of the rules (not published)
scripts/                   load-grafana.sh (publish), check-monitoring.sh (offline checks)
```

| File | What |
|---|---|
| `rules/platform.yaml` | Everything generic, written over labels (`job`, `namespace`, `pod`, `route`, `grpc_service`), never over a service name: `ServiceDown`, `GRPCErrorRatioHigh`, `GRPCLatencyHigh`, `HTTP5xxRatioHigh` (services and ingress), `JobFailed` (bvchain, bvreport), `PodRestarting`, `PodNotReady`, `PodNearResourceLimit` (memory and CPU throttling, only where a limit exists), `AutoscalerAtMax`, `NodeDiskFilling`, `NodeMemoryHigh`, and for the **background jobs of every service** (`worker_job_*`, any job started with `worker.Every` and `worker.EveryName`): `WorkerJobStale`, `WorkerJobNeverSucceeded`, `WorkerJobFailing`, `WorkerJobPanicked` |
| `rules/gatekeeper.yaml` | `POST /graphql` of the gateway (`gatekeeper_graphql_*`): `GraphQLInvalidRequests` (a web app and the gateway disagree on a field), `GraphQLFieldErrorsHigh`, `GraphQLRateLimited`, `GraphQLDocumentsRefused` |
| `rules/courier.yaml` | The queue and the deliveries (`courier_*`), `CourierMetricsMissing`, `CourierWorkerRestarting` |
| `rules/library.yaml` | The ebook service and its worker (`library_*`): `LibraryVolumeLow`, `LibraryVolumeAlmostFull`, `LibraryDependencyDown`, `LibraryUploadErrors`, `LibraryUsersAtQuota`, `LibrarySystemFundHigh`, `LibraryOrphansNotCollected`, `LibraryWorkerJobStale`, `LibraryWorkerJobNeverSucceeded`, `LibraryWorkerRestarting`, `LibraryMetricsMissing`, `LibraryWorkerMetricsMissing` |
| `rules/identity.yaml` | Sign in and registration (`identity_*`): `IdentitySignInErrors` (critical), `IdentitySignInInvalidSpike`, `IdentitySignInRateLimited`, `IdentityRegistrationsSpike`, `IdentityRegistrationErrors` |
| `rules/chess.yaml` | Puzzle imports and the worker (`chess_puzzle_import*`): `ChessImportStalled`, `ChessImportSplittingLong`, `ChessImportFailed`, `ChessWorkerRestarting` |
| `rules/dictionary.yaml` | Export jobs and the worker (`dictionary_export_*`, `dictionary_tasks_total`): `DictionaryExportsStuck`, `DictionaryExportLeasesExpired`, `DictionaryExportsFailing`, `DictionaryTasksFailing`, `DictionaryWorkerRestarting`, `DictionaryMetricsMissing` |
| `rules/billing.yaml` | Bills and payments (`billing_*`): `BillingOperationsStuck` (critical), `BillingReconciliationRequired`, `BillingPaymentsStuckInReview`, `BillingPeriodGenerationErrors`, `BillingAuditOutboxStuck`, `BillingDependencyDown`, `BillingMetricsMissing` |
| `rules/integration.yaml` | Provider connections and their syncs (`integration_*`): `IntegrationSyncOverdue`, `IntegrationProviderFailing`, `IntegrationProviderConnectionsInError`, `IntegrationDependencyDown`, `IntegrationMetricsMissing` |
| `rules/media.yaml` | The streaming service (`media_*`): `MediaLibraryMissing`, `MediaFFmpegErrorsHigh`, `MediaFFmpegTimeouts`, `MediaFFmpegBusy`, `MediaSessionsNearLimit`, `MediaCacheFull`, `MediaMetricsMissing` |
| `rules/timeline.yaml` | LifeTime (`timeline_*`): `TimelineStorageErrors`, `TimelineVideosStuck`, `TimelineVideosFailing`, `TimelineFileDeleteFailing`, `TimelineFileTrashBacklog`, `TimelineMetricsMissing` |
| `rules/transcoder.yaml` | ffmpeg and its worker (`transcoder_*`): `TranscoderDiskLow`, `TranscoderQueueStuck`, `TranscoderPreviewSlow`, `TranscoderTasksFailing`, `TranscoderUploadErrors`, `TranscoderMetricsMissing` |
| `dashboards/platform.json` | **One generic dashboard for every service**, picked with the `service` variable (RED, the background jobs, pods against requests and limits, replicas, autoscaler, ingress). A new service appears as soon as its chart sets `application.metrics.enabled` |
| `dashboards/{courier,identity,gatekeeper,dictionary-worker,library,media,billing,integration,chess,timeline,transcoder}.json` | Only for a service with metrics of its own |

## Severity and notifications

Every rule carries a `severity` label. Grafana Cloud routes on it (set up in the UI, once; `SETUP.md`): `critical` goes to Telegram and email, `warning` to email only.
`critical`: `ServiceDown`, `GRPCErrorRatioHigh`, `HTTP5xxRatioHigh`, `JobFailed`, `NodeDiskFilling`, `CourierDeliveryDead`, `CourierQueueStuck`, `CourierDependencyDown`, `CourierMetricsMissing`, `LibraryVolumeAlmostFull`, `LibraryDependencyDown`, `LibraryMetricsMissing`, `LibraryWorkerMetricsMissing`, `MediaLibraryMissing`, `MediaMetricsMissing`, `BillingOperationsStuck`, `BillingDependencyDown`, `BillingMetricsMissing`, `IntegrationDependencyDown`, `IntegrationMetricsMissing`, `IdentitySignInErrors`, `DictionaryMetricsMissing`, `TimelineStorageErrors`, `TimelineMetricsMissing`, `TranscoderDiskLow`, `TranscoderQueueStuck`, `TranscoderMetricsMissing`.
`warning`: latency, restarts, not ready, near a limit, autoscaler at max, memory high, the rest of courier's.

## Rule of use

- **Edit the files in git, not in the Grafana UI.** The next publish overwrites the UI copy, and the weekly drift check reports hand edits to rules.
- A dashboard built in the UI is exported (*Share > Export*, as JSON), saved as `dashboards/<name>.json` with `"uid": "<name>"`,
  `"id": null` and a `datasource` variable (`{"name": "datasource", "type": "datasource", "query": "prometheus"}`, panels use `"datasource": {"type": "prometheus", "uid": "${datasource}"}`), and committed.
- **Removing a rule or a dashboard is a deliberate manual step**: the script never deletes. Delete the file, then remove it in Grafana Cloud (a whole rule namespace:
  `mimirtool rules delete <file name> --address ... --id ... --key ...`; a dashboard: the UI or `DELETE /api/dashboards/uid/<uid>`).

## Add a rule or a dashboard

1. Copy the closest file, change it. A rule needs `severity` (`critical` or `warning`), a `summary`, and should use labels, not names.
2. `make lint` (runs `scripts/check-monitoring.sh`: `promtool check rules`, `promtool test rules`, the dashboard JSON checks; `promtool` is optional locally). Add a case to `tests/` for a new expression.
3. `make load-grafana ARGS=--dry-run` (needs the tokens in the environment) shows what would change; or open the pull request: the Monitoring workflow comments the diff.
4. Merge: the workflow publishes. The first publish of a namespace also creates it; check with `mimirtool rules list`.

A new **service** with no metrics of its own needs no file here. A service with its own metrics (`<service>_<thing>_<unit>`, `gocommon/README.md`) adds `rules/<service>.yaml` and `dashboards/<service>.json`.

## The dashboards' data source

Each dashboard has a `datasource` variable. The loader sets its default to the stack's metrics data source (`grafanacloud-<stack>-prom`, the stack taken from `GRAFANA_URL`, or `GRAFANA_DATASOURCE_NAME`).
A dashboard with a Logs row also has a `loki` variable (`{"name": "loki", "type": "datasource", "query": "loki"}`, panels use `"uid": "${loki}"`), defaulted to `grafanacloud-<stack>-logs` (`GRAFANA_LOKI_DATASOURCE_NAME`).
`platform.json` has one: log volume by pod and the lines of the chosen service, filtered by the `search` text box.
Dashboards are placed in the folder `Platform` (created when missing, `GRAFANA_FOLDER_UID`/`GRAFANA_FOLDER_TITLE` change it).

## Series budget

Free tier: about 10,000 active series. The panels and rules use only metrics that are kept by default (`kube_*`, `container_*`, `node_*`, the application metrics).
Logs have a volume budget instead: about 50 GB a month on the free tier (Loki usage page). Log panels select by `namespace` and `pod`, never by line content, so they cost nothing to ingest.
A histogram costs 8 buckets + sum + count per label set, so keep `grpc_method` and `route` to the real ones.

## Set up the repository (once)

The same conventions as the other repositories (owner `huponx`; the ruleset is the one of `charts`, `mm-deploy` and `mm-ansible`). Everything is done with the
[GitHub CLI](https://cli.github.com/) (`gh auth login` first). Nothing here is run for you.

### 1. Create the repository and push

```bash
git init -b main && git add . && git commit -m "Initial commit"
gh repo create huponx/mm-monitoring --private --source=. --push
```

Rulesets and required reviewers on private repositories need a paid GitHub plan (Pro, Team or Enterprise); public repositories have them for free.

### 2. Environment `monitoring`, variables and secrets

The workflow jobs that talk to Grafana Cloud run in the environment `monitoring`; an optional required reviewer gates them (it gates the pull request diff job too).

```bash
REPO=huponx/mm-monitoring

# Environment, with a required reviewer (REVIEWER is a GitHub username); use `-X PUT` without --input for none
REVIEWER_ID=$(gh api users/REVIEWER --jq .id)
gh api -X PUT "repos/$REPO/environments/monitoring" \
  --input - <<EOF
{ "reviewers": [ { "type": "User", "id": $REVIEWER_ID } ] }
EOF

gh variable set GRAFANA_URL          --env monitoring --body "https://acme.grafana.net"
gh variable set GRAFANA_RULER_URL    --env monitoring --body "https://prometheus-prod-NN-<region>.grafana.net"
gh variable set GRAFANA_INSTANCE_ID  --env monitoring --body "1234567"
gh variable set GRAFANA_FOLDER_UID   --env monitoring --body "platform"    # optional
gh variable set GRAFANA_FOLDER_TITLE --env monitoring --body "Platform"    # optional

# Secrets are prompted for, never typed on the command line
gh secret set GRAFANA_RULES_TOKEN      --env monitoring    # rules-admin
gh secret set GRAFANA_RULES_READ_TOKEN --env monitoring    # rules-read
gh secret set GRAFANA_DASHBOARDS_TOKEN --env monitoring    # dashboards-admin

gh variable list --env monitoring
gh secret list   --env monitoring
```

The Grafana Cloud tokens (never in git, never in the cluster; they can change monitoring and nothing else):

| Name | Kind and scope | Secret |
|---|---|---|
| `rules-admin` | Access Policy, `rules:read` + `rules:write` | `GRAFANA_RULES_TOKEN` (the publish) |
| `rules-read` | Access Policy, `rules:read` only | `GRAFANA_RULES_READ_TOKEN` (pull request diffs, drift) |
| `dashboards-admin` | Service account of the stack's Grafana, role Editor, token `glsa_...` | `GRAFANA_DASHBOARDS_TOKEN` |

Create an Access Policy at grafana.com > My Account > Security > Access Policies (realm: the stack, then **Add token**; shown once). The service account: the stack's Grafana,
Administration > Users and access > Service accounts > Add service account token. `GRAFANA_URL`, `GRAFANA_RULER_URL` and `GRAFANA_INSTANCE_ID` are in `SETUP.md` (step 1).
`GRAFANA_FOLDER_UID` is in the folder's URL (`/dashboards/f/<UID>/`) or `GET /api/folders`; without these two variables the folder is `platform` / `Platform`.

### 3. Merge settings and the ruleset for `main`

```bash
REPO=huponx/mm-monitoring

# Squash only, delete the branch on merge
gh api -X PATCH "repos/$REPO" -F allow_squash_merge=true -F allow_merge_commit=false \
  -F allow_rebase_merge=false -F delete_branch_on_merge=true \
  -f squash_merge_commit_title=PR_TITLE -f squash_merge_commit_message=PR_BODY

# PR required (squash only, 0 approvals so you can merge your own PR), strict required check, no force push, no deletion
cat > main-ruleset.json <<'JSON'
{
  "name": "main",
  "target": "branch",
  "enforcement": "active",
  "conditions": { "ref_name": { "include": ["~DEFAULT_BRANCH"], "exclude": [] } },
  "bypass_actors": [
    { "actor_id": 5, "actor_type": "RepositoryRole", "bypass_mode": "pull_request" }
  ],
  "rules": [
    { "type": "deletion" },
    { "type": "non_fast_forward" },
    {
      "type": "pull_request",
      "parameters": {
        "required_approving_review_count": 0,
        "dismiss_stale_reviews_on_push": false,
        "require_code_owner_review": false,
        "require_last_push_approval": false,
        "required_review_thread_resolution": false,
        "allowed_merge_methods": ["squash"]
      }
    },
    {
      "type": "required_status_checks",
      "parameters": {
        "strict_required_status_checks_policy": true,
        "required_status_checks": [ { "context": "validate (rules and dashboards)" } ]
      }
    }
  ]
}
JSON
gh api "repos/$REPO/rulesets" --method POST --input main-ruleset.json
rm main-ruleset.json       # the file is only an input, do not commit it

# Check
gh api "repos/$REPO/environments/monitoring" --jq '.protection_rules'
gh api "repos/$REPO/rulesets" --jq '.[] | {id, name, enforcement}'
```

The status check name is the job name (`validate (rules and dashboards)` in `monitoring.yml`). A check only appears in the list after it has run once, so open one pull request first
(and create the ruleset after it). Repository admins bypass through a pull request.

### 4. Run it by hand

```bash
gh workflow run Monitoring         # validate + publish
gh run watch
make load-grafana ARGS=--dry-run   # from your machine, tokens in the environment: reports "unchanged" after a publish
```

The publish is idempotent and keyed by the rule namespace (the file name) and the dashboard `uid`, so the first publish from this repository shows what is already in Grafana as unchanged.
