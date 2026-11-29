# Monitoring setup: publishing rules and dashboards to Grafana Cloud

End-to-end order. The agent that sends metrics and logs (Grafana Alloy: vault entry, Secret `grafana-cloud`, variables, deploy, verify) lives in **mm-ansible**:
do its steps first, in the "Monitoring" section of that README (`roles/alloy/README.md` for the role). This repository only publishes the alert rules and the dashboards.

```
mm-ansible: Alloy (Grafana Cloud URLs, agent token, vault, Secret, deploy, verify)
mm-monitoring: 1 Collect URLs → 2 Create tokens → 3 Repository + environment → 4 First publish → 5 Alert notifications
```

## 0. Prerequisites

To publish by hand (step 4) you need `mimirtool`, `curl` and `jq` (`brew install mimirtool jq`); `promtool` is optional (`make lint`). **Not needed** if only the GitHub
Monitoring workflow publishes: the runner installs `mimirtool` and `promtool` itself and has `curl` and `jq`.

## 1. Collect URLs and IDs from Grafana Cloud

grafana.com > My Account > your stack > Details (the agent's own URLs are in the mm-ansible guide).

| Item | Where | Example | Used as |
|---|---|---|---|
| Prometheus instance ID | Prometheus > Details | `1234567` | `GRAFANA_INSTANCE_ID` |
| Ruler URL | Prometheus > Details (the host, no path) | `https://prometheus-prod-13-prod-us-east-0.grafana.net` | `GRAFANA_RULER_URL` |
| Stack URL | the stack | `https://acme.grafana.net` | `GRAFANA_URL` |

## 2. Create the tokens

Three credentials, none shared with the agent's `alloy-<cluster>` token (that one lives in the cluster, see mm-ansible).

| Name | Kind and scope | Lives in |
|---|---|---|
| `rules-admin` | Access Policy, `rules:read` + `rules:write` | your machine, GitHub environment `monitoring` (`GRAFANA_RULES_TOKEN`) |
| `rules-read` | Access Policy, `rules:read` | GitHub environment `monitoring` (`GRAFANA_RULES_READ_TOKEN`) |
| `dashboards-admin` | Grafana service account, role Editor (token `glsa_...`) | your machine, GitHub environment `monitoring` (`GRAFANA_DASHBOARDS_TOKEN`) |

1. grafana.com > My Account > Security > **Access Policies** > Create access policy. Pick the stack as the realm and the scopes above, then **Add token** and copy it (shown once).
2. `dashboards-admin`: in the stack's Grafana, Administration > Users and access > **Service accounts** > Add service account (role Editor) > Add service account token.

## 3. Repository and GitHub environment

Create the repository, the environment `monitoring` (variables and secrets), the merge settings and the ruleset: README, "Set up the repository (once)".
From then on a pull request touching `rules/`, `dashboards/` or `tests/` is validated and gets a comment with the rules diff, a merge to `main` publishes (one run at a time),
and a weekly job reports hand edits made in Grafana. The tokens can change monitoring and nothing in the cluster.

## 4. First publish

Through GitHub: `gh workflow run Monitoring`, `gh run watch`. Or by hand (read the tokens without leaving them in the shell history):

```bash
read -rs GRAFANA_RULES_TOKEN;      export GRAFANA_RULES_TOKEN
read -rs GRAFANA_DASHBOARDS_TOKEN; export GRAFANA_DASHBOARDS_TOKEN
export GRAFANA_RULER_URL=https://prometheus-prod-13-prod-us-east-0.grafana.net
export GRAFANA_INSTANCE_ID=1234567
export GRAFANA_URL=https://acme.grafana.net

make load-grafana ARGS=--dry-run     # what would change
make load-grafana                    # publish
```

The dashboard `Platform: services` appears in the folder `Platform`. Its `datasource` variable defaults to `grafanacloud-<stack>-prom` and `loki` to
`grafanacloud-<stack>-logs` (override with `GRAFANA_DATASOURCE_NAME` and `GRAFANA_LOKI_DATASOURCE_NAME`). Pick a service and check the Logs row.
If the rules and dashboards were published before from mm-ansible, this first publish shows them as unchanged.

## 5. Alert notifications (Grafana Cloud UI, not in git)

1. Alerting > Contact points: `email` (your address).
2. Contact point `telegram`: a **new bot and a new chat made for alerts** (BotFather token and chat id stay in Grafana Cloud; not the bot of courier or bvchain).
3. Notification policy on the `severity` label: `critical` to telegram + email, `warning` to email only; group by `alertname` and `namespace`, repeat every several hours, short group wait.
4. Press **Test** on each contact point.
