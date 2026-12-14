#!/usr/bin/env bash
# Run once after a successful initial apply in a dedicated hw4 directory.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p evidence
export TF_VAR_probe_alb=$(terraform output -raw alb)
test -n "$TF_VAR_probe_alb"
terraform plan -replace='yandex_compute_instance.vm["jump"]' -out=jump.plan
terraform apply jump.plan
export TF_VAR_probe_ip=$(terraform output -raw jump)
test -n "$TF_VAR_probe_ip"
for i in {1..35}; do
  key=$(yc compute instance get-serial-port-output hw4-jump | sed -n 's/^.*HW4_PUBLIC \(ssh-ed25519 [^ ]*\).*/\1/p')
  [[ -n "$key" ]] && break
  sleep 3
done
test -n "$key"
export TF_VAR_probe_key="$key"
terraform plan -replace='yandex_compute_instance.vm["web1"]' -replace='yandex_compute_instance.vm["web2"]' -out=web.plan
terraform apply web.plan
for i in {1..150}; do
  yc compute instance get-serial-port-output hw4-jump | tr -d '\r' | sed -n '/HW4_BEGIN/,$p' > evidence/repeat.txt
  bash health.sh >> evidence/repeat-health.txt
  if grep -q HW4_END evidence/repeat.txt; then
    cat evidence/repeat.txt
    exit 0
  fi
  sleep 5
done
echo "Нет подтверждения HW4_END. Проверьте журнал и удалите стенд." >&2
exit 1
