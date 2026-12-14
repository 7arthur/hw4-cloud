#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
jump=$(terraform output -raw jump)
alb=$(terraform output -raw alb)
key=${1:-$HOME/.ssh/hw4}
test -f "$key"
mkdir -p evidence
cfg=$(mktemp)
cat > "$cfg" <<CFG
Host jump
 HostName $jump
Host web1
 HostName 10.42.1.11
 ProxyJump jump
Host web2
 HostName 10.42.2.12
 ProxyJump jump
Host *
 User student
 IdentityFile "$key"
 IdentitiesOnly yes
 StrictHostKeyChecking accept-new
 UserKnownHostsFile "$PWD/.known_hosts"
 ConnectTimeout 8
 BatchMode yes
CFG
run() { ssh -F "$cfg" "$@"; }
cleanup() {
 if [[ ${restore:-0} == 1 ]]; then
 run web1 sudo systemctl start demo || echo "Восстановите demo на web1 вручную!" >&2
 fi
 rm -f "$cfg"
}
trap cleanup EXIT
query() { curl --noproxy '*' -fsS --max-time 5 "http://$alb/"; }
both() {
 local a=0 b=0 reply i
 for i in {1..60}; do
   reply=$(query || true)
   echo "$i $reply"
   case "$reply" in
     "Hello from hw4-web1") a=1 ;;
     "Hello from hw4-web2") b=1 ;;
   esac
   if ((a && b)); then return 0; fi
   sleep 1
 done
 return 1
}
{
 trap cleanup EXIT
 date -u
 echo "ALB $alb, jump $jump"
 terraform output -json addresses
 echo
 for host in jump web1 web2; do
   echo "SSH $host: hostname && ip -brief address"
   run "$host" 'hostname && ip -brief address'
 done
 echo "1. GET http://$alb/"
 both
 echo "2. Остановка demo на web1"
 restore=1
 run web1 'sudo systemctl stop demo && systemctl show demo -p ActiveState | grep -x ActiveState=inactive'
 sleep 35
 for i in {1..12}; do
   reply=$(query)
   echo "$i $reply"
   [[ "$reply" == "Hello from hw4-web2" ]]
   sleep 1
 done
 run web1 sudo systemctl start demo
 restore=0
 echo "Восстановление"
 both
 echo "3. Прямой доступ с jump при работающих сервисах"
 run jump 'python3 -' <<'PY'
import socket
for ip in ("10.42.1.11", "10.42.2.12"):
    with socket.create_connection((ip,22),4):
        print(ip,22,"SSH OK")
    try:
        socket.create_connection((ip,8080),4)
    except socket.timeout:
        print(ip,8080,"timeout")
    else:
        raise SystemExit("ERROR: direct access allowed")
PY
 date -u
 echo "Проверки пройдены"
} 2>&1 | tee "evidence/check-$(date +%Y%m%d-%H%M%S).txt"
