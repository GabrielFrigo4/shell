#!/usr/bin/env sh
# ----------------------------------------------------------------
# Test: System Wrappers (network / restore / firewall / tools)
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
		_msb_real=""
		_msb_rest="${_BASE_PATH}:"
		while [ -n "${_msb_rest}" ]; do
			_msb_p="${_msb_rest%%:*}"
			_msb_rest="${_msb_rest#*:}"
			[ -n "${_msb_p}" ] || _msb_p="."
			if [ -f "${_msb_p}/${_msb_tool}" ] && [ -x "${_msb_p}/${_msb_tool}" ]; then
				_msb_real="${_msb_p}/${_msb_tool}"
				break
			fi
			if [ -f "${_msb_p}/${_msb_tool}.exe" ] && [ -x "${_msb_p}/${_msb_tool}.exe" ]; then
				_msb_real="${_msb_p}/${_msb_tool}.exe"
				break
			fi
		done
		if [ -n "${_msb_real}" ]; then
			printf '#!/bin/sh\nexec '\''%s'\'' "$@"\n' "${_msb_real}" >| "${_msb_dir}/${_msb_tool}"
			chmod 0755 "${_msb_dir}/${_msb_tool}"
		fi
	done
	unset _msb_dir _msb_tool _msb_real _msb_rest _msb_p
}

_stub_ui() {
	_ui_step() { :; }
	_ui_sub() { :; }
	_ui_info() { :; }
	_ui_ok() { :; }
	_ui_warn() { :; }
	_ui_err() { printf 'UI_ERR: %s\n' "$*" >&2; }
	_ui_banner() { :; }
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
	_make_shim_bin "${_bin}" env grep rm chmod mkdir mktemp cat tr sed awk id sh sleep dirname head printf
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
	_make_shim_bin "${_bin_wpa}" env grep rm chmod mkdir mktemp cat tr sed awk id sh sleep dirname head cp cmp printf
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
	_make_shim_bin "${_bin_netsh}" env grep rm chmod mkdir mktemp cat tr sed awk id sh sleep dirname head printf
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


### --------------------------------
### STANDALONE 4B & INFO TARGETS
### --------------------------------
(
	unset SHELL_REPO_DIR _SYS_DIR _SYS_PY _SHELL_SYSTEM_COMMON_LOADED _repo
	_repo="${_ROOT}"
	cd /tmp
	. "${_ROOT}/library/system/tools.sh"
	. "${_ROOT}/library/system/packages.sh"
	. "${_ROOT}/library/system/lifecycle.sh"
	command -v _sys_py > "/dev/null" 2>&1 || _fail "4B wrappers did not load common.sh via _repo"

	for _al in cleansys clearsys sysclean syscls clear-system; do
		alias "${_al}" > "/dev/null" 2>&1 || _fail "missing lifecycle.sh alias: ${_al}"
	done

	_last_info=""
	_shell_cmd_info() { _last_info="$1"; }
	update-tools -i
	[ "${_last_info}" = "uptls" ] || _fail "update-tools -i mismatch: ${_last_info}"
	update-npm --info
	[ "${_last_info}" = "uptls" ] || _fail "update-npm --info mismatch: ${_last_info}"
	update-agy -i
	[ "${_last_info}" = "upagy" ] || _fail "update-agy -i mismatch: ${_last_info}"
	update-system -i
	[ "${_last_info}" = "upsys" ] || _fail "update-system -i mismatch: ${_last_info}"
	clean-system -i
	[ "${_last_info}" = "cleansys" ] || _fail "clean-system -i mismatch: ${_last_info}"
	update-packages -i
	[ "${_last_info}" = "uppm" ] || _fail "update-packages -i mismatch: ${_last_info}"
	update-environment -i
	[ "${_last_info}" = "upenv" ] || _fail "update-environment -i mismatch: ${_last_info}"
	update-all -i
	[ "${_last_info}" = "upall" ] || _fail "update-all -i mismatch: ${_last_info}"
)

### --------------------------------
### ABSENT BINARY 127 WITHOUT PYTHON
### --------------------------------
(
	_tmp="$(mktemp -d)"
	trap 'rm -rf "${_tmp}"' EXIT INT TERM
	_stub_ui
	_empty="${_tmp}/empty"
	mkdir -p "${_empty}"
	unset _SYS_PY
	export SHELL_REPO_DIR="${_ROOT}"
	. "${_ROOT}/library/system/tools.sh"
	. "${_ROOT}/library/system/packages.sh"
	unset _SYS_PY
	unset -f _compat_resolve_bin 2> "/dev/null" || true
	_resolve_bin() { printf '%s/missing-agy\n' "${_tmp}"; }

	for _cmd in update-bun update-zig update-pacman update-agy; do
		_rc=0
		PATH="${_empty}" HOME="${_tmp}" "${_cmd}" 2> "/dev/null" || _rc=$?
		[ "${_rc}" -eq 127 ] || _fail "${_cmd} returned ${_rc} instead of 127 without binary/python"
	done
)

### --------------------------------
### TOOLS WRAPPERS
### --------------------------------
(
	_tmp="$(mktemp -d)"
	trap 'chmod -R u+rwx "${_tmp}" 2> "/dev/null" || true; rm -rf "${_tmp}"' EXIT INT TERM
	_stub_ui
	export SHELL_REPO_DIR="${_ROOT}"
	. "${_ROOT}/library/system/tools.sh"
	_sys_ensure_python3

	_bin="${_tmp}/bin"
	_make_shim_bin "${_bin}" env head id tr sed grep uname sh printf
	printf '#!/bin/sh\nexec '\''%s'\'' "$@"\n' "${_SYS_PY}" >| "${_bin}/python3"
	chmod 0755 "${_bin}/python3"

	_ro="${_tmp}/ro"
	mkdir -p "${_ro}"
	chmod 0555 "${_ro}"
	cat << EOF >| "${_bin}/npm"
#!/bin/sh
if [ "\$1" = "prefix" ]; then
	printf '%s\n' "${_ro}"
	exit 0
fi
if [ "\$1" = "outdated" ]; then
	printf '%s/lib/node_modules/pkg:pkg@2.0.0:pkg@1.0.0:pkg@2.0.0\n' "${_ro}"
	exit 1
fi
printf 'DIRECT %s\n' "\$*" >> "${_tmp}/npm.log"
EOF
	chmod 0755 "${_bin}/npm"
	_as_root() { printf 'ROOT %s\n' "$*" >> "${_tmp}/npm.log"; }

	if [ "$(_sys_get_uid)" -ne 0 ] && [ ! -w "${_ro}" ]; then
		_detect_os() { printf 'linux\n'; }
		: >| "${_tmp}/npm.log"
		PATH="${_bin}" HOME="${_tmp}/home" update-npm
		grep -q '^ROOT npm update -g --ignore-scripts --loglevel=error --no-audit --no-fund$' "${_tmp}/npm.log" || _fail "update-npm did not elevate for read-only prefix"
	fi
	_detect_os() { printf 'windows\n'; }
	: >| "${_tmp}/npm.log"
	PATH="${_bin}" HOME="${_tmp}/home" update-npm
	grep -q '^DIRECT update -g --ignore-scripts --loglevel=error --no-audit --no-fund$' "${_tmp}/npm.log" || _fail "update-npm elevated on windows"

	_bin_p="${_tmp}/bin_pnpm"
	_make_shim_bin "${_bin_p}" env head id tr sed grep uname sh printf
	printf '#!/bin/sh\nexec '\''%s'\'' "$@"\n' "${_SYS_PY}" >| "${_bin_p}/python3"
	cat << EOF >| "${_bin_p}/pnpm"
#!/bin/sh
printf '%s|%s\n' "\${COREPACK_ENABLE_DOWNLOAD_PROMPT:-}" "\$*" >> "${_tmp}/pnpm.log"
EOF
	chmod 0755 "${_bin_p}/python3" "${_bin_p}/pnpm"
	PATH="${_bin_p}" update-pnpm
	grep -q '^0|update -g$' "${_tmp}/pnpm.log" || _fail "update-pnpm missing COREPACK_ENABLE_DOWNLOAD_PROMPT=0"

	mkdir -p "${_tmp}/corepack"
	printf '#!/bin/sh\nprintf "SHOULD_NOT_RUN\\n" >| "%s/cp.log"\n' "${_tmp}" >| "${_tmp}/corepack/pnpm"
	chmod 0755 "${_tmp}/corepack/pnpm"
	_bin_cp="${_tmp}/bin_cp"
	_make_shim_bin "${_bin_cp}" env head id tr sed grep uname sh printf
	printf '#!/bin/sh\nexec '\''%s'\'' "$@"\n' "${_SYS_PY}" >| "${_bin_cp}/python3"
	chmod 0755 "${_bin_cp}/python3"
	if ln -s "${_tmp}/corepack/pnpm" "${_bin_cp}/pnpm" 2> "/dev/null" && [ -L "${_bin_cp}/pnpm" ]; then
		PATH="${_bin_cp}" update-pnpm
		[ ! -e "${_tmp}/cp.log" ] || _fail "update-pnpm invoked corepack shim"
		PATH="${_bin_cp}" HOME="${_tmp}/home" update-tools --dry-run
		[ ! -e "${_tmp}/cp.log" ] || _fail "update-tools invoked corepack shim"
	else
		rm -f "${_bin_cp}/pnpm"
		PATH="${_tmp}/corepack:${_bin_cp}" update-pnpm
		[ ! -e "${_tmp}/cp.log" ] || _fail "update-pnpm invoked corepack binary"
		PATH="${_tmp}/corepack:${_bin_cp}" HOME="${_tmp}/home" update-tools --dry-run
		[ ! -e "${_tmp}/cp.log" ] || _fail "update-tools invoked corepack binary"
	fi

	_bin_g="${_tmp}/bin_gem"
	_make_shim_bin "${_bin_g}" env head id tr sed grep uname sh printf
	printf '#!/bin/sh\nexec '\''%s'\'' "$@"\n' "${_SYS_PY}" >| "${_bin_g}/python3"
	mkdir -p "${_tmp}/gemdir" "${_tmp}/nohdr"
	cat << EOF >| "${_bin_g}/gem"
#!/bin/sh
if [ "\$1" = "env" ]; then
	printf '%s\n' "${_tmp}/gemdir"
	exit 0
fi
printf 'GEM %s\n' "\$*" >> "${_tmp}/gem.log"
EOF
	cat << EOF >| "${_bin_g}/ruby"
#!/bin/sh
printf '%s' "${_tmp}/nohdr"
EOF
	chmod 0755 "${_bin_g}/python3" "${_bin_g}/gem" "${_bin_g}/ruby"
	_detect_os() { printf 'linux\n'; }
	PATH="${_bin_g}" update-gem
	[ ! -e "${_tmp}/gem.log" ] || _fail "update-gem ran without ruby.h"
)

### --------------------------------
### PACKAGES WRAPPERS
### --------------------------------
(
	_tmp="$(mktemp -d)"
	trap 'rm -rf "${_tmp}"' EXIT INT TERM
	_stub_ui
	_ui_sub() { printf '%s\n' "$*" >> "${_tmp}/sub.log"; }
	_ui_ok() { printf '%s\n' "$*" >> "${_tmp}/ok.log"; }
	export SHELL_REPO_DIR="${_ROOT}"
	. "${_ROOT}/library/system/packages.sh"
	_sys_ensure_python3

	_bin="${_tmp}/bin"
	_make_shim_bin "${_bin}" env head id tr sed grep uname sh printf
	printf '#!/bin/sh\nexec '\''%s'\'' "$@"\n' "${_SYS_PY}" >| "${_bin}/python3"
	cat << EOF >| "${_bin}/pacman"
#!/bin/sh
if [ "\$1" = "-Qtdq" ]; then
	printf 'pkg-a\npkg-b\n--bad-flag\npkg-a\n'
	exit 0
fi
printf 'DIRECT:' >> "${_tmp}/pac.log"
for _a in "\$@"; do printf '[%s]' "\${_a}" >> "${_tmp}/pac.log"; done
printf '\n' >> "${_tmp}/pac.log"
EOF
	chmod 0755 "${_bin}/python3" "${_bin}/pacman"
	_as_root() {
		printf 'ROOT:' >> "${_tmp}/pac.log"
		for _a in "$@"; do printf '[%s]' "${_a}" >> "${_tmp}/pac.log"; done
		printf '\n' >> "${_tmp}/pac.log"
	}

	_detect_os() { printf 'linux\n'; }
	: >| "${_tmp}/pac.log"
	PATH="${_bin}" update-pacman
	grep -q '^ROOT:\[pacman\]\[-Rns\]\[--noconfirm\]\[pkg-a\]\[pkg-b\]$' "${_tmp}/pac.log" || _fail "linux update-pacman orphan args mismatch"

	_detect_os() { printf 'windows\n'; }
	: >| "${_tmp}/pac.log"
	PATH="${_bin}" update-pacman
	grep -q '^DIRECT:\[-Rns\]\[--noconfirm\]\[pkg-a\]\[pkg-b\]$' "${_tmp}/pac.log" || _fail "windows update-pacman orphan args mismatch"

	cat << EOF >| "${_tmp}/agy"
#!/bin/sh
if [ "\$1" = "--version" ]; then
	printf 'agy 1.0 %s\n' "\${GODEBUG:-}"
	exit 0
fi
printf '%s|%s\n' "\${GODEBUG:-}" "\$*" >> "${_tmp}/agy.log"
EOF
	chmod 0755 "${_tmp}/agy"
	unset -f _compat_resolve_bin 2> "/dev/null" || true
	_resolve_bin() { printf '%s/agy\n' "${_tmp}"; }
	_detect_os() { printf 'freebsd\n'; }
	: >| "${_tmp}/agy.log"
	: >| "${_tmp}/ok.log"
	: >| "${_tmp}/sub.log"
	unset COMPAT_GODEBUG
	PATH="${_bin}" update-agy --status
	grep -q 'netdns=go,asyncpreemptoff=1' "${_tmp}/ok.log" || _fail "update-agy freebsd status missing default GODEBUG"
	PATH="${_bin}" COMPAT_GODEBUG="netdns=cgo" update-agy
	grep -q '^netdns=cgo|update$' "${_tmp}/agy.log" || _fail "update-agy freebsd update missing custom COMPAT_GODEBUG"
	PATH="${_bin}" update-agy --dry-run
	grep -q "^\[DRY-RUN\] ${_tmp}/agy update$" "${_tmp}/sub.log" || _fail "update-agy dry-run mismatch"

	_bin_fb="${_tmp}/bin_fb"
	_make_shim_bin "${_bin_fb}" env head id tr sed grep uname sh printf
	printf '#!/bin/sh\nexec '\''%s'\'' "$@"\n' "${_SYS_PY}" >| "${_bin_fb}/python3"
	cat << EOF >| "${_bin_fb}/pkg"
#!/bin/sh
printf 'PKG:' >> "${_tmp}/fb.log"
for _a in "\$@"; do printf '[%s]' "\${_a}" >> "${_tmp}/fb.log"; done
printf '\n' >> "${_tmp}/fb.log"
EOF
	chmod 0755 "${_bin_fb}/python3" "${_bin_fb}/pkg"
	mkdir -p "${_tmp}/ports"
	printf 'gitdir: /tmp/fake-ports\n' >| "${_tmp}/ports/.git"
	eval 'update-ports() { printf "PORTS:%s\n" "$*" >> "'"${_tmp}"'/fb.log"; }'
	_detect_distro_family() { printf 'bsd\n'; }
	_detect_os() { printf 'freebsd\n'; }
	_as_root() { "$@"; }
	: >| "${_tmp}/fb.log"
	: >| "${_tmp}/sub.log"
	PATH="${_bin_fb}" PORTSDIR="${_tmp}/ports" _ZFS_CP_DONE_SYSTEM=1 update-system --yes -f
	grep -q '^PKG:\[upgrade\]\[-U\]\[--yes\]\[-f\]$' "${_tmp}/fb.log" || _fail "update-system forwarded extra/missing flags to pkg"
	grep -q '^PORTS:$' "${_tmp}/fb.log" || _fail "update-system passed flags to update-ports"

	PATH="${_bin_fb}" PORTSDIR="${_tmp}/ports" update-system --status
	grep -q '^\[status\] FreeBSD Ports (update-ports)$' "${_tmp}/sub.log" || _fail "update-system --status missed gitlink ports"
	: >| "${_tmp}/sub.log"
	PATH="${_bin_fb}" PORTSDIR="${_tmp}/ports" update-system --dry-run --yes quarterly
	grep -q '^\[DRY-RUN\] doas/sudo pkg update && pkg upgrade -U --yes quarterly$' "${_tmp}/sub.log" || _fail "update-system --dry-run pkg line mismatch"
	grep -q '^\[DRY-RUN\] update-ports quarterly$' "${_tmp}/sub.log" || _fail "update-system --dry-run missed ports branch"
)

### --------------------------------
### LIFECYCLE WRAPPERS & STDIN FD3
### --------------------------------
(
	_tmp="$(mktemp -d)"
	trap 'rm -rf "${_tmp}"' EXIT INT TERM
	_stub_ui
	_ui_sub() { printf '%s\n' "$*" >> "${_tmp}/lc_sub.log"; }
	export SHELL_REPO_DIR="${_ROOT}"
	. "${_ROOT}/library/system/lifecycle.sh"
	_sys_ensure_python3

	_bin="${_tmp}/bin"
	_make_shim_bin "${_bin}" env head id tr sed grep uname sh printf
	printf '#!/bin/sh\nexec '\''%s'\'' "$@"\n' "${_SYS_PY}" >| "${_bin}/python3"
	cat << EOF >| "${_bin}/pacman"
#!/bin/sh
if [ "\$1" = "-Qtdq" ]; then
	printf 'orp1\norp2\n-bad\n'
	exit 0
fi
printf 'PAC:' >> "${_tmp}/lc.log"
for _a in "\$@"; do printf '[%s]' "\${_a}" >> "${_tmp}/lc.log"; done
printf '\n' >> "${_tmp}/lc.log"
EOF
	cat << EOF >| "${_bin}/flatpak"
#!/bin/sh
if [ "\$1" = "list" ]; then
	if [ "\$2" = "--system" ]; then printf 'org.example.App\n'; fi
	exit 0
fi
printf 'FP:%s|%s\n' "\${XDG_DATA_DIRS:-}" "\$*" >> "${_tmp}/lc.log"
EOF
	chmod 0755 "${_bin}/python3" "${_bin}/pacman" "${_bin}/flatpak"
	_as_root() { "$@"; }
	_detect_os() { printf 'linux\n'; }
	_detect_distro_family() { printf 'arch\n'; }

	: >| "${_tmp}/lc_sub.log"
	: >| "${_tmp}/lc.log"
	PATH="${_bin}" clean-system --dry-run
	grep -q '^\[DRY-RUN\] pacman -Rns' "${_tmp}/lc_sub.log" || _fail "clean-system --dry-run missing pacman"
	grep -q '^\[DRY-RUN\] flatpak uninstall' "${_tmp}/lc_sub.log" || _fail "clean-system --dry-run missing flatpak"
	[ ! -s "${_tmp}/lc.log" ] || _fail "clean-system --dry-run executed commands"

	PATH="${_bin}" XDG_DATA_DIRS="/usr/share:/var/lib/flatpak/exports/share" clean-system
	grep -q '^PAC:\[-Rns\]\[--noconfirm\]\[orp1\]\[orp2\]$' "${_tmp}/lc.log" || _fail "clean-system pacman orphans mismatch"
	grep -q '^FP:/usr/share:/var/lib/flatpak/exports/share|--system ' "${_tmp}/lc.log" || _fail "clean-system duplicated XDG_DATA_DIRS"

	_rc=0
	PATH="${_bin}" update-packages --yes || _rc=$?
	[ "${_rc}" -eq 1 ] || _fail "update-packages should fail cleanly when update-flatpak is unavailable"

	eval 'update-flatpak() { IFS= read -r _got || _got=""; printf "UFP:%s|%s\n" "${_got}" "$*" >> "'"${_tmp}"'/lc.log"; }'
	printf 'STDIN_OK\n' | PATH="${_bin}" update-packages --yes
	grep -q '^UFP:STDIN_OK|$' "${_tmp}/lc.log" || _fail "update-packages leaked --yes or clobbered stdin"

	mkdir -p "${_tmp}/home/.local/share/vault" "${_tmp}/home/.local/share/profile/.git"
	printf 'gitdir: /tmp/v\n' >| "${_tmp}/home/.local/share/vault/.git"
	for _c in setup shell editors profile; do
		eval "update-${_c}() { printf 'ENV:${_c}\n' >> '${_tmp}/env.log'; }"
	done
	eval 'update-vault() { IFS= read -r _s || _s=""; printf "ENV:vault|%s\n" "${_s}" >> "'"${_tmp}"'/env.log"; }'
	: >| "${_tmp}/env.log"
	printf 'E_IN\n' | PATH="${_bin}" HOME="${_tmp}/home" update-environment
	grep -q '^ENV:vault|E_IN$' "${_tmp}/env.log" || _fail "update-environment missed gitlink vault or clobbered stdin"
	grep -q '^ENV:profile$' "${_tmp}/env.log" || _fail "update-environment missed profile"

	eval 'update-system() { printf "ALL_SYS:%s|%s\n" "${_ZFS_CP_DONE_SYSTEM:-}" "$*" >> "'"${_tmp}"'/all.log"; }'
	eval 'update-packages() { printf "ALL_PKG:%s\n" "$*" >> "'"${_tmp}"'/all.log"; return 1; }'
	eval 'update-tools() { printf "ALL_TLS:%s\n" "$*" >> "'"${_tmp}"'/all.log"; }'
	eval 'update-environment() { printf "ALL_ENV:%s\n" "$*" >> "'"${_tmp}"'/all.log"; }'
	eval 'clean-system() { printf "ALL_CLN\n" >> "'"${_tmp}"'/all.log"; }'
	_ZFS_CP_DONE_SYSTEM="orig"
	_rc=0
	update-all --dry-run || _rc=$?
	[ "${_rc}" -eq 1 ] || _fail "update-all did not propagate stage failure"
	[ "${_ZFS_CP_DONE_SYSTEM}" = "orig" ] || _fail "update-all did not restore _ZFS_CP_DONE_SYSTEM"
	grep -q '^ALL_SYS:0|--dry-run$' "${_tmp}/all.log" || _fail "update-all --dry-run did not run update-system"
	grep -q '^ALL_ENV:--dry-run$' "${_tmp}/all.log" || _fail "update-all stopped before update-environment"
	if grep -q '^ALL_CLN$' "${_tmp}/all.log"; then
		_fail "update-all --dry-run ran clean-system"
	fi

	cat << EOF >| "${_bin}/shutdown"
#!/bin/sh
printf 'SD:%s\n' "\$*" >> "${_tmp}/pwr.log"
EOF
	cat << EOF >| "${_bin}/shutdown.exe"
#!/bin/sh
printf 'SDWIN:%s\n' "\$*" >> "${_tmp}/pwr.log"
EOF
	cat << EOF >| "${_bin}/poweroff"
#!/bin/sh
printf 'PO:%s\n' "\$*" >> "${_tmp}/pwr.log"
EOF
	chmod 0755 "${_bin}/shutdown" "${_bin}/shutdown.exe" "${_bin}/poweroff"
	: >| "${_tmp}/pwr.log"
	_detect_os() { printf 'linux\n'; }
	PATH="${_bin}" poweroff
	_detect_os() { printf 'freebsd\n'; }
	PATH="${_bin}" poweroff
	_detect_os() { printf 'illumos\n'; }
	PATH="${_bin}" poweroff
	_detect_os() { printf 'windows\n'; }
	PATH="${_bin}" poweroff
	PATH="${_bin}" reboot
	_detect_os() { printf 'linux\n'; }
	PATH="${_bin}" reboot
	grep -q '^SD:-h now$' "${_tmp}/pwr.log" || _fail "linux poweroff mismatch"
	grep -q '^SD:-p now$' "${_tmp}/pwr.log" || _fail "freebsd poweroff mismatch"
	grep -q '^PO:$' "${_tmp}/pwr.log" || _fail "illumos poweroff mismatch"
	grep -q '^SDWIN:/s /t 0$' "${_tmp}/pwr.log" || _fail "windows poweroff mismatch"
	grep -q '^SDWIN:/r /t 0$' "${_tmp}/pwr.log" || _fail "windows reboot mismatch"
	grep -q '^SD:-r now$' "${_tmp}/pwr.log" || _fail "linux reboot mismatch"
)

(
	_gtmp="$(mktemp -d)"
	trap 'PATH="${_BASE_PATH}" rm -rf -- "${_gtmp}"' EXIT
	mkdir -p "${_gtmp}/bin" "${_gtmp}/hdr" "${_gtmp}/gemdir"
	: > "${_gtmp}/hdr/ruby.h"
	cat > "${_gtmp}/bin/ruby" <<EOF
#!/bin/sh
printf '%s' "${_gtmp}/hdr"
EOF
	cat > "${_gtmp}/bin/gem" <<EOF
#!/bin/sh
case "\$1" in
	env) printf '%s\n' "${_gtmp}/gemdir" ;;
	update)
		printf 'Updating psych\nERROR:  Error installing psych:\n\tERROR: Failed to build gem native extension.\n'
		exit 0
		;;
	cleanup) exit 0 ;;
esac
EOF
	chmod +x "${_gtmp}/bin/ruby" "${_gtmp}/bin/gem"
	PATH="${_gtmp}/bin:${_BASE_PATH}"
	export PATH
	export SHELL_REPO_DIR="${_ROOT}"
	unset _SYS_DIR _SYS_PY _SHELL_SYSTEM_COMMON_LOADED
	. "${_ROOT}/core/ui.sh"
	. "${_ROOT}/library/system/common.sh"
	. "${_ROOT}/library/system/tools.sh"
	_gout="${_gtmp}/out.txt"
	if ( set -C; update-gem ) >| "${_gout}" 2>&1; then
		printf 'FAIL: update-gem must fail loudly on rescued BuildError\n' >&2
		exit 1
	fi
	grep -q "Falha ao atualizar Ruby gems (psych)" "${_gout}" || { printf 'FAIL: update-gem error must name failed gem via gem-check\n' >&2; cat "${_gout}" >&2; exit 1; }
	cat << EOF >| "${_gtmp}/bin/gem"
#!/bin/sh
case "\$1" in
	env) printf '%s\n' "${_gtmp}/gemdir" ;;
	update) printf 'Updating installed gems\nNothing to update\n'; exit 0 ;;
	cleanup) exit 0 ;;
esac
EOF
	chmod +x "${_gtmp}/bin/gem"
	if ! ( set -C; update-gem ) >| "${_gout}" 2>&1; then
		printf 'FAIL: update-gem must succeed on clean gem update under set -C\n' >&2
		cat "${_gout}" >&2
		exit 1
	fi
	grep -q "Ruby gems atualizadas!" "${_gout}" || { printf 'FAIL: update-gem clean success message missing\n' >&2; exit 1; }
)

# Test: update-environment without FD 3 and with deferred rc reload
(
	_utmp="$(mktemp -d)"
	trap 'rm -rf -- "${_utmp}"' EXIT INT TERM
	mkdir -p "${_utmp}/home"
	_stub_ui
	export SHELL_REPO_DIR="${_ROOT}"
	. "${_ROOT}/library/system/lifecycle.sh"

	_detect_shell() { printf 'sh\n'; }
	_sys_py() {
		if [ "${1:-}" = "lifecycle" ] && [ "${2:-}" = "env-components" ]; then
			printf 'setup\nshell\nvault\neditors\nprofile\n'
			return 0
		fi
		return 1
	}

	_order="${_utmp}/order.log"
	: >| "${_order}"
	printf 'printf "MID_RC\\n" >> "%s"\n' "${_order}" >| "${_utmp}/mid.rc"
	for _rcf in .shrc .bashrc .zshrc .kshrc; do
		printf 'printf "RC_RELOADED\\n" >> "%s"\n' "${_order}" >| "${_utmp}/home/${_rcf}"
	done

	for _c in setup vault editors profile; do
		eval "update-${_c}() { [ \"\${_SHELL_DEFER_RELOAD:-0}\" = \"1\" ] || return 1; printf 'COMP:${_c}\\n' >> '${_order}'; }"
	done
	eval "update-shell() {
		[ \"\${_SHELL_DEFER_RELOAD:-0}\" = \"1\" ] || return 1
		printf 'COMP:shell\\n' >> '${_order}'
		exec 3<&-
		. '${_utmp}/mid.rc'
		_SHELL_RELOAD_PENDING=1
	}"

	unset _SHELL_DEFER_RELOAD _SHELL_RELOAD_PENDING
	HOME="${_utmp}/home" update-environment
	[ -z "${_SHELL_RELOAD_PENDING+x}" ] || _fail "update-environment did not unset _SHELL_RELOAD_PENDING"
	[ "${_SHELL_DEFER_RELOAD:-}" = "0" ] || _fail "update-environment did not restore _SHELL_DEFER_RELOAD"

	_expected="${_utmp}/expected.log"
	printf 'COMP:setup\nCOMP:shell\nMID_RC\nCOMP:vault\nCOMP:editors\nCOMP:profile\nRC_RELOADED\n' >| "${_expected}"
	[ "$(cat "${_expected}")" = "$(cat "${_order}")" ] || {
		printf 'FAIL: update-environment order/reload mismatch\n' >&2
		printf '%s\n' '--- expected ---' >&2
		cat "${_expected}" >&2
		printf '%s\n' '--- got ---' >&2
		cat "${_order}" >&2
		exit 1
	}
)

printf 'OK: test-system.sh\n'
