#!/usr/bin/env sh
# ----------------------------------------------------------------
# Test: System Wrappers (network.sh, restore.sh, firewall.sh)
# ----------------------------------------------------------------
set -eu

_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
_BASE_PATH="${PATH}"
_HOST_OS="$(uname -s 2> "/dev/null" || true)"

_fail() {
	printf 'FAIL: %s\n' "$*" >&2
	exit 1
}

_make_shim_bin() {
	_msb_dir="$1"
	shift
	mkdir -p "${_msb_dir}"
	for _msb_tool in "$@"; do
		_msb_real="$(PATH="${_BASE_PATH}" command -v "${_msb_tool}" 2> "/dev/null" || true)"
		if [ -n "${_msb_real}" ]; then
			printf '#!/bin/sh\nexec '\''%s'\'' "$@"\n' "${_msb_real}" >| "${_msb_dir}/${_msb_tool}"
			chmod 0755 "${_msb_dir}/${_msb_tool}"
		fi
	done
	unset _msb_dir _msb_tool _msb_real
}

_stub_ui() {
	_ui_step() { :; }
	_ui_sub() { :; }
	_ui_info() { :; }
	_ui_ok() { :; }
	_ui_warn() { :; }
	_ui_err() { printf 'UI_ERR: %s\n' "$*" >&2; }
}

### --------------------------------
### STANDALONE SOURCING & ALIASES
### --------------------------------
(
	unset SHELL_REPO_DIR _SYS_DIR _SYS_PY _SHELL_SYSTEM_COMMON_LOADED
	_repo="${_ROOT}"
	cd /tmp
	. "${_ROOT}/library/system/network.sh"
	command -v _sys_py > "/dev/null" 2>&1 || _fail "network.sh did not load common.sh via _repo"
	[ "$(_wifi_normalize_type "wpa3")" = "WPA3" ] || _fail "standalone _wifi_normalize_type failed"
	[ "$(_wifi_xml_escape "a&b")" = "a&amp;b" ] || _fail "standalone _wifi_xml_escape failed"
	[ "$(_wifi_conf_escape 'a"b')" = 'a\"b' ] || _fail "standalone _wifi_conf_escape failed"

	for _al in \
		upp upport net-use nsw netsw nuse \
		use-ue sw-ue use-usb sw-usb use-re sw-re \
		use-eth sw-eth use-wlan sw-wlan \
		use-wifibox sw-wifibox use-wifi sw-wifi \
		use-auto sw-auto nheal wifi-heal; do
		alias "${_al}" > "/dev/null" 2>&1 || _fail "missing network.sh alias: ${_al}"
	done

	_info_called=0
	_shell_cmd_info() { [ "$1" = "net-heal" ] && _info_called=1; }
	net-heal -i
	[ "${_info_called}" -eq 1 ] || _fail "net-heal -i did not call _shell_cmd_info"
)

(
	unset SHELL_REPO_DIR _SYS_DIR _SYS_PY _SHELL_SYSTEM_COMMON_LOADED _repo
	_repo="${_ROOT}"
	cd /tmp
	. "${_ROOT}/library/system/restore.sh"
	command -v _sys_py > "/dev/null" 2>&1 || _fail "restore.sh did not load common.sh"
	for _al in rp be-save checkpoint; do
		alias "${_al}" > "/dev/null" 2>&1 || _fail "missing restore.sh alias: ${_al}"
	done
)

(
	unset SHELL_REPO_DIR _SYS_DIR _SYS_PY _SHELL_SYSTEM_COMMON_LOADED _repo
	_tmp="$(mktemp -d)"
	trap 'rm -rf "${_tmp}"' EXIT INT TERM
	printf 'wired_if = "igb0"\nwifi_if = "wlan0"\nwifibox_if = "wifibox0"\n' >| "${_tmp}/pf.conf"
	_repo="${_ROOT}"
	cd /tmp
	. "${_ROOT}/library/system/firewall.sh"
	_ifaces="$(PF_CONF="${_tmp}/pf.conf" _pf_detect_ifaces)"
	[ "${_ifaces}" = "{ igb0, wlan0, wifibox0 }" ] || _fail "unexpected _pf_detect_ifaces: ${_ifaces}"
)

### --------------------------------
### FIREWALL WRAPPERS
### --------------------------------
(
	_tmp="$(mktemp -d)"
	trap 'rm -rf "${_tmp}"' EXIT INT TERM
	_stub_ui
	export SHELL_REPO_DIR="${_ROOT}"
	. "${_ROOT}/library/system/firewall.sh"

	printf 'wired_if = "em0"\nwifi_if = "wlan0"\n' >| "${_tmp}/pf.conf"
	export PF_CONF="${_tmp}/pf.conf"
	_detect_os() { printf 'freebsd\n'; }
	_as_root() { "$@"; }

	cat << EOF >| "${_tmp}/pfctl"
#!/bin/sh
printf '%s\n' "\$*" >> "${_tmp}/pfctl.log"
if [ "\$1" = "-a" ] && [ "\$3" = "-f" ]; then
	cat >| "${_tmp}/rule.txt"
fi
if [ "\$1" = "-a" ] && [ "\$2" = "dev" ] && [ "\$3" = "-sA" ]; then
	printf '  web\n'
fi
if [ "\$1" = "-a" ] && [ "\$2" = "dev/web" ] && [ "\$3" = "-sr" ]; then
	printf 'pass in quick\n'
fi
EOF
	chmod 0755 "${_tmp}/pfctl"
	PATH="${_tmp}:${_BASE_PATH}"

	pf-open 8080:8082 both web
	grep -q 'proto { tcp, udp } from <lan_nets> to any port 8080:8082' "${_tmp}/rule.txt" || _fail "pf-open rule mismatch"
	grep -q 'on { em0, wlan0 }' "${_tmp}/rule.txt" || _fail "pf-open custom PF_CONF ignored"

	: >| "${_tmp}/pfctl.log"
	pf-open 0 tcp 2> "/dev/null" && _fail "pf-open accepted port 0"
	pf-open 65536 tcp 2> "/dev/null" && _fail "pf-open accepted port 65536"
	pf-open 9000:8000 tcp 2> "/dev/null" && _fail "pf-open accepted inverted range"
	[ ! -s "${_tmp}/pfctl.log" ] || _fail "pfctl called on invalid pf-open"

	pf-close --all
	grep -q '^-a dev/web -F all$' "${_tmp}/pfctl.log" || _fail "pf-close --all did not flush dev/web"
	pf-close "bad/anchor" 2> "/dev/null" && _fail "pf-close accepted invalid anchor"

	: >| "${_tmp}/pfctl.log"
	pf-unban 192.0.2.10
	grep -q '^-t bruteforce -T delete 192.0.2.10$' "${_tmp}/pfctl.log" || _fail "pf-unban valid IP failed"

	: >| "${_tmp}/pfctl.log"
	pf-unban 999.999.999.999 2> "/dev/null" && _fail "pf-unban accepted 999.999.999.999"
	pf-unban "-f" 2> "/dev/null" && _fail "pf-unban accepted -f"
	pf-unban "1.2.3.4;id" 2> "/dev/null" && _fail "pf-unban accepted injection"
	[ ! -s "${_tmp}/pfctl.log" ] || _fail "pfctl called on invalid pf-unban"
)

### --------------------------------
### RESTORE MACOS & VSS VALIDATION
### --------------------------------
(
	_tmp="$(mktemp -d)"
	trap 'rm -rf "${_tmp}"' EXIT INT TERM
	_stub_ui
	export SHELL_REPO_DIR="${_ROOT}"
	. "${_ROOT}/library/system/restore.sh"

	printf '#!/bin/sh\nexit 0\n' >| "${_tmp}/tmutil"
	chmod 0755 "${_tmp}/tmutil"
	PATH="${_tmp}:${_BASE_PATH}"
	unset RESTORE_BACKEND_OVERRIDE RESTORE_BTRFS_DIR RESTORE_WIN_ADMIN_OVERRIDE
	export SHELL_VIRT_ENV_OVERRIDE="bare-metal"
	_detect_os() { printf 'macos\n'; }
	[ "$(restore-point backend)" = "apfs-tmutil" ] || _fail "macos backend detection without override failed"

	for _ps_name in powershell.exe pwsh.exe pwsh powershell; do
		printf '#!/bin/sh\nprintf "CALLED\\n" >| "%s/ps.log"\n' "${_tmp}" >| "${_tmp}/${_ps_name}"
		chmod 0755 "${_tmp}/${_ps_name}"
	done
	unset _ps_name
	export RESTORE_BACKEND_OVERRIDE="ntfs-vss"
	export RESTORE_WIN_ADMIN_OVERRIDE="1"
	restore-point restore "12; whoami" 2> "/dev/null" && _fail "ntfs-vss accepted non-int restore target"
	restore-point restore "0" 2> "/dev/null" && _fail "ntfs-vss accepted sequence 0"
	[ ! -f "${_tmp}/ps.log" ] || _fail "pwsh called on invalid VSS target"
)

### --------------------------------
### UPDATE-WIFI NMCLI WPA NETSH
### --------------------------------
(
	_tmp="$(mktemp -d)"
	trap 'rm -rf "${_tmp}"' EXIT INT TERM
	_stub_ui
	export SHELL_REPO_DIR="${_ROOT}"
	. "${_ROOT}/library/system/network.sh"
	_sys_ensure_python3

	_wifi_unset="$("${_SYS_PY}" -B -c "import os,re; ks=[k for k in sorted(os.environ) if k.startswith('WIFI_') and re.fullmatch(r'[A-Za-z_][A-Za-z0-9_]*', k)]; print('unset ' + ' '.join(ks) if ks else '')")"
	[ -n "${_wifi_unset}" ] && eval "${_wifi_unset}"
	unset _wifi_unset

	_marker="${_tmp}/pwned"
	export WIFI_SSID_1="Cafe's \$(touch ${_marker})"
	export WIFI_PASS_1="s3cr3t\$(touch ${_marker})"
	export WIFI_TYPE_1="WPA3"

	_bin="${_tmp}/bin_nmcli"
	_make_shim_bin "${_bin}" env grep rm chmod mkdir mktemp cat tr sed awk id sh sleep dirname head
	printf '#!/bin/sh\nexec '\''%s'\'' "$@"\n' "${_SYS_PY}" >| "${_bin}/python3"
	chmod 0755 "${_bin}/python3"
	cat << EOF >| "${_bin}/nmcli"
#!/bin/sh
if [ "\$1" = "connection" ] && [ "\$2" = "show" ]; then
	exit 1
fi
printf '%s\n' "\$*" >> "${_tmp}/nmcli.log"
EOF
	chmod 0755 "${_bin}/nmcli"
	PATH="${_bin}" update-wifi
	[ ! -e "${_marker}" ] || _fail "update-wifi nmcli executed command substitution"
	[ "$(grep -c '^connection add ' "${_tmp}/nmcli.log")" = "1" ] || _fail "update-wifi nmcli unexpected profile count"
	grep -q "wifi-sec.key-mgmt sae" "${_tmp}/nmcli.log" || _fail "update-wifi nmcli missing sae"

	_bin_wpa="${_tmp}/bin_wpa"
	_make_shim_bin "${_bin_wpa}" env grep rm chmod mkdir mktemp cat tr sed awk id sh sleep dirname head cp cmp
	printf '#!/bin/sh\nexec '\''%s'\'' "$@"\n' "${_SYS_PY}" >| "${_bin_wpa}/python3"
	printf '#!/bin/sh\nprintf "FreeBSD\\n"\n' >| "${_bin_wpa}/uname"
	chmod 0755 "${_bin_wpa}/python3" "${_bin_wpa}/uname"
	_as_root() {
		case "$1" in
			cmp) return 1 ;;
			cp)
				"${_SYS_PY}" -B -c "import os,stat,sys; sys.stdout.write(oct(stat.S_IMODE(os.stat(sys.argv[1]).st_mode)))" "$2" >| "${_tmp}/wpa.mode"
				PATH="${_BASE_PATH}" cp "$2" "${_tmp}/wpa.conf"
				;;
			*) return 0 ;;
		esac
	}
	PATH="${_bin_wpa}" update-wifi
	[ ! -e "${_marker}" ] || _fail "update-wifi wpa executed command substitution"
	case "${_HOST_OS}" in
		MINGW*|MSYS*|CYGWIN*) ;;
		*) [ "$(cat "${_tmp}/wpa.mode")" = "0o600" ] || _fail "update-wifi wpa temp file not 0600" ;;
	esac
	[ "$(grep -c '^network={' "${_tmp}/wpa.conf")" = "1" ] || _fail "update-wifi wpa unexpected profile count"
	grep -q 'key_mgmt=SAE' "${_tmp}/wpa.conf" || _fail "update-wifi wpa missing SAE"

	_bin_netsh="${_tmp}/bin_netsh"
	_make_shim_bin "${_bin_netsh}" env grep rm chmod mkdir mktemp cat tr sed awk id sh sleep dirname head
	printf '#!/bin/sh\nexec '\''%s'\'' "$@"\n' "${_SYS_PY}" >| "${_bin_netsh}/python3"
	printf '#!/bin/sh\nprintf "MINGW64_NT-10.0\\n"\n' >| "${_bin_netsh}/uname"
	cat << EOF >| "${_bin_netsh}/netsh"
#!/bin/sh
printf '%s\n' "\$*" >> "${_tmp}/netsh.log"
for _arg in "\$@"; do
	case "\${_arg}" in
		filename=*)
			_p="\${_arg#filename=}"
			PATH="${_BASE_PATH}" cat "\${_p}" >> "${_tmp}/netsh.xml"
			;;
	esac
done
EOF
	chmod 0755 "${_bin_netsh}/python3" "${_bin_netsh}/uname" "${_bin_netsh}/netsh"
	: >| "${_tmp}/netsh.log"
	: >| "${_tmp}/netsh.xml"
	if [ ! -f "/etc/wpa_supplicant.conf" ]; then
		PATH="${_bin_netsh}" update-wifi
	else
		_nplan="$(PATH="${_bin_netsh}" _sys_py wifi write-netsh -- "${_tmp}")"
		_net_wifi_rc=0
		PATH="${_bin_netsh}" eval "${_nplan}"
		[ "${_net_wifi_rc}" -eq 0 ] || _fail "direct netsh plan failed"
	fi
	[ ! -e "${_marker}" ] || _fail "update-wifi netsh executed command substitution"
	[ "$(grep -c '<WLANProfile' "${_tmp}/netsh.xml")" = "1" ] || _fail "netsh XML unexpected profile count"
	grep -q '<authentication>WPA3SAE</authentication>' "${_tmp}/netsh.xml" || _fail "netsh XML missing WPA3SAE"
)

### --------------------------------
### UPDATE-PORTS & NET-SWITCH
### --------------------------------
(
	_tmp="$(mktemp -d)"
	trap 'rm -rf "${_tmp}"' EXIT INT TERM
	_stub_ui
	export SHELL_REPO_DIR="${_ROOT}"
	. "${_ROOT}/library/system/network.sh"
	_as_root() { "$@"; }
	_detect_os() { printf 'freebsd\n'; }

	mkdir -p "${_tmp}/ports"
	printf 'gitdir: /tmp/fake-ports\n' >| "${_tmp}/ports/.git"
	cat << EOF >| "${_tmp}/git"
#!/bin/sh
printf '%s\n' "\$*" >> "${_tmp}/git.log"
case "\$*" in
	*"for-each-ref"*) printf 'main\n2024Q1\n' ;;
esac
EOF
	chmod 0755 "${_tmp}/git"
	_expected_q="$(_sys_py net ports-quarter)"
	PATH="${_tmp}:${_BASE_PATH}" PORTSDIR="${_tmp}/ports" _ZFS_CP_DONE_SYSTEM=1 update-ports quarterly
	grep -qE '(^| )clone ' "${_tmp}/git.log" && _fail "update-ports cloned over .git gitlink"
	grep -q "checkout ${_expected_q}$" "${_tmp}/git.log" || _fail "update-ports quarterly did not checkout ${_expected_q}"
	grep -q 'checkout quarterly$' "${_tmp}/git.log" && _fail "update-ports checked out literal quarterly"
	grep -q 'branch -D 2024Q1$' "${_tmp}/git.log" || _fail "update-ports did not prune 2024Q1"
)

(
	_tmp="$(mktemp -d)"
	trap 'rm -rf "${_tmp}"' EXIT INT TERM
	_stub_ui
	export SHELL_REPO_DIR="${_ROOT}"
	. "${_ROOT}/library/system/network.sh"
	_as_root() { "$@"; }

	_detect_os() { printf 'macos\n'; }
	cat << EOF >| "${_tmp}/networksetup"
#!/bin/sh
if [ "\$1" = "-listallnetworkservices" ]; then
	printf 'An asterisk (*) denotes that a network service is disabled.\nWi-Fi\n*Gabriel'\''s iPhone USB\nUSB LAN\n'
elif [ "\$1" = "-ordernetworkservices" ]; then
	shift
	: >| "${_tmp}/mac_order.txt"
	for _s in "\$@"; do printf '%s\n' "\${_s}" >> "${_tmp}/mac_order.txt"; done
fi
EOF
	printf '#!/bin/sh\nexit 0\n' >| "${_tmp}/dscacheutil"
	printf '#!/bin/sh\nexit 0\n' >| "${_tmp}/killall"
	printf '#!/bin/sh\nexit 0\n' >| "${_tmp}/route"
	chmod 0755 "${_tmp}/networksetup" "${_tmp}/dscacheutil" "${_tmp}/killall" "${_tmp}/route"
	PATH="${_tmp}:${_BASE_PATH}" net-switch "Gabriel's"
	[ "$(sed -n '1p' "${_tmp}/mac_order.txt")" = "Gabriel's iPhone USB" ] || _fail "macos order did not prioritize apostrophe service"
	[ "$(wc -l < "${_tmp}/mac_order.txt" | tr -d ' ')" = "3" ] || _fail "macos order duplicated services"

	_detect_os() { printf 'windows\n'; }
	for _ps_name in pwsh.exe pwsh; do
		cat << EOF >| "${_tmp}/${_ps_name}"
#!/bin/sh
printf '%s\n' "\$*" >| "${_tmp}/win_ps.txt"
EOF
		chmod 0755 "${_tmp}/${_ps_name}"
	done
	unset _ps_name
	PATH="${_tmp}:${_BASE_PATH}" net-switch "O'Brien"
	grep -q "O''Brien" "${_tmp}/win_ps.txt" || _fail "windows ps did not escape single quote"
	PATH="${_tmp}:${_BASE_PATH}" net-switch "eth" "nope" 2> "/dev/null" && _fail "windows accepted non-int index"

	_detect_os() { printf 'linux\n'; }
	net-switch wifibox 2> "/dev/null" && _fail "wifibox accepted on linux"
	mkdir -p "${_tmp}/sysnet/enp2s0" "${_tmp}/sysnet/wlp3s0"
	printf '1\n' >| "${_tmp}/sysnet/enp2s0/carrier"
	[ "$(NET_SYS_CLASS_NET="${_tmp}/sysnet" _net_resolve_iface_linux eth 0)" = "enp2s0" ] || _fail "linux custom NET_SYS_CLASS_NET failed"

	_detect_os() { printf 'freebsd\n'; }
	cat << EOF >| "${_tmp}/ifconfig"
#!/bin/sh
if [ "\$1" = "-l" ]; then
	printf 're0 igb0 wlan0 lo0\n'
elif [ "\$1" = "igb0" ]; then
	printf '\tstatus: active\n'
elif [ "\$1" = "re0" ]; then
	printf '\tstatus: no carrier\n'
elif [ "\$1" = "wlan0" ]; then
	printf '\tstatus: associated\n'
else
	exit 1
fi
EOF
	chmod 0755 "${_tmp}/ifconfig"
	[ "$(PATH="${_tmp}:${_BASE_PATH}" _net_resolve_iface_freebsd auto)" = "igb0" ] || _fail "freebsd auto resolve failed"
)

printf 'OK: test-system.sh\n'
