#!/bin/bash

# Network config

LOG=config_rede.log

log() {
	echo "$(date '+%d/%m/%Y %H:%M:%S') $1" | tee -a $LOG
}

# If config fails script ends

verify() {
	if [ $? -eq 0 ]; then
		log "[OK] $1"
	else
		log "[ERROR] $1"
		exit 1
	fi
}


# Gives a warning if something is wrong but continues script

test() {
	if [ $? -eq 0 ]; then
		log "[OK] $1"
	else
		log "[FAIL] $1"
	fi
}

# Asks for IP until it's valid (format numb and masc 255)

ask_ip() {
	while true; do
		read -p "$1" RESP
		if [[ $RESP =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]]; then
			IFS=. read -r a b c d <<< "$RESP"
			if [ $a -le 255 ] && [ $b -le 255 ] && [ $c -le 255 ] && [ $d -le 255 ]; then
				return
			fi
		fi
		echo "Invalid IP, try again"
	done
}

# Runs the script in sudo

if [ "$EUID" -ne 0 ]; then
	echo "Running the script in sudo"
	exit 1
fi

log "=== Start ==="

# choose interface (asks until it exists)

echo "Available interfaces: "
ip -br link
while true; do
	read -p "Interface to configure: " IFACE
	if [ "$IFACE" = "lo" ]; then
		echo "Interface lo should not be configured."
	elif ip link show $IFACE &> /dev/null; then
		break
	else
		echo "Interface $IFACE does not exist"
	fi
done

ask_ip "IP address: "; IP=$RESP

while true; do

	read -p "Prefix (1 a 32): " PREFIX
	if [[ $PREFIX =~ ^[0-9]+$ ]] && [ $PREFIX -ge 1 ] && [ $PREFIX -le 32 ]; then
		break
	fi
	echo "Invalid prefix"
done

ask_ip "Gateway: "; GW=$RESP
ask_ip "Primary DNS: "; DNS1=$RESP
ask_ip "Secundary DNS: "; DNS2=$RESP

#IP cannot be the same as the gateway

if [ "$IP" = "$GW" ]; then
	log "[ERROR] IP cannot be equal to the gateway"
	exit 1
fi

# apply the config

ip link set $IFACE up
verify "Interface $IFACE active"


ip addr flush dev $IFACE
ip addr add $IP/$PREFIX dev $IFACE
verify "IP $IP/$PREFIX assigned "

ip route replace default via $GW dev $IFACE
verify "Gateway $GW assigned"

resolvectl dns $IFACE $DNS1 $DNS2
verify "DNS $DNS1 e $DNS2 assigned"

# tests

echo "--- Test ---"

ip link show $IFACE | grep -q "UP"
test "Interface is active"

ip addr show $IFACE | grep -q "$IP/$PREFIX"
test "IP confirmed on interface"

ping -c 2 -W 2 $GW &> /dev/null
test "Gateway ping"

ping -c 2 -W 2 8.8.8.8 &> /dev/null
test "Ping 8.8.8.8"

getent hosts google.com &> /dev/null
test "Resolve name (google.com)"

# resume

echo "--- Resume ---"
echo "Interface: $IFACE"
echo "IP: $IP/$PREFIX"
echo "Gateway: $GW"
echo "DNS: $DNS1 $DNS2"
log "=== END ==="


