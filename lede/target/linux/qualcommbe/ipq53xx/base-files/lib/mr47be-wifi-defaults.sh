#!/bin/sh
# MR47BE V2 default wireless settings.
#
# Works per band (2g/5g/6g); the phy path/number is not fixed. So even if the
# AHB 2.4 GHz probes late, or the PCI 5/6 GHz radios are numbered in a different
# order, the correct wifi-device section is found.
#
# If the user added their own wifi-iface, that device is left untouched.

MR47BE_WIFI_CHANGED=0

mr47be_wifi_set() {
	[ "$(uci -q get "wireless.$1.$2")" = "$3" ] || {
		uci -q set "wireless.$1.$2=$3"
		MR47BE_WIFI_CHANGED=1
	}
}

mr47be_apply_wifi_defaults() {
	grep -qs "mercusys,mr47be-v2" /proc/device-tree/compatible || return 1
	[ -f /etc/config/wireless ] || return 1

	local devs ifaces s dev band ssid ch ht iface user_iface

	MR47BE_WIFI_CHANGED=0
	devs="$(uci -q show wireless | sed -n 's/^wireless\.\([^.=]*\)=wifi-device$/\1/p')"
	ifaces="$(uci -q show wireless | sed -n 's/^wireless\.\([^.=]*\)=wifi-iface$/\1/p')"

	for dev in $devs; do
		# Defaults are applied only once per radio. This flag persists in UCI
		# across reboots, so user changes (SSID/channel/htmode/key) are never
		# overwritten again by the boot/hotplug default hook.
		[ "$(uci -q get "wireless.$dev.mr47be_defaults")" = "1" ] && continue
		band="$(uci -q get "wireless.$dev.band")"
		case "$band" in
		2g) ssid='MercuWRT_2G'; ch='5';  ht='EHT40'  ;;
		5g) ssid='MercuWRT_5G'; ch='48'; ht='EHT80'  ;;
		6g) ssid='MercuWRT_6G'; ch='49'; ht='EHT160' ;;
		*) continue ;;
		esac

		iface=
		user_iface=
		for s in $ifaces; do
			[ "$(uci -q get "wireless.$s.device")" = "$dev" ] || continue
			case "$s" in
			default_radio*|openwrt_2g|openwrt_5g|openwrt_6g)
				[ -n "$iface" ] || iface="$s"
				;;
			*)
				user_iface=1
				;;
			esac
		done
		# If the user has their own SSID, do not change this radio.
		[ -n "$user_iface" ] && continue

		mr47be_wifi_set "$dev" channel "$ch"
		mr47be_wifi_set "$dev" htmode "$ht"
		mr47be_wifi_set "$dev" country 'BR'

		[ -n "$iface" ] || iface="openwrt_$band"
		uci -q get "wireless.$iface" >/dev/null 2>&1 || {
			uci -q set "wireless.$iface=wifi-iface"
			MR47BE_WIFI_CHANGED=1
		}

		mr47be_wifi_set "$iface" device "$dev"
		mr47be_wifi_set "$iface" network 'lan'
		mr47be_wifi_set "$iface" mode 'ap'
		mr47be_wifi_set "$iface" ssid "$ssid"
		mr47be_wifi_set "$iface" encryption 'sae'
		mr47be_wifi_set "$iface" key '12345678'
		mr47be_wifi_set "$iface" ieee80211w '2'
		mr47be_wifi_set "$iface" disabled '0'

		# Mark this radio as configured; do not re-apply defaults on later boots.
		uci -q set "wireless.$dev.mr47be_defaults=1"
		MR47BE_WIFI_CHANGED=1
	done

	[ "$MR47BE_WIFI_CHANGED" = 1 ]
}

mr47be_wifi_has_radios() {
	uci -q show wireless 2>/dev/null | grep -q '=wifi-device$'
}
