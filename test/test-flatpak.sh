#!/usr/bin/env sh
# ----------------------------------------------------------------
# Test: Flatpak Scope Separation & Root Elevation Guard
# ----------------------------------------------------------------
set -eu

_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
_TMP="$(mktemp -d)"
trap 'rm -rf "${_TMP}"' EXIT

_MOCK_BIN="${_TMP}/bin"
_LOG="${_TMP}/calls.log"
_XDG_LOG="${_TMP}/xdg.log"
_SYS_REFS="${_TMP}/sys.refs"
_USR_REFS="${_TMP}/usr.refs"
_FAIL_SCOPE="${_TMP}/fail.scope"
mkdir -p "${_MOCK_BIN}"

cat > "${_MOCK_BIN}/flatpak" <<'EOF'
#!/usr/bin/env sh
set -eu
_ctx="${_MOCK_CTX:-USER}"
printf '%s:flatpak' "${_ctx}" >> "${_MOCK_LOG}"
for _a in "$@"; do
	printf ' %s' "${_a}" >> "${_MOCK_LOG}"
done
printf '\n' >> "${_MOCK_LOG}"
if [ "${_ctx}" = "ROOT" ]; then
	printf '%s\n' "${XDG_DATA_DIRS:-}" >> "${_MOCK_XDG_LOG}"
fi
if [ "${1:-}" = "list" ]; then
	if [ "${2:-}" = "--system" ]; then
		cat "${_MOCK_SYS_REFS}" 2> "/dev/null" || true
		exit 0
	fi
	if [ "${2:-}" = "--user" ]; then
		cat "${_MOCK_USR_REFS}" 2> "/dev/null" || true
		exit 0
	fi
fi
_fail="$(cat "${_MOCK_FAIL_SCOPE}" 2> "/dev/null" || true)"
if [ -n "${_fail}" ]; then
	for _a in "$@"; do
		if [ "${_a}" = "update" ]; then
			for _b in "$@"; do
				if [ "${_b}" = "${_fail}" ]; then
					exit 1
				fi
			done
		fi
	done
fi
exit 0
EOF
chmod 0755 "${_MOCK_BIN}/flatpak"

_reset_mock() {
	: > "${_LOG}"
	: > "${_XDG_LOG}"
	: > "${_SYS_REFS}"
	: > "${_USR_REFS}"
	: > "${_FAIL_SCOPE}"
}

_assert_log_has() {
	grep -Fxq -e "$1" "${_LOG}" || {
		printf 'FAIL: expected line missing from log: %s\n--- LOG ---\n' "$1" >&2
		cat "${_LOG}" >&2
		exit 1
	}
}

_assert_log_not_has() {
	if grep -Eq -e "$1" "${_LOG}"; then
		printf 'FAIL: unexpected pattern matched log: %s\n--- LOG ---\n' "$1" >&2
		cat "${_LOG}" >&2
		exit 1
	fi
}

export _MOCK_LOG="${_LOG}" _MOCK_XDG_LOG="${_XDG_LOG}" _MOCK_SYS_REFS="${_SYS_REFS}" _MOCK_USR_REFS="${_USR_REFS}" _MOCK_FAIL_SCOPE="${_FAIL_SCOPE}"
export SHELL_REPO_DIR="${_ROOT}"
PATH="${_MOCK_BIN}:${PATH}"
export PATH

. "${_ROOT}/core/ui.sh"
. "${_ROOT}/library/system/packages.sh"

_as_root() {
	_MOCK_CTX="ROOT" "$@"
}

_reset_mock
printf 'app/org.gimp.GIMP/x86_64/stable\n' > "${_SYS_REFS}"
printf 'app/org.mozilla.firefox/x86_64/stable\n' > "${_USR_REFS}"
(unset XDG_DATA_DIRS; update-flatpak) > "/dev/null" 2>&1
_assert_log_has "ROOT:flatpak --system update --assumeyes --noninteractive"
_assert_log_has "ROOT:flatpak --system uninstall --unused --assumeyes --noninteractive"
_assert_log_has "USER:flatpak --user update --assumeyes --noninteractive"
_assert_log_has "USER:flatpak --user uninstall --unused --assumeyes --noninteractive"
_assert_log_not_has "^ROOT:flatpak --user"
_assert_log_not_has "^USER:flatpak --system (update|uninstall)"
grep -Fxq -e "/usr/local/share:/usr/share:/var/lib/flatpak/exports/share" "${_XDG_LOG}" || {
	printf 'FAIL: missing Flatpak export dir in XDG_DATA_DIRS\n' >&2
	cat "${_XDG_LOG}" >&2
	exit 1
}

_reset_mock
printf 'app/org.gimp.GIMP/x86_64/stable\n' > "${_SYS_REFS}"
(XDG_DATA_DIRS="/usr/share:/var/lib/flatpak/exports/share"; export XDG_DATA_DIRS; update-flatpak --system --noninteractive) > "/dev/null" 2>&1
_assert_log_has "ROOT:flatpak update --assumeyes --system --noninteractive"
_assert_log_not_has "--noninteractive .*--noninteractive"
grep -Fxq -e "/usr/share:/var/lib/flatpak/exports/share" "${_XDG_LOG}" || {
	printf 'FAIL: duplicated Flatpak export dir in XDG_DATA_DIRS\n' >&2
	cat "${_XDG_LOG}" >&2
	exit 1
}

_reset_mock
printf 'app/org.mozilla.firefox/x86_64/stable\n' > "${_USR_REFS}"
update-flatpak > "/dev/null" 2>&1
_assert_log_has "USER:flatpak --user update --assumeyes --noninteractive"
_assert_log_has "USER:flatpak --user uninstall --unused --assumeyes --noninteractive"
_assert_log_not_has "^ROOT:"
_assert_log_not_has "--system (update|uninstall)"

_reset_mock
printf 'app/org.gimp.GIMP/x86_64/stable\n' > "${_SYS_REFS}"
update-flatpak > "/dev/null" 2>&1
_assert_log_has "ROOT:flatpak --system update --assumeyes --noninteractive"
_assert_log_has "ROOT:flatpak --system uninstall --unused --assumeyes --noninteractive"
_assert_log_not_has "--user (update|uninstall)"

_reset_mock
update-flatpak > "/dev/null" 2>&1
_assert_log_not_has "(update|uninstall)"

_reset_mock
printf 'app/org.gimp.GIMP/x86_64/stable\n' > "${_SYS_REFS}"
printf 'app/org.mozilla.firefox/x86_64/stable\n' > "${_USR_REFS}"
update-flatpak --user > "/dev/null" 2>&1
_assert_log_has "USER:flatpak update --assumeyes --user --noninteractive"
_assert_log_has "USER:flatpak --user uninstall --unused --assumeyes --noninteractive"
_assert_log_not_has "^ROOT:"

_reset_mock
printf 'app/org.gimp.GIMP/x86_64/stable\n' > "${_SYS_REFS}"
printf 'app/org.mozilla.firefox/x86_64/stable\n' > "${_USR_REFS}"
update-flatpak --system > "/dev/null" 2>&1
_assert_log_has "ROOT:flatpak update --assumeyes --system --noninteractive"
_assert_log_has "ROOT:flatpak --system uninstall --unused --assumeyes --noninteractive"
_assert_log_not_has "--user (update|uninstall)"

_reset_mock
printf 'app/org.gimp.GIMP/x86_64/stable\n' > "${_SYS_REFS}"
printf 'app/org.mozilla.firefox/x86_64/stable\n' > "${_USR_REFS}"
printf '%s\n' "--system" > "${_FAIL_SCOPE}"
_rc=0
update-flatpak > "/dev/null" 2>&1 || _rc=$?
[ "${_rc}" -ne 0 ] || { printf 'FAIL: update-flatpak must propagate --system failure\n' >&2; exit 1; }
_assert_log_has "USER:flatpak --user update --assumeyes --noninteractive"

_reset_mock
printf 'runtime/org.freedesktop.Platform/x86_64/stable\n' > "${_SYS_REFS}"
printf 'runtime/org.gtk.Gtk3theme.adw-gtk3/x86_64/stable\n' > "${_USR_REFS}"
_flatpak_prune_unused
_assert_log_has "ROOT:flatpak --system uninstall --unused --assumeyes --noninteractive"
_assert_log_has "USER:flatpak --user uninstall --unused --assumeyes --noninteractive"
_assert_log_not_has "^ROOT:flatpak --user"

_reset_mock
_empty_bin="${_TMP}/empty_bin"
mkdir -p "${_empty_bin}"
_rc=0
(PATH="${_empty_bin}"; update-flatpak > "/dev/null" 2>&1) || _rc=$?
[ "${_rc}" -eq 127 ] || { printf 'FAIL: missing flatpak must return 127, got %s\n' "${_rc}" >&2; exit 1; }

printf 'OK: test-flatpak.sh\n'
