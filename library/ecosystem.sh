# ----------------------------------------------------------------
# Library: Ecosystem Updaters & Maintenance Dispatcher
# ----------------------------------------------------------------

### ================================
### ECOSYSTEM SUBMODULE LOADER
### ================================
unset _SHELL_ECO_SETUP_LOADED _SHELL_ECO_SHELL_LOADED _SHELL_ECO_PROFILE_LOADED _SHELL_ECO_VAULT_LOADED _SHELL_ECO_EDITORS_LOADED 2> "/dev/null" || true

_shell_load_ecosystem_module() {
	_emod="${1:-}"
	[ -n "${_emod}" ] || return 1
	if [ -n "${SHELL_REPO_DIR:-}" ] && [ -f "${SHELL_REPO_DIR}/library/ecosystem/${_emod}" ]; then
		. "${SHELL_REPO_DIR}/library/ecosystem/${_emod}"
	elif [ -f "${HOME}/.local/share/shell/library/ecosystem/${_emod}" ]; then
		. "${HOME}/.local/share/shell/library/ecosystem/${_emod}"
	elif [ -f "${HOME}/.config/shell/library/ecosystem/${_emod}" ]; then
		. "${HOME}/.config/shell/library/ecosystem/${_emod}"
	elif [ -f "${HOME}/.shell/library/ecosystem/${_emod}" ]; then
		. "${HOME}/.shell/library/ecosystem/${_emod}"
	elif [ -f "/usr/local/share/shell/library/ecosystem/${_emod}" ]; then
		. "/usr/local/share/shell/library/ecosystem/${_emod}"
	elif [ -f "./library/ecosystem/${_emod}" ]; then
		. "./library/ecosystem/${_emod}"
	else
		unset _emod
		return 1
	fi
	unset _emod
}

### ================================
### LAZY ECOSYSTEM MODULES
### ================================
_shell_load_eco_setup()   { [ -n "${_SHELL_ECO_SETUP_LOADED:-}" ] && return 0; _shell_load_ecosystem_module "setup.sh" && _SHELL_ECO_SETUP_LOADED=1; }
_shell_load_eco_shell()   { [ -n "${_SHELL_ECO_SHELL_LOADED:-}" ] && return 0; _shell_load_ecosystem_module "shell.sh" && _SHELL_ECO_SHELL_LOADED=1; }
_shell_load_eco_profile() { [ -n "${_SHELL_ECO_PROFILE_LOADED:-}" ] && return 0; _shell_load_ecosystem_module "profile.sh" && _SHELL_ECO_PROFILE_LOADED=1; }
_shell_load_eco_vault()   { [ -n "${_SHELL_ECO_VAULT_LOADED:-}" ] && return 0; _shell_load_ecosystem_module "vault.sh" && _SHELL_ECO_VAULT_LOADED=1; }
_shell_load_eco_editors() { [ -n "${_SHELL_ECO_EDITORS_LOADED:-}" ] && return 0; _shell_load_ecosystem_module "editors.sh" && _SHELL_ECO_EDITORS_LOADED=1; }

update-setup()       { _shell_load_eco_setup && update-setup "$@"; }
setup-run()          { _shell_load_eco_setup && setup-run "$@"; }
update-shell()       { _shell_load_eco_shell && update-shell "$@"; }
reinstall-shell()    { _shell_load_eco_shell && reinstall-shell "$@"; }
bench-shell()        { _shell_load_eco_shell && bench-shell "$@"; }
update-profile()     { _shell_load_eco_profile && update-profile "$@"; }
sync-extensions()    { _shell_load_eco_profile && sync-extensions "$@"; }
profile-run()        { _shell_load_eco_profile && profile-run "$@"; }
vault-run()          { _shell_load_eco_vault && vault-run "$@"; }
update-editors()     { _shell_load_eco_editors && update-editors "$@"; }
update-emacs-modes() { _shell_load_eco_editors && update-emacs-modes "$@"; }

alias upstp="update-setup"
alias upsetup="update-setup"
alias setup="setup-run"
alias stp="setup-run"
alias update-extensions="sync-extensions"
alias upext="sync-extensions"
alias profile="profile-run"
alias prfl="profile-run"
alias vault="vault-run"
alias vlt="vault-run"
