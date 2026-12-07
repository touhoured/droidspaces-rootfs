FROM ghcr.io/touhoured/alpine-merged:3.25 AS customizer

RUN apk add --no-cache openrc iptables-legacy dhcpcd

RUN <<EOF_RUN
set -e
grep -q '^aid_inet:' /etc/group    || echo 'aid_inet:x:3003:'    >> /etc/group
grep -q '^aid_net_raw:' /etc/group || echo 'aid_net_raw:x:3004:' >> /etc/group
grep -q '^aid_net_admin:' /etc/group || echo 'aid_net_admin:x:3005:' >> /etc/group

for group in aid_inet aid_net_raw input tty; do
    addgroup root "$group"
done

ln -sf /usr/sbin/iptables-legacy /usr/sbin/iptables && \
ln -sf /usr/sbin/ip6tables-legacy /usr/sbin/ip6tables && \
ln -sf /usr/sbin/arptables-legacy /usr/sbin/arptables && \
ln -sf /usr/sbin/ebtables-legacy /usr/sbin/ebtables

sed -i 's/^#\?rc_sys=.*/rc_sys="lxc"/' /etc/rc.conf

if [ -f /etc/init.d/machine-id ]; then
    sed -i 's/need root dev/need root/' /etc/init.d/machine-id
fi

sed -i '/^tty[1-6]::/d' /etc/inittab
grep -q 'console::respawn' /etc/inittab || \
    echo 'console::respawn:/sbin/getty 38400 console' >> /etc/inittab
grep -q '^console$' /etc/securetty || echo 'console' >> /etc/securetty

mkdir -p /etc/runlevels/default
ln -sf /etc/init.d/dhcpcd /etc/runlevels/default/dhcpcd

cat > /etc/init.d/dhcpcd << 'INITEOF'
#!/sbin/openrc-run

description="DHCP Client Daemon"

command="/sbin/dhcpcd"
command_args="-q -B --nodev ${command_args:-}"
command_background="true"
pidfile="/run/dhcpcd/pid"

depend() {
	provide net
	need localmount
	use logger network
	after bootmisc modules
	before dns
}

start_pre() {
	if ! grep -qs '^net_mode=' /run/droidspaces/container.config ||
		grep -qsE '^net_mode=(host|none)$' /run/droidspaces/container.config; then
		einfo "Skipping dhcpcd: host or none network mode"
		return 1
	fi
	checkpath -d /run/dhcpcd
}
INITEOF
chmod +x /etc/init.d/dhcpcd

if [ -f /etc/dhcpcd.conf ]; then
    echo "allowinterfaces eth*" >> /etc/dhcpcd.conf
fi

echo "Post-extraction fixes applied on $(date)" > /etc/droidspaces
EOF_RUN

FROM scratch AS export
LABEL droidspaces.name="Alpine" \
      droidspaces.distro="Alpine" \
      droidspaces.description="Alpine Linux 3.25 rootfs for Droidspaces." \
      droidspaces.author="touhoured"

COPY --from=customizer / /
