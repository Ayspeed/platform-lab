# Demo runbook

A 5–10 minute walkthrough showing the platform working end to end.

## 0. Start and verify

```bash
~/platform-lab/scripts/lab.sh start      # K3s + wait for node Ready
~/platform-lab/scripts/smoke-test.sh     # expected: all checks pass
```

If a check fails, start with `~/platform-lab/scripts/lab.sh status` and
`kubectl get applications -n argocd`. The smoke test is the single command that
proves the cluster converged.

## 1. Open the UIs

In separate terminals:

```bash
# ArgoCD — https://localhost:8080 (accept the self-signed certificate)
kubectl -n argocd port-forward svc/argocd-server 8080:443
kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 -d; echo   # user: admin
```

```bash
# Grafana — http://localhost:3000 (user: admin)
kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80
kubectl get secret -n monitoring grafana-admin \
  -o jsonpath='{.data.admin-password}' | base64 -d; echo
```

```bash
# Demo application — http://localhost:8081
kubectl -n demo port-forward svc/demo-app 8081:80
curl -s http://localhost:8081 | head
```

Talking points while ArgoCD is open: `app-of-apps` → `Applications` → each app
shows rendered manifests from the pinned chart + Git values; `Synced/Healthy`
everywhere; no manual `helm install` in the loop.

## 2. GitOps in action

Make a visible change to the demo page and let ArgoCD reconcile it:

```bash
cd ~/platform-lab
git checkout develop && git pull --ff-only
git checkout -b docs/demo-banner
sed -i 's/Deployed by ArgoCD from GitHub./Deployed by ArgoCD from GitHub — updated by GitOps./' \
  demo/configmap.yaml
git add demo/configmap.yaml
git commit -m "docs(demo): update demo page banner"
git push -u origin docs/demo-banner
gh pr create --base develop --head docs/demo-banner \
  --title "docs(demo): update demo page banner" --fill
gh pr checks --watch
gh pr merge --merge --delete-branch
```

Watch ArgoCD refresh `demo` (or click **Refresh**), then:

```bash
git checkout develop && git pull --ff-only
curl -s http://localhost:8081 | grep 'updated by GitOps'
```

Optional: show self-healing:

```bash
kubectl -n demo scale deployment/demo-app --replicas=3
# wait a few seconds: ArgoCD selfHeal brings it back to 1
kubectl -n demo get deployment demo-app -o jsonpath='{.spec.replicas}{"\n"}'
```

## 3. Policy as code (Audit)

Kyverno is in Audit mode: it records violations in PolicyReports without blocking.

```bash
kubectl -n demo run bad-pod --image=nginx:latest --restart=Never
sleep 15
kubectl -n demo get policyreports | grep bad-pod
kubectl -n demo get events --field-selector involvedObject.name=bad-pod \
  | grep PolicyViolation
kubectl -n demo delete pod bad-pod
```

Expected: a PolicyReport for `bad-pod` with 2 pass / 2 fail, and PolicyViolation
events for `disallow-latest-tag` and `require-resource-limits`. Mention that
`policies/` is deployed by its own ArgoCD Application and tested in CI with
`kyverno test`.

## 4. Grafana and metrics

In Grafana:

- **Dashboards** → Kubernetes / Compute Resources / Cluster (or any default
  kube-prometheus-stack dashboard). The Prometheus datasource is provisioned by
  the chart.
- **Explore** → query `up` or `kube_pod_status_phase` to show live series.
- Show that Loki is parked in `cluster/argocd/apps-disabled/loki.yaml` (no logs
  yet), Falco/Trivy/Ollama are also on-demand to fit the 6 GiB node.

## 5. Secrets

```bash
# Stored sealed in Git (ciphertext), decrypted in-cluster only:
grep -A2 'kind: SealedSecret' secrets/grafana-admin.yaml
kubectl -n monitoring get secret grafana-admin -o jsonpath='{.metadata.name}{"\n"}'
scripts/backup-sealed-secrets.sh /tmp/demo-backup   # shows where the key backup goes
```

Talking point: the repository is public and contains no plaintext secret; the
controller key can be backed up offline (never committed) and restored on a
fresh cluster.

## 6. Optional: wake an on-demand component

```bash
# Trivy Operator (vulnerability scanning):
git mv cluster/argocd/apps-disabled/trivy.yaml cluster/argocd/apps/
git commit -m "feat(trivy): enable vulnerability scanning"
# PR + merge → ArgoCD deploys it; disable again by moving the file back.
```

## Pause and stop

```bash
~/platform-lab/scripts/lab.sh stop   # stops k3s and cleans up containers
```

## Short pitch (30 seconds)

> Single-node K3s lab on WSL2 fully managed by ArgoCD (App of Apps, pinned Helm
> charts, Git as the only source of truth). Security with Kyverno policies in
> Audit mode and unit-tested in CI, Sealed Secrets for a public repo,
> cert-manager PKI, Prometheus + Grafana dashboards, a deployable demo app, and a
> CI pipeline validating Helm renders, Kubernetes schemas, policies, shell
> scripts and secret leaks. Heavy components are on-demand to fit 6 GiB; tradeoffs
> and operating decisions are recorded in ADRs.
