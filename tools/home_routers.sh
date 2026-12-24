#!/bin/bash
# Plays a match between two homes, each behind its own router, with a small
# internet in between. All of it is on this machine (needs root, iproute2, iptables and ethtool).
# usage: home_routers.sh GODOT MEETING_FOLDER KIND [DELAY_MS]
#   MEETING_FOLDER  a copy of meeting/ in which wrangler is installed
#   KIND  normal   both routers keep the port: should connect directly
#         strict   both change it for every address: should be relayed
#         mixed    only the guest's is strict
#         home     both players are in the same home
#   DELAY_MS  each way, 20 if left out
cd "$(dirname "$0")/.."
G=$1; MEETING=$2; KIND=$3; DELAY=${4:-20}
N=sc$$; L=$(mktemp -d)
in_() { local where=$1; shift; ip netns exec $N$where "$@"; }
clean() { exec 2> /dev/null; for n in net ra rb a b; do ip netns pids $N$n 2>/dev/null | xargs -r kill -9; ip netns del $N$n 2>/dev/null; done; }
trap clean EXIT
for n in net ra rb a b; do ip netns add $N$n; in_ $n ip link set lo up; done
in_ net ip link add wan type bridge; in_ net ip link set wan up
in_ net ip addr add 203.0.113.1/24 dev wan; in_ net ip addr add 203.0.113.2/24 dev wan
home() { # router, computer, public address, home network
	ip -n $N$1 link add wan type veth peer name $1 netns ${N}net
	in_ net ip link add $1in type veth peer name $1out
	in_ net ip link set $1 up; in_ net ip link set $1in up; in_ net ip link set $1out master wan up
	in_ net python3 tools/slow_line.py $1 $1in $DELAY 3 0.5 &
	in_ $1 ip addr add $3/24 dev wan; in_ $1 ip link set wan up
	ip -n $N$1 link add lan type veth peer name eth netns $N$2
	in_ $1 ip addr add $4.1/24 dev lan; in_ $1 ip link set lan up
	in_ $2 ip addr add $4.2/24 dev eth; in_ $2 ip link set eth up; in_ $2 ip route add default via $4.1
	in_ $1 sysctl -qw net.ipv4.ip_forward=1
	in_ $1 iptables -A INPUT -i wan -j DROP
	in_ $1 iptables -A FORWARD -i wan -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
	in_ $1 iptables -A FORWARD -i wan -j DROP
	# The slow line needs whole packets with their sums filled in
	in_ $1 ethtool -K wan tx off gso off tso off gro off > /dev/null; in_ $2 ethtool -K eth tx off gso off tso off gro off > /dev/null
	local kind=""
	[[ $KIND = strict || $KIND = mixed && $1 = rb ]] && kind="--random-fully"
	in_ $1 iptables -t nat -A POSTROUTING -o wan -j MASQUERADE $kind
}
home ra a 203.0.113.10 192.168.1
home rb b 203.0.113.20 192.168.2
in_ net ethtool -K wan tx off gso off tso off > /dev/null
in_ net python3 tools/stun_server.py 203.0.113.1 3478 & in_ net python3 tools/stun_server.py 203.0.113.2 3478 &
(cd $MEETING; env -u HTTPS_PROXY -u HTTP_PROXY -u https_proxy -u http_proxy ip netns exec ${N}net npx wrangler dev --ip 203.0.113.1 --port 8787 > $L/meeting.log 2>&1) &
for i in {1..40}; do in_ net curl -s --noproxy '*' -m 1 http://203.0.113.1:8787/ > /dev/null && break; sleep 0.5; done
GUEST=b; [[ $KIND = home ]] && { GUEST=a; }
export CODE_FILE=$L/code SPACE_COMMANDER_MEETING=ws://203.0.113.1:8787 SPACE_COMMANDER_STUN=203.0.113.1:3478,203.0.113.2:3478
in_ a timeout 110 $G --headless --path . -s tests/play_net.gd -- host Ana 1 empty 2 > $L/ana.log 2>&1 & A=$!
in_ $GUEST timeout 110 $G --headless --path . -s tests/play_net.gd -- join Ben 0 > $L/ben.log 2>&1 & B=$!
wait $A $B
echo "== $KIND, $DELAY ms each way"
grep -hE 'JOINED|FIGHT|RESULT|BACK|SCRIPT|ERROR|at:.*gd' $L/ana.log $L/ben.log
