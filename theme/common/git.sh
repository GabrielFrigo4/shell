### ================================
### GIT AND VERSION CONTROL ENGINE
### ================================

_git_branch() {
	_branch=""
	_is_dirty=""
	local _dir="${PWD}"
	local _git_root=""
	local _got_root=""
	local _prev_dir=""
	local _gitdir=""
	local _head=""

	while [ -n "${_dir}" ]; do
		if [ -d "${_dir}/.git" ]; then
			_git_root="${_dir}/.git"
			break
		elif [ -f "${_dir}/.git" ]; then
			read -r _gitdir < "${_dir}/.git" 2> "/dev/null" || true
			case "${_gitdir}" in
				gitdir:\ *) _git_root="${_gitdir#gitdir: }" ;;
			esac
			case "${_git_root}" in
				/*|[a-zA-Z]:*) ;;
				*)            _git_root="${_dir}/${_git_root}" ;;
			esac
			break
		elif [ -d "${_dir}/.got" ]; then
			_got_root="${_dir}/.got"
			break
		fi
		case "${_dir}" in
			/|"${HOME}"/..|//*|[a-zA-Z]:|[a-zA-Z]:/|/[a-zA-Z]) break ;;
			*/*)
				_prev_dir="${_dir}"
				_dir="${_dir%/*}"
				[ -z "${_dir}" ] || [ "${_dir}" = "${_prev_dir}" ] && break
				;;
			*) break ;;
		esac
	done

	if [ -n "${_git_root}" ]; then
		if [ -f "${_git_root}/HEAD" ]; then
			read -r _head < "${_git_root}/HEAD" 2> "/dev/null" || true
			case "${_head}" in
				"ref: refs/heads/"*) _branch="${_head#ref: refs/heads/}" ;;
				"ref: "*)            _branch="${_head#ref: }" ;;
				*)
					_branch="${_head%${_head#???????}}"
					if [ -z "${_branch}" ]; then
						_branch="$(command git rev-parse --short HEAD 2> "/dev/null" || true)"
					fi
					;;
			esac
		fi
		if [ -n "${_branch}" ]; then
			if [ -n "$(GIT_OPTIONAL_LOCKS=0 command git status --porcelain=v1 -uno --ignore-submodules=dirty 2> "/dev/null")" ]; then
				_is_dirty="*"
			fi
		fi
	elif [ -n "${_got_root}" ]; then
		if [ -f "${_got_root}/head-ref" ]; then
			read -r _head < "${_got_root}/head-ref" 2> "/dev/null" || true
			case "${_head}" in
				"refs/heads/"*)   _branch="${_head#refs/heads/}" ;;
				"refs/remotes/"*) _branch="${_head#refs/remotes/}" ;;
				*)                _branch="${_head}" ;;
			esac
		fi
		if [ -z "${_branch}" ] && command -v got > "/dev/null" 2>&1; then
			_branch="$(command got info 2> "/dev/null" | command awk '/work tree branch( reference)?:/ {sub(/^refs\/heads\//, "", $NF); print $NF; exit}')"
		fi
		if [ -n "${_branch}" ] && command -v got > "/dev/null" 2>&1; then
			if command got status 2> "/dev/null" | command grep -Eq '^[MADRC!~]'; then
				_is_dirty="*"
			fi
		fi
	fi
}
