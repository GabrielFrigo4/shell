# ----------------------------------------------------------------
# Library: VCS & General Utilities Dispatcher
# ----------------------------------------------------------------

### ================================
### FUNCTIONS SUBMODULE LOADER
### ================================
_shell_load_functions_module() {
	_fmod="${1:-}"
	[ -n "${_fmod}" ] || return 1
	if [ -n "${SHELL_REPO_DIR:-}" ] && [ -f "${SHELL_REPO_DIR}/library/functions/${_fmod}" ]; then
		. "${SHELL_REPO_DIR}/library/functions/${_fmod}"
	elif [ -f "${HOME}/.local/share/shell/library/functions/${_fmod}" ]; then
		. "${HOME}/.local/share/shell/library/functions/${_fmod}"
	elif [ -f "${HOME}/.config/shell/library/functions/${_fmod}" ]; then
		. "${HOME}/.config/shell/library/functions/${_fmod}"
	elif [ -f "${HOME}/.shell/library/functions/${_fmod}" ]; then
		. "${HOME}/.shell/library/functions/${_fmod}"
	elif [ -f "/usr/local/share/shell/library/functions/${_fmod}" ]; then
		. "/usr/local/share/shell/library/functions/${_fmod}"
	elif [ -f "./library/functions/${_fmod}" ]; then
		. "./library/functions/${_fmod}"
	else
		unset _fmod
		return 1
	fi
	unset _fmod
}

_shell_load_functions_module "utils.sh" || true

### ================================
### LAZY GIT MODULE
### ================================
unset _SHELL_FUNCTIONS_GIT_LOADED _SHELL_FUNCTIONS_ARCHIVE_LOADED _SHELL_FUNCTIONS_AGY_EXPORT_LOADED 2> "/dev/null" || true

_shell_load_functions_git() {
	[ -n "${_SHELL_FUNCTIONS_GIT_LOADED:-}" ] && return 0
	_shell_load_functions_module "git.sh" && _SHELL_FUNCTIONS_GIT_LOADED=1
}

_git_pull_resilient() { _shell_load_functions_git && _git_pull_resilient "$@"; }
_git_push_resilient() { _shell_load_functions_git && _git_push_resilient "$@"; }
_got_pull_resilient() { _shell_load_functions_git && _got_pull_resilient "$@"; }
_got_push_resilient() { _shell_load_functions_git && _got_push_resilient "$@"; }
update-git() { _shell_load_functions_git && update-git "$@"; }
push-git()   { _shell_load_functions_git && push-git "$@"; }
vcs-status() { _shell_load_functions_git && vcs-status "$@"; }
vcs-diff()   { _shell_load_functions_git && vcs-diff "$@"; }
vcs-log()    { _shell_load_functions_git && vcs-log "$@"; }
vcs-commit() { _shell_load_functions_git && vcs-commit "$@"; }
vcs-pull()   { _shell_load_functions_git && vcs-pull "$@"; }
vcs-push()   { _shell_load_functions_git && vcs-push "$@"; }
vcs-branch() { _shell_load_functions_git && vcs-branch "$@"; }
vcs-switch() { _shell_load_functions_git && vcs-switch "$@"; }
vcs-add()    { _shell_load_functions_git && vcs-add "$@"; }
vcs-revert() { _shell_load_functions_git && vcs-revert "$@"; }
got-init()   { _shell_load_functions_git && got-init "$@"; }

alias plgit="update-git"
alias upgit="update-git"
alias pull-git="update-git"
alias psgit="push-git"

### ================================
### LAZY ARCHIVE MODULE
### ================================
_shell_load_functions_archive() {
	[ -n "${_SHELL_FUNCTIONS_ARCHIVE_LOADED:-}" ] && return 0
	_shell_load_functions_module "archive.sh" && _SHELL_FUNCTIONS_ARCHIVE_LOADED=1
}

make-archive()    { _shell_load_functions_archive && make-archive "$@"; }
extract-archive() { _shell_load_functions_archive && extract-archive "$@"; }

### ================================
### LAZY ANTIGRAVITY EXPORT
### ================================
_shell_load_functions_agy_export() {
	[ -n "${_SHELL_FUNCTIONS_AGY_EXPORT_LOADED:-}" ] && return 0
	_shell_load_functions_module "agy-export.sh" && _SHELL_FUNCTIONS_AGY_EXPORT_LOADED=1
}

agy-export() { _shell_load_functions_agy_export && agy-export "$@"; }

alias agye="agy-export"
alias agy-exp="agy-export"
