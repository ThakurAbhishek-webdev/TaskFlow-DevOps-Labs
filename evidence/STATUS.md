# Actual execution evidence — 17 December 2026

## Final local run

**100/100** — 38 passed, 0 failed, 0 skipped. The original verifier completed the strict suite with live Kubernetes recovery and a temporary Helm release. Terraform remained deployed with zero drift. Lab 2 ran on a separate Ubuntu VirtualBox VM. The Compose backend used internal port 3100 because another service occupied host port 3000.

- [JSON report](verified/all-report.json) · [JUnit XML](verified/all-junit.xml) · [Full verification log](verified/final-grade.log)
- [Screenshots and monitoring evidence](verified/) · [Written answers](../LAB_ANSWERS.md)

## Earlier pre-deployment run

The remaining notes and reports outside the verified folder describe the earlier environment.
The original `verify.sh` was executed with `--suite all --allow-destructive --strict` and exported its genuine JSON and JUnit reports. Score: **19/100; 8 passed, 9 failed, 21 skipped**. Exit code: 1.

- Passes: Dockerfile strict audit, versioned registry references, Terraform formatting/secret audit/resource coverage, Kubernetes structural audit, Helm strict lint, Helm value override checks.
- Failures: live Nginx HTTP, Terraform validation/plan/state, live Prometheus and Grafana checks. No runtime resources had been deployed in this environment.
- Skips: Docker runtime/registry, VM/SSH, Kubernetes API and live Helm lifecycle. The environment lacks the necessary daemons/cluster and VM runtime.
- Terraform itself and the Docker provider were downloaded and initialized, but its RPC plugin cannot open a Unix socket in this environment (`operation not permitted`), so full validation and provisioning could not execute here.
- Browser screenshot generation was attempted for the standalone build preview, but the local Chromium executable was missing. No live screenshots, registry manifest, Terraform destroy log or Kubernetes/VM/Helm/monitoring runtime evidence have been fabricated.

## Additional genuine static and build checks
- `compose-static.log`: standalone Docker Compose CLI resolves all three Compose configurations (app, VM and monitoring overlay); network, service dependency, private-port isolation and custom Grafana port assertions pass.
- `frontend-build.log`: npm install and Vite production builds for v1 and v2 succeeded. No browser/backend integration test was run.
- `backend-build.log`: npm install succeeded; backend JS syntax checks passed (also listed in static-checks.log).
- `static-checks.log`: Helm lint, override rendering, Terraform formatting, Bash syntax, YAML and Grafana panel/selector checks, plus Terraform provider diagnostic.
- `prometheus-static.log`: Promtool configuration and rule syntax passed; unit tests on **synthetic** series for latency and backend downtime/recovery passed (not a live firing alert).
- `runner-preflight.log`: one-click runner stopped at missing Docker prerequisite.
- `verification.log`, `report.json`, `junit.xml`: original grader's results.

Full live execution requires a Linux host with the dependencies in RUN_ME.md. The configuration code and written answers are implemented; the live lab assignments are **not verified complete**.
