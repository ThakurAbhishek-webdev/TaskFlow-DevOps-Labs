#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
vm=${VM_NAME:-ssed-taskflow-lab}
key="$PWD/evidence/live/vm_ed25519"
mkdir -p evidence/live
if ! multipass info "$vm" >/dev/null 2>&1; then
  multipass launch 24.04 --name "$vm" --cpus 2 --memory 2G --disk 12G
else
  multipass start "$vm"
fi
multipass exec "$vm" -- cloud-init status --wait
multipass exec "$vm" -- sudo apt-get update
multipass exec "$vm" -- sudo apt-get install -y docker.io docker-compose-v2 ufw openssh-server
multipass exec "$vm" -- sudo usermod -aG docker ubuntu
multipass exec "$vm" -- sudo systemctl enable --now docker ssh
if [[ ! -f "$key" ]]; then
  ssh-keygen -q -t ed25519 -N '' -f "$key"
fi
multipass transfer "$key.pub" "$vm:/home/ubuntu/ssed-lab.pub"
multipass exec "$vm" -- sh -c 'umask 077; mkdir -p ~/.ssh; touch ~/.ssh/authorized_keys; grep -qxF "$(cat ~/ssed-lab.pub)" ~/.ssh/authorized_keys || cat ~/ssed-lab.pub >> ~/.ssh/authorized_keys; rm ~/ssed-lab.pub'
vm_ip=$(multipass info "$vm" --format json | jq -er --arg vm "$vm" '.info[$vm].ipv4[0]')
host_ip=${VM_REGISTRY_HOST:-}
if [[ -z "$host_ip" ]]; then
  host_ip=$(ip route get "$vm_ip" | awk '{for(i=1;i<=NF;i++) if($i=="src"){print $(i+1);exit}}')
fi
[[ -n "$host_ip" ]] || { echo "Set VM_REGISTRY_HOST to your host IP reachable from the VM."; exit 1; }
registry="$host_ip:5000"
# Merge rather than overwrite existing Docker daemon settings on this dedicated VM.
multipass exec "$vm" -- sudo python3 -c 'import json, pathlib, sys; p=pathlib.Path("/etc/docker/daemon.json"); d=json.loads(p.read_text()) if p.exists() else {}; d["insecure-registries"]=sorted(set(d.get("insecure-registries",[])+[sys.argv[1]])); p.parent.mkdir(exist_ok=True); p.write_text(json.dumps(d,indent=2)+"\n")' "$registry"
multipass exec "$vm" -- sudo systemctl restart docker
multipass exec "$vm" -- sudo ufw default deny incoming
multipass exec "$vm" -- sudo ufw default allow outgoing
multipass exec "$vm" -- sudo ufw allow OpenSSH
multipass exec "$vm" -- sudo ufw allow 80/tcp
multipass exec "$vm" -- sudo ufw --force enable
multipass exec "$vm" -- sudo ufw status verbose
multipass exec "$vm" -- mkdir -p /home/ubuntu/taskflow/backend/db
multipass transfer vm/docker-compose.yml "$vm:/home/ubuntu/taskflow/docker-compose.yml"
multipass transfer backend/db/init.sql "$vm:/home/ubuntu/taskflow/backend/db/init.sql"
multipass transfer .env "$vm:/home/ubuntu/taskflow/.env"
multipass exec "$vm" -- chmod 600 /home/ubuntu/taskflow/.env
multipass exec "$vm" -- bash -c 'cd ~/taskflow; printf "\nVM_REGISTRY=%s\n" "$1" >> .env; sudo docker compose pull; sudo docker compose up -d --wait --wait-timeout 180; sudo docker compose ps' _ "$registry"
curl -fsS --retry 12 --retry-delay 2 "http://$vm_ip/health"
ssh -i "$key" -o BatchMode=yes -o StrictHostKeyChecking=accept-new "ubuntu@$vm_ip" docker ps
{
  printf '\nVM_PUBLIC_IP=%q\n' "$vm_ip"
  printf 'VM_SSH_USER=ubuntu\nVM_SSH_KEY=%q\n' "$key"
} >> verify.local.env
