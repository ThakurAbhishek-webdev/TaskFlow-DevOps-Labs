# TaskFlow — automated six-lab DevOps solution

This working branch contains the original TaskFlow app plus configuration for all six labs, an automation runner, conceptual answers and actual verification evidence. The original `verify.sh` contents are unchanged (only its executable bit changed).

## Final verification

The local run passed all 38 tests for **100/100**. See the [final evidence](evidence/STATUS.md). The original setup notes below describe the initial environment before local deployment.

## Initial execution status
The source repository was cloned and the changes were committed in the local `devops-labs` branch. The connected GitHub account has read-only access to the original repository, so these commits were not pushed there. The downloadable project includes its Git history.

The supplied environment lacks Docker, Multipass, Minikube and kubectl, and rejects Unix sockets used by Terraform provider plugins. Docker builds, container deployment, registry pushes, VM deployment, Terraform provisioning, Kubernetes rollout/chaos, live Helm revisions, live observability and live screenshots were **not completed here**. Helm lint and value overrides passed, both frontend version builds succeeded with npm, backend dependencies installed and JS syntax checked, Prometheus rule and config checks plus synthetic alert tests passed, and Terraform formatting passed. See `evidence/STATUS.md` and the original verifier's unmodified results.

## Local execution on Windows + Ubuntu WSL2
Extract the full archive, then double-click `START_ON_WINDOWS.cmd` inside TaskFlow. It opens the default WSL distribution, copies the project to Ubuntu's Linux filesystem if necessary, installs the official Codex CLI if absent, and launches the local agent with the full task. Sign in with ChatGPT and approve authorized commands when requested. It will work on the actual laptop, not the cloud workspace. If the default WSL distribution is not Ubuntu, open Ubuntu manually, navigate to the extracted project, and run `bash scripts/start-local-agent.sh`. If the Windows Docker Desktop WSL integration toggle is disabled, enabling it is a genuine manual prerequisite. Windows-side Multipass and VM registry networking are machine-specific, and the agent must inspect/adjust them before claiming success. The launcher has not been executed on your PC by the web chat. The optional `scripts/install-lab-tools.sh` installs missing Linux CLIs but does not overwrite Docker Desktop or install a fake VM.

## One command to run on a capable host
Use a dedicated **native Ubuntu 22.04/24.04** lab machine with hardware virtualization, at least 4 cores, 16 GB RAM recommended and ample disk. WSL2/Docker Desktop may require separate VM networking and exporter adjustments. Install Git, Docker Engine + Compose v2, Multipass, Terraform 1.9+, Minikube, kubectl, Helm 3, Bash, curl, jq, OpenSSH, openssl, and iproute2. Ensure Docker is running and your user can access it. Check available ports and VM capabilities; use your own lab host only.

Extract the archive, open a terminal inside the TaskFlow folder and run:

```bash
chmod +x verify.sh scripts/*.sh
./scripts/run-labs.sh all
```

The runner creates a random local `.env` if absent, checks prerequisites, runs each lab in order, performs the requested lifecycle operations, records per-lab verification results and exports a final strict report to `evidence/live/`. It stops on a failed step rather than claiming success. If a custom registry/VM layout needs adjustment, use the independent commands below.

```bash
./scripts/run-labs.sh lab1
./scripts/run-labs.sh lab2
./scripts/run-labs.sh lab3
./scripts/run-labs.sh lab4
./scripts/run-labs.sh lab5
./scripts/run-labs.sh lab6
```

The runner uses `verify.local.env` (ignored by Git), initialized from `verify.env`. It fills the VM IP and SSH key path. Terraform stays live through final grading to avoid the official 3-point drift check being skipped. The runner explicitly rejects skipped tests and only declares 100/100 after the untouched grader awards 100 points across 38 passed tests. To regrade without recreating the labs, run `./scripts/run-labs.sh grade`. To run the original grading command directly:

```bash
./verify.sh -c verify.local.env --suite all --allow-destructive --strict --json report.json --junit junit.xml -v
```

## What runs in each step

| Lab | Configuration | Actual operations when run locally |
|---|---|---|
| 1 | Dockerfiles, docker-compose.yml, frontend/nginx.conf | Build; start app; readiness/health; Nginx test/reload; original verifier |
| 2 | vm/docker-compose.yml, scripts/deploy-vm.sh | Start registry; publish v1; launch dedicated Multipass VM; install Docker; configure registry, SSH and UFW; pull and start app; verify HTTP and isolated ports |
| 3 | terraform/main.tf | Init, fmt, validate, plan, apply, state, no-drift test, label diff, reapply, live-state verification; optional post-grading destroy with genuine log |
| 4 | k8s/taskflow.yaml | Dedicated Minikube profile; load images; create secret; deploy; check Pod/Service health, run verifier's Pod deletion and port-forward test |
| 5 | helm/ssed-makeup | Build/push/load v2, install v1, upgrade to v2 (intentional disabled Add Task button), rollback, inspect revision numbers and uninstall. Verifier repeats in temporary namespace. |
| 6 | monitoring/compose.yml, Prometheus/alerts and Grafana provisioning | Start exporters and dashboards; validate rules; generate traffic; intentionally stop backend; verify firing alert; restart backend; run normal monitoring checks |

## Endpoints and intentional design choices
- Nginx / TaskFlow UI: http://127.0.0.1:80 ; health: /health.
- Host registry: localhost:5000. Registry is intentionally unauthenticated and HTTP for this local lab; it listens on host interfaces so the private VM can reach it. Use a trusted isolated network and remove it after the lab. Docker normally treats loopback registries as insecure automatically; if your daemon requires it, explicitly merge the manual's insecure-registry settings in its daemon.json and restart Docker before lab2. The runner updates **only the dedicated VM's** daemon settings, not the host daemon file.
- VM endpoint: http://VM_IP (runner discovers IP). If automatic host interface detection is unsuitable, set `VM_REGISTRY_HOST=<reachable-private-host-IP>` before running Lab 2. VM name defaults to `ssed-taskflow-lab` (dedicated to this lab).
- Terraform web: http://127.0.0.1:8082 from Lab 3 through final grading, while Compose remains on port 80. Terraform destroys its own named resources only.
- Kubernetes: Minikube profile `ssed-lab`, default namespace. Frontend NodePort 30080; access locally with `kubectl port-forward svc/ssed-frontend-svc 8081:80`. A second backend Service named `backend` matches the Nginx container's DNS name. PostgreSQL and Redis are internal only. To deploy manifests manually, create secret `taskflow-secrets` with keys `db-password` and `jwt-secret` first using strong alphanumeric values. One chart release per namespace; chart creates its own random credentials.
- Grafana: **http://127.0.0.1:3002** (admin/admin for isolated lab), dashboard TaskFlow Observability. Port 3002 is deliberate: the original Lab 1 verifier requires host port 3000 to be closed, so using the manual's Grafana port 3000 would conflict with the full end-to-end suite. `verify.env` has been updated.
- Prometheus: http://127.0.0.1:9090; targets /targets; alerts /alerts. Node exporter 9100; cAdvisor 8085. Monitoring uses host mounts and cAdvisor privilege on the dedicated Linux host. Grafana credentials are lab defaults; change them for any non-local deployment and update verification accordingly.
- The VM, cluster, Compose stack, Terraform infrastructure and monitoring remain live after grading for checks. Helm demo resources are uninstalled. Once the genuine 100/100 report has been saved, run `terraform -chdir=terraform destroy` (and save the destroy log), or set `TEARDOWN_TERRAFORM_AFTER_GRADING=1` when invoking the runner to automate Terraform teardown after full marks. Lab manual allows leaving Terraform resources active for grading. Lab 6 stops only the lab backend as an incident simulation and restores it. Do not run on a production host/context. Each Helm namespace has its own lab data; uninstall deletes its PVC. Do not store important data there.

## Genuine evidence and screenshots
The `evidence/` directory contains the actual output from the available toolchain, not fabricated runtime evidence. On the lab host, `evidence/live/` receives real logs and JSON/JUnit reports. To request desktop screenshots during each step, use a visible terminal and optionally:

```bash
CAPTURE_SCREENSHOTS=1 ./scripts/run-labs.sh all
```

This invokes gnome-screenshot only when available and a real display exists; screenshots capture the actual desktop, so open the relevant endpoint before the corresponding capture if you want the UI. For monitoring capture the Grafana dashboard and Prometheus alerts while the backend is down; for Helm capture revision history and the actual v1/v2 UI. Take screenshots manually if you use a headless machine and access services from another computer. Do not submit a source preview as deployed evidence.

## Written answers
See `LAB_ANSWERS.md`.
