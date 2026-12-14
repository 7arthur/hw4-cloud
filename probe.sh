#!/bin/bash
set -eu
sleep 15
exec >/dev/console 2>&1
echo
trap 'echo "HW4_ERROR line $LINENO"' ERR
cd /root
ssh-keygen -q -t ed25519 -N '' -f /root/hw4
echo "HW4_PUBLIC $(cat hw4.pub)"
one=10.42.1.11
two=10.42.2.12
remote() { ssh -o UserKnownHostsFile=/root/probe_hosts -i /root/hw4 -o StrictHostKeyChecking=accept-new -o BatchMode=yes -o ConnectTimeout=4 student@"$1" "${@:2}"; }
sleep 45
for i in {1..90}; do
 echo "Waiting for SSH $i"
 # Until both new hosts accept this key, forget any keys of their predecessors.
 rm -f /root/probe_hosts
 if remote "$one" true && remote "$two" true; then break; fi
 sleep 4
done
echo HW4_BEGIN
date -u
hostname
ip -brief address
for ip in "$one" "$two"; do
 echo "ssh student@$ip 'hostname && ip -brief address && systemctl is-active demo'"
 remote "$ip" 'hostname && ip -brief address && systemctl is-active demo'
done
get() { python3 -c 'import urllib.request,sys; print(urllib.request.urlopen("http://"+sys.argv[1]+"/",timeout=4).read().decode().strip())' "$alb"; }
both() {
 local a=0 b=0 response
 for i in {1..60}; do
 response=$(get || true)
 echo "$i GET http://$alb/ $response"
 case "$response" in
 "Hello from hw4-web1") a=1 ;;
 "Hello from hw4-web2") b=1 ;;
 esac
 if ((a && b)); then return 0; fi
 sleep 3
 done
 return 1
}
alb="$1"
both
date -u
echo "ssh student@$one sudo systemctl stop demo"
trap 'remote "$one" sudo systemctl start demo' EXIT
remote "$one" 'sudo systemctl stop demo && systemctl show demo -p ActiveState | grep -x ActiveState=inactive'
sleep 45
date -u
for i in {1..12}; do
 response=$(get)
 echo "$i GET http://$alb/ $response"
 [[ "$response" == "Hello from hw4-web2" ]]
 sleep 1
done
echo "ssh student@$one sudo systemctl start demo"
remote "$one" sudo systemctl start demo
trap - EXIT
sleep 15
both
python3 - <<'PY'
import socket
for ip in ("10.42.1.11","10.42.2.12"):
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
echo HW4_END
