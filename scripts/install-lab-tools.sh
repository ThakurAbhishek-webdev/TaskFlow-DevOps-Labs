#!/usr/bin/env bash
# Installs only missing Linux tooling, using versioned official release artifacts.
# Multipass belongs on the actual VM-capable host; Docker Desktop WSL integration
# must be enabled separately before running the deployment workflow.
set -euo pipefail
if [[ $(id -u) == 0 ]]; then
  root=()
else
  root=(sudo)
fi
case "$(uname -m)" in
  x86_64) arch=amd64;;
  aarch64|arm64) arch=arm64;;
  *) echo "Unsupported CPU architecture"; exit 2;;
esac
"${root[@]}" apt-get update
"${root[@]}" apt-get install -y ca-certificates curl git jq unzip openssh-client openssl iproute2 conntrack
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
download() { curl -fSsL --retry 3 --proto '=https' "$1" -o "$2"; }
check() { printf '%s  %s\n' "$1" "$2" | sha256sum -c -; }
if ! command -v terraform >/dev/null; then
  tf=1.9.8; file="terraform_${tf}_linux_${arch}.zip"
  download "https://releases.hashicorp.com/terraform/$tf/$file" "$file"
  download "https://releases.hashicorp.com/terraform/$tf/terraform_${tf}_SHA256SUMS" terraform.sha
  grep -F "  $file" terraform.sha | sha256sum -c -
  unzip -o "$file" terraform
  "${root[@]}" install -m 0755 terraform /usr/local/bin/terraform
fi
if ! command -v kubectl >/dev/null; then
  kube=v1.33.1
  download "https://dl.k8s.io/release/$kube/bin/linux/$arch/kubectl" kubectl
  download "https://dl.k8s.io/release/$kube/bin/linux/$arch/kubectl.sha256" kubectl.sha
  check "$(awk '{print $1}' kubectl.sha)" kubectl
  "${root[@]}" install -m 0755 kubectl /usr/local/bin/kubectl
fi
if ! command -v minikube >/dev/null; then
  mini=v1.36.0
  base="https://storage.googleapis.com/minikube/releases/$mini/minikube-linux-$arch"
  download "$base" minikube
  download "$base.sha256" minikube.sha
  check "$(awk '{print $1}' minikube.sha)" minikube
  "${root[@]}" install -m 0755 minikube /usr/local/bin/minikube
fi
if ! command -v helm >/dev/null; then
  hv=v3.17.4; file="helm-$hv-linux-$arch.tar.gz"
  download "https://get.helm.sh/$file" "$file"
  download "https://get.helm.sh/$file.sha256sum" helm.sha
  check "$(awk '{print $1}' helm.sha)" "$file"
  tar xzf "$file"
  "${root[@]}" install -m 0755 "linux-$arch/helm" /usr/local/bin/helm
fi
printf '\nInstalled Linux CLI versions:\n'
terraform version | head -1
kubectl version --client
minikube version
helm version --short
