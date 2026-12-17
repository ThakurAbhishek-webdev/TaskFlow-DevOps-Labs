#!/usr/bin/env bash
# Linux localhost automation. Run inside a dedicated lab host/cluster.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
mkdir -p evidence/live
mode=${1:-all}
case "$mode" in all|grade|lab1|lab2|lab3|lab4|lab5|lab6) ;; *) echo "Usage: $0 [all|grade|lab1|lab2|lab3|lab4|lab5|lab6]"; exit 2;; esac
log="evidence/live/$(date +%Y%m%d-%H%M%S)-$mode.log"
exec > >(tee "$log") 2>&1
trap 'echo "FAILED: line $LINENO (see $log)" >&2' ERR
need() { for cmd in "$@"; do command -v "$cmd" >/dev/null || { echo "Missing prerequisite: $cmd"; exit 2; }; done; }
need docker curl jq openssl
docker info >/dev/null
docker compose version
if [[ "$mode" == all ]]; then
  need multipass ssh ssh-keygen ip terraform minikube kubectl helm
elif [[ "$mode" == grade ]]; then
  need ssh terraform kubectl helm
fi
if [[ ! -f .env ]]; then
  pass=$(openssl rand -hex 24)
  jwt=$(openssl rand -hex 32)
  sed -e "s/change_this_db_password/$pass/g" -e "s/replace_with_a_long_random_secret/$jwt/g" .env.example > .env
  unset pass jwt
fi
[[ -f verify.local.env ]] || cp verify.env verify.local.env
profile=${MINIKUBE_PROFILE:-ssed-lab}
registry=localhost:5000
frontend="$registry/ssed-frontend"
backend="$registry/ssed-backend"
extra=()
if [[ -n ${TASKFLOW_MOUNTS:-} ]]; then extra=(-f "$TASKFLOW_MOUNTS"); fi
compose() { docker compose -f docker-compose.yml "${extra[@]}" "$@"; }
monitor() { docker compose -f docker-compose.yml -f "${TASKFLOW_MONITOR:-monitoring/compose.yml}" "${extra[@]}" "$@"; }
verify() {
  ./verify.sh -c verify.local.env --suite "$1" --strict --allow-destructive --json "evidence/live/$1-report.json" --junit "evidence/live/$1-junit.xml" -v
  # The stock verifier exits zero even when tests are skipped. The runner must
  # not treat a partially verified suite as a complete pass.
  jq -e '.summary | .failed == 0 and .skipped == 0 and .points_earned == .points_possible' "evidence/live/$1-report.json" >/dev/null || {
    echo "Incomplete score for $1; inspect the genuine report. Skips do not count as success."
    return 1
  }
}
grade_all() {
  # Grading must use live resources; do not rewrite the examiner's verifier.
  kubectl config use-context "$profile"
  verify all
  jq -e '.summary | .passed == 38 and .failed == 0 and .skipped == 0 and .points_earned == 100 and .points_possible == 100' evidence/live/all-report.json >/dev/null
  echo "Confirmed by the original verifier: 38/38 tests passed, 100/100."
}
terraform_teardown() {
  terraform -chdir=terraform destroy -auto-approve -input=false -no-color | tee terraform/destroy.log
  printf '\nTF_EXPECT_DESTROYED=true\n' >> verify.local.env
  echo "Terraform teardown completed after grading. The saved all-report.json remains the pre-teardown result."
}
wait_url() {
  local url=$1
  for ((i=0; i<90; i++)); do
    curl -fsS --max-time 3 "$url" >/dev/null && return 0
    sleep 2
  done
  return 1
}
screenshot() {
  if [[ -n ${TASKFLOW_CAPTURE:-} ]]; then
    "$TASKFLOW_CAPTURE" "$1" || echo "Screenshot unavailable for $1"
    return
  fi
  # Screenshots are optional, only when a real graphical desktop is available.
  if [[ ${CAPTURE_SCREENSHOTS:-0} == 1 && -n ${DISPLAY:-} ]] && command -v gnome-screenshot >/dev/null; then
    gnome-screenshot -f "$PWD/evidence/live/$1.png" || echo "Screenshot unavailable for $1"
  fi
}
lab1() {
  echo "=== LAB 1 | Docker Compose ==="
  compose config --quiet
  compose up -d --build --wait --wait-timeout 180
  compose ps
  compose exec -T frontend nginx -t
  compose exec -T frontend nginx -s reload
  wait_url http://127.0.0.1/health
  curl -fsS http://127.0.0.1/health | jq .
  verify lab1
  screenshot lab1
}
lab2() {
  echo "=== LAB 2 | Registry and VM ==="
  need multipass ssh ssh-keygen ip
  if ! docker container inspect local-registry >/dev/null 2>&1; then
    docker run -d -p 5000:5000 --restart unless-stopped --name local-registry registry:2
  else
    docker start local-registry >/dev/null
  fi
  wait_url http://127.0.0.1:5000/v2/
  docker build -t "$frontend:1.0.0" --build-arg VITE_APP_VERSION=1.0.0 frontend
  docker build -t "$backend:1.0.0" backend
  docker push "$frontend:1.0.0"
  docker push "$backend:1.0.0"
  curl -fsS http://127.0.0.1:5000/v2/_catalog | jq .
  scripts/deploy-vm.sh
  verify lab2
  screenshot lab2
}
lab3() {
  echo "=== LAB 3 | Terraform ==="
  need terraform
  if [[ ! -f terraform/local.auto.tfvars ]]; then
    printf 'db_password = "%s"\njwt_secret = "%s"\n' "$(openssl rand -hex 24)" "$(openssl rand -hex 32)" > terraform/local.auto.tfvars
  fi
  terraform -chdir=terraform fmt -recursive
  terraform -chdir=terraform init -input=false
  terraform -chdir=terraform validate
  # Save selected labels in auto-loaded variables so the grader's unmodified
  # terraform plan (without -var) sees zero drift.
  printf 'environment_label = "lab3"\n' > terraform/label.auto.tfvars
  terraform -chdir=terraform plan -input=false -out=initial.tfplan
  terraform -chdir=terraform show -no-color initial.tfplan
  terraform -chdir=terraform apply -input=false initial.tfplan
  terraform -chdir=terraform output
  terraform -chdir=terraform state list
  wait_url http://127.0.0.1:8082/health
  terraform -chdir=terraform plan -detailed-exitcode -input=false
  cp verify.local.env evidence/live/terraform-before-destroy.env
  printf '\nTF_EXPECT_DESTROYED=false\n' >> evidence/live/terraform-before-destroy.env
  ./verify.sh -c evidence/live/terraform-before-destroy.env --suite lab3 --strict -v --json evidence/live/lab3-before-destroy-report.json
  # Demonstrate a label update, followed by no-drift planning with the updated value.
  printf 'environment_label = "lab3-updated"\n' > terraform/label.auto.tfvars
  terraform -chdir=terraform plan -input=false -out=updated.tfplan
  terraform -chdir=terraform show -no-color updated.tfplan
  terraform -chdir=terraform apply -input=false updated.tfplan
  terraform -chdir=terraform plan -detailed-exitcode -input=false
  screenshot lab3
  printf '\nTF_EXPECT_DESTROYED=false\n' >> verify.local.env
  verify lab3
  # Leave resources live until the full-score test is complete.
  if [[ "$mode" == lab3 && "${TEARDOWN_TERRAFORM_AFTER_GRADING:-0}" == 1 ]]; then
    terraform_teardown
  fi
}
load_image() {
  if [[ ${TASKFLOW_STREAM_IMAGES:-0} == 1 ]]; then
    # Windows archive paths containing drive letters fail in Minikube 1.36.
    docker save "$1" | docker exec -i "$profile" docker load
  else
    minikube -p "$profile" image load "$1"
  fi
}
lab4() {
  echo "=== LAB 4 | Kubernetes ==="
  need minikube kubectl
  minikube status -p "$profile" >/dev/null 2>&1 || minikube start -p "$profile" --driver=docker --cpus="${MINIKUBE_CPUS:-4}" --memory="${MINIKUBE_MEMORY_MB:-4096}"
  kubectl config use-context "$profile"
  for image in "$frontend:1.0.0" "$backend:1.0.0" postgres:16-alpine redis:7-alpine; do
    docker image inspect "$image" >/dev/null 2>&1 || docker pull "$image"
    load_image "$image"
  done
  if ! kubectl get secret taskflow-secrets -n default >/dev/null 2>&1; then
    kubectl create secret generic taskflow-secrets -n default --from-literal=db-password="$(openssl rand -hex 24)" --from-literal=jwt-secret="$(openssl rand -hex 32)"
  fi
  kubectl apply -n default -f k8s
  for dep in ssed-postgres ssed-redis ssed-backend ssed-frontend; do
    kubectl rollout status -n default "deployment/$dep" --timeout=300s
  done
  kubectl get pods,svc -n default -o wide
  verify lab4 # Includes Pod deletion, recovery and live Service port-forward.
  kubectl get pods -n default -l app=ssed-frontend
  screenshot lab4
}
lab5() {
  echo "=== LAB 5 | Helm lifecycle ==="
  need helm kubectl minikube
  kubectl config use-context "$profile"
  helm lint --strict helm/ssed-makeup
  docker build -t "$frontend:2.0.0" --build-arg VITE_APP_VERSION=2.0.0 frontend
  docker push "$frontend:2.0.0"
  load_image "$frontend:2.0.0"
  ns=ssed-release-demo
  if helm status ssed-release -n "$ns" >/dev/null 2>&1; then
    echo "Release already exists in $ns; clean it up intentionally before running Lab 5."; return 1
  fi
  helm install ssed-release helm/ssed-makeup -n "$ns" --create-namespace --wait --timeout 5m --set image.tag=1.0.0
  helm history ssed-release -n "$ns"
  kubectl get deployments -n "$ns" -o wide
  screenshot lab5-rev1
  helm upgrade ssed-release helm/ssed-makeup -n "$ns" --wait --timeout 5m --set image.tag=2.0.0
  helm history ssed-release -n "$ns"
  kubectl exec -n "$ns" deployment/ssed-frontend -- sh -c 'grep -l "Lab 5 simulated regression" /usr/share/nginx/html/assets/*.js'
  screenshot lab5-rev2
  helm rollback ssed-release 1 -n "$ns" --wait --timeout 5m
  helm history ssed-release -n "$ns"
  kubectl get deployments -n "$ns" -o wide
  # Check actual deployed frontend version; rollback should restore 1.0.0.
  kubectl get deploy ssed-frontend -n "$ns" -o jsonpath='{.spec.template.spec.containers[0].image}' | grep -F ':1.0.0'
  screenshot lab5-rev3
  helm uninstall ssed-release -n "$ns" --wait --timeout 5m
  kubectl get deployments,pods,services -n "$ns"
  verify lab5 # Original verifier repeats the lifecycle in a separate sandbox.
}
lab6() {
  echo "=== LAB 6 | Monitoring ==="
  monitor up -d prometheus grafana node-exporter cadvisor
  wait_url http://127.0.0.1:9090/-/ready
  wait_url http://127.0.0.1:3002/api/health
  monitor exec -T prometheus promtool check rules /etc/prometheus/alerts.yml
  for ((i=0;i<90;i++)); do
    curl -fsS http://127.0.0.1/health >/dev/null
    sleep 0.3
  done
  sleep 20
  curl -fsS http://127.0.0.1:9090/api/v1/targets | jq '.data.activeTargets[] | {job:.labels.job,health}'
  curl -fsS http://127.0.0.1:9090/api/v1/targets | jq -e 'all(.data.activeTargets[]; .health=="up")'
  curl -fsS --data-urlencode 'query=up' http://127.0.0.1:9090/api/v1/query | jq .
  screenshot lab6-healthy
  # Always restore the backend even if incident verification fails.
  (
    trap 'compose start backend' EXIT
    compose stop backend
    for ((i=0;i<30;i++)); do
      if curl -fsS http://127.0.0.1:9090/api/v1/alerts | jq -e 'any(.data.alerts[]; .labels.alertname=="TaskFlowBackendDown" and .state=="firing")' >/dev/null; then break; fi
      sleep 5
    done
    curl -fsS http://127.0.0.1:9090/api/v1/alerts | tee evidence/live/incident-alerts.json | jq -e 'any(.data.alerts[]; .labels.alertname=="TaskFlowBackendDown" and .state=="firing")'
    screenshot lab6-incident
    cp verify.local.env evidence/live/incident.env
    printf '\nREQUIRE_FIRING_ALERT=true\n' >> evidence/live/incident.env
    ./verify.sh -c evidence/live/incident.env --suite lab6 --strict -v --json evidence/live/lab6-incident-report.json
  )
  wait_url http://127.0.0.1/health
  sleep 10
  verify lab6
}
if [[ "$mode" == all ]]; then
  for lab in lab1 lab2 lab3 lab4 lab5 lab6; do "$lab"; done
  grade_all
  if [[ "${TEARDOWN_TERRAFORM_AFTER_GRADING:-0}" == 1 ]]; then
    terraform_teardown
  fi
elif [[ "$mode" == grade ]]; then
  grade_all
  if [[ "${TEARDOWN_TERRAFORM_AFTER_GRADING:-0}" == 1 ]]; then
    terraform_teardown
  fi
else
  "$mode"
fi
echo "Finished $mode. Evidence and reports: evidence/live/"
