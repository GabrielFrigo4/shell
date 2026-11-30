# ----------------------------------------------------------------
# Library: Clean Working-Tree Archive Builder
# ----------------------------------------------------------------

### ================================
### FORMAT REGISTRY & HELPERS
### ================================
_mkar_print_help() {
	cat <<- 'EOF'
		Uso: make-archive [opções] [diretório]
		     mkar [opções] [diretório]
		     mkzip | mktar | mktgz | mktxz | mktbz2 | mktzst [opções] [diretório]
		     mktlz4 | mktbr | mktlz | mktlzma | mktlzo | mktZ | mktz [opções] [diretório]

		Empacota o estado atual de um diretório ignorando metadados .git e lixo de build.
		Em repositórios Git respeita .gitignore; fora de Git aplica filtro cirúrgico
		que preserva documentos, PDFs, imagens, mídias e diretórios de código.

		Opções:
		  -f, --format <fmt>     Formato: zip, tar, tgz, txz, tbz2, tzst, tlz4,
		                         tbr, tlz, tlzma, tlzo, tZ (padrão interativo: menu;
		                         não-interativo: zip)
		  -o, --output <caminho> Arquivo ou diretório de saída (padrão: ./<dir><ext>)
		  -x, --exclude <glob>   Exclusão extra pontual (pode repetir)
		  -i, --include <glob>   Inclusão extra pontual mesmo se ignorado (pode repetir)
		  -a, --all              Ignora filtros e inclui tudo exceto .git e auto-inclusão
		  -n, --dry-run          Lista arquivos selecionados sem gerar pacote
		  -q, --quiet            Reduz saída informativa no sucesso
		  -h, --help             Exibe esta ajuda
	EOF
}

_mkar_normalize_format() {
	case "$1" in
		zip|.zip) echo "zip" ;;
		tar|.tar) echo "tar" ;;
		tgz|tar.gz|.tar.gz|gz|gzip) echo "tgz" ;;
		txz|tar.xz|.tar.xz|xz) echo "txz" ;;
		tbz2|tar.bz2|.tar.bz2|bz2|bzip2) echo "tbz2" ;;
		tzst|tar.zst|.tar.zst|zst|zstd) echo "tzst" ;;
		tlz4|tar.lz4|.tar.lz4|lz4) echo "tlz4" ;;
		tbr|tar.br|.tar.br|br|brotli) echo "tbr" ;;
		tlz|tar.lz|.tar.lz|lz|lzip) echo "tlz" ;;
		tlzma|tar.lzma|.tar.lzma|lzma) echo "tlzma" ;;
		tlzo|tar.lzo|.tar.lzo|lzo|lzop) echo "tlzo" ;;
		tZ|tz|tar.Z|.tar.Z|Z|compress) echo "tZ" ;;
		*) return 1 ;;
	esac
}

_mkar_format_extension() {
	case "$1" in
		zip) echo ".zip" ;;
		tar) echo ".tar" ;;
		tgz) echo ".tar.gz" ;;
		txz) echo ".tar.xz" ;;
		tbz2) echo ".tar.bz2" ;;
		tzst) echo ".tar.zst" ;;
		tlz4) echo ".tar.lz4" ;;
		tbr) echo ".tar.br" ;;
		tlz) echo ".tar.lz" ;;
		tlzma) echo ".tar.lzma" ;;
		tlzo) echo ".tar.lzo" ;;
		tZ) echo ".tar.Z" ;;
		*) return 1 ;;
	esac
}

_mkar_infer_format_from_path() {
	case "$1" in
		*.tar.gz|*.tgz) echo "tgz" ;;
		*.tar.xz|*.txz) echo "txz" ;;
		*.tar.bz2|*.tbz2) echo "tbz2" ;;
		*.tar.zst|*.tzst) echo "tzst" ;;
		*.tar.lz4|*.tlz4) echo "tlz4" ;;
		*.tar.br|*.tbr) echo "tbr" ;;
		*.tar.lz|*.tlz) echo "tlz" ;;
		*.tar.lzma) echo "tlzma" ;;
		*.tar.lzo|*.tlzo) echo "tlzo" ;;
		*.tar.Z) echo "tZ" ;;
		*.tar) echo "tar" ;;
		*.zip) echo "zip" ;;
		*) return 1 ;;
	esac
}

_mkar_prompt_format() {
	local _selection="" _resolved=""
	if [ ! -t 0 ] || [ ! -t 1 ]; then
		echo "zip"
		return 0
	fi

	_ui_step "Escolha o formato do arquivo (Enter = 0):" >&2
	printf '  [0]  zip (.zip) [padrão]\n' >&2
	printf '  [1]  tar (.tar)\n' >&2
	printf '  [2]  tar.gz (.tar.gz)\n' >&2
	printf '  [3]  tar.xz (.tar.xz)\n' >&2
	printf '  [4]  tar.bz2 (.tar.bz2)\n' >&2
	printf '  [5]  tar.zst (.tar.zst)\n' >&2
	printf '  [6]  tar.lz4 (.tar.lz4)\n' >&2
	printf '  [7]  tar.br (.tar.br)\n' >&2
	printf '  [8]  tar.lz (.tar.lz)\n' >&2
	printf '  [9]  tar.lzma (.tar.lzma)\n' >&2
	printf '  [10] tar.lzo (.tar.lzo)\n' >&2
	printf '  [11] tar.Z (.tar.Z)\n' >&2
	printf 'Formato [0]: ' >&2

	if ! IFS= read -r _selection; then
		echo ""
		return 1
	fi

	case "${_selection}" in
		""|0) echo "zip"; return 0 ;;
		1) echo "tar"; return 0 ;;
		2) echo "tgz"; return 0 ;;
		3) echo "txz"; return 0 ;;
		4) echo "tbz2"; return 0 ;;
		5) echo "tzst"; return 0 ;;
		6) echo "tlz4"; return 0 ;;
		7) echo "tbr"; return 0 ;;
		8) echo "tlz"; return 0 ;;
		9) echo "tlzma"; return 0 ;;
		10) echo "tlzo"; return 0 ;;
		11) echo "tZ"; return 0 ;;
	esac

	if _resolved="$(_mkar_normalize_format "${_selection}")"; then
		echo "${_resolved}"
		return 0
	fi

	_ui_err "Formato inválido: '${_selection}'"
	return 1
}

### ================================
### PATH FILTERING & COLLECTION
### ================================
_mkar_is_git_metadata() {
	case "$1" in
		.git|.git/*|*/.git|*/.git/*) return 0 ;;
		*) return 1 ;;
	esac
}

_mkar_matches_glob() {
	local _relative_path="$1" _pattern="$2" _clean_pattern _base_name
	_clean_pattern="${_pattern#./}"
	_clean_pattern="${_clean_pattern%/}"
	[ -n "${_clean_pattern}" ] || return 1
	_base_name="${_relative_path##*/}"

	case "${_relative_path}" in
		${_clean_pattern}|${_clean_pattern}/*|*/${_clean_pattern}|*/${_clean_pattern}/*) return 0 ;;
	esac
	case "${_base_name}" in
		${_clean_pattern}) return 0 ;;
	esac
	return 1
}

_mkar_matches_pattern_file() {
	local _relative_path="$1" _pattern_file="$2" _pattern=""
	[ -s "${_pattern_file}" ] || return 1
	while IFS= read -r _pattern || [ -n "${_pattern}" ]; do
		[ -n "${_pattern}" ] || continue
		if _mkar_matches_glob "${_relative_path}" "${_pattern}"; then
			return 0
		fi
	done < "${_pattern_file}"
	return 1
}

_mkar_is_default_ignored() {
	local _relative_path="$1" _base_name="${1##*/}"
	case "/${_relative_path}/" in
		*/.git/*|*/.svn/*|*/.hg/*|*/.bzr/*|*/_darcs/*|*/.fossil-settings/*) return 0 ;;
		*/__pycache__/*|*/.pytest_cache/*|*/.mypy_cache/*|*/.ruff_cache/*) return 0 ;;
		*/.tox/*|*/.nox/*|*/.cache/*|*/.parcel-cache/*|*/.eslintcache/*) return 0 ;;
		*/node_modules/*|*/.venv/*|*/venv/*|*/.direnv/*) return 0 ;;
		*/.build/*|*/CMakeFiles/*|*/.cmake/*|*/.gradle/*|*/.next/*|*/.nuxt/*) return 0 ;;
		*/.turbo/*|*/.svelte-kit/*|*/.angular/*|*/.vite/*|*/.output/*) return 0 ;;
		*/zig-cache/*|*/.zig-cache/*|*/zig-out/*|*/DerivedData/*|*/.dart_tool/*) return 0 ;;
		*/.eggs/*|*.egg-info/*|*/.vs/*|*.dSYM/*) return 0 ;;
	esac

	case "${_base_name}" in
		.git|.DS_Store|Thumbs.db|Desktop.ini) return 0 ;;
		*.swp|*.swo|*~|*.tmp|*.bak|*.orig|*.rej) return 0 ;;
		*.o|*.obj|*.a|*.lib|*.so|*.so.*|*.dylib|*.dll|*.exe|*.pdb|*.ilk|*.exp) return 0 ;;
		*.pyc|*.pyo|*.pyd|*.class|*.beam|*.elc|*.hi|*.cmi|*.cmo|*.cmx|*.rlib|*.rmeta) return 0 ;;
		*.suo|*.user|*.core|core.*) return 0 ;;
	esac
	return 1
}

_mkar_emit_git_tree() {
	local _directory="$1" _prefix="$2" _entry="" _full_path=""
	command git -C "${_directory}" -c core.quotePath=false ls-files --cached --others --exclude-standard 2> "/dev/null" | while IFS= read -r _entry || [ -n "${_entry}" ]; do
		[ -n "${_entry}" ] || continue
		_full_path="${_directory}/${_entry}"
		if [ -L "${_full_path}" ] || [ -f "${_full_path}" ]; then
			printf '%s%s\n' "${_prefix}" "${_entry}"
		elif [ -d "${_full_path}" ] && [ -e "${_full_path}/.git" ]; then
			_mkar_emit_git_tree "${_full_path}" "${_prefix}${_entry}/"
		fi
	done
}

_mkar_collect_files() {
	local _target_abs="$1" _target_base="$2" _self_relative="$3" _include_all="$4"
	local _exclude_file="$5" _include_file="$6" _raw_list="$7" _final_list="$8"
	local _is_git_repo=0 _candidate="" _ignored_entry="" _full_candidate=""

	: > "${_raw_list}"
	: > "${_final_list}"

	if [ "${_include_all}" -eq 0 ] && command -v git > "/dev/null" 2>&1; then
		if command git -C "${_target_abs}" rev-parse --is-inside-work-tree > "/dev/null" 2>&1; then
			_is_git_repo=1
		fi
	fi

	if [ "${_is_git_repo}" -eq 1 ]; then
		_mkar_emit_git_tree "${_target_abs}" "" > "${_raw_list}"
		if [ -s "${_include_file}" ]; then
			command git -C "${_target_abs}" -c core.quotePath=false ls-files --others --ignored --exclude-standard 2> "/dev/null" | while IFS= read -r _ignored_entry || [ -n "${_ignored_entry}" ]; do
				[ -n "${_ignored_entry}" ] || continue
				_full_candidate="${_target_abs}/${_ignored_entry}"
				if [ -L "${_full_candidate}" ] || [ -f "${_full_candidate}" ]; then
					if _mkar_matches_pattern_file "${_ignored_entry}" "${_include_file}"; then
						printf '%s\n' "${_ignored_entry}"
					fi
				fi
			done >> "${_raw_list}"
		fi
	elif [ "${_include_all}" -eq 1 ] || [ -s "${_include_file}" ]; then
		(
			cd -- "${_target_abs}" || exit 1
			command find . \( -name .git -prune \) -o \( -type f -o -type l \) -print 2> "/dev/null"
		) | while IFS= read -r _candidate || [ -n "${_candidate}" ]; do
			_candidate="${_candidate#./}"
			[ -n "${_candidate}" ] || continue
			if [ "${_include_all}" -eq 1 ]; then
				printf '%s\n' "${_candidate}"
			elif _mkar_matches_pattern_file "${_candidate}" "${_include_file}"; then
				printf '%s\n' "${_candidate}"
			elif ! _mkar_is_default_ignored "${_candidate}"; then
				printf '%s\n' "${_candidate}"
			fi
		done > "${_raw_list}"
	else
		(
			cd -- "${_target_abs}" || exit 1
			command find . \( \
				-name .git -o -name .svn -o -name .hg -o -name .bzr -o -name _darcs -o \
				-name __pycache__ -o -name .pytest_cache -o -name .mypy_cache -o -name .ruff_cache -o \
				-name .tox -o -name .nox -o -name .cache -o -name node_modules -o \
				-name .venv -o -name venv -o -name .direnv -o -name .build -o \
				-name CMakeFiles -o -name .gradle -o -name .next -o -name .nuxt -o \
				-name .turbo -o -name .svelte-kit -o -name .angular -o -name .vite -o \
				-name .output -o -name zig-cache -o -name .zig-cache -o -name zig-out -o \
				-name DerivedData -o -name .dart_tool -o -name .vs \
			\) -prune -o \( -type f -o -type l \) -print 2> "/dev/null"
		) | while IFS= read -r _candidate || [ -n "${_candidate}" ]; do
			_candidate="${_candidate#./}"
			[ -n "${_candidate}" ] || continue
			if ! _mkar_is_default_ignored "${_candidate}"; then
				printf '%s\n' "${_candidate}"
			fi
		done > "${_raw_list}"
	fi

	LC_ALL=C command sort -u "${_raw_list}" | while IFS= read -r _candidate || [ -n "${_candidate}" ]; do
		[ -n "${_candidate}" ] || continue
		_mkar_is_git_metadata "${_candidate}" && continue
		if [ -n "${_self_relative}" ] && [ "${_candidate}" = "${_self_relative}" ]; then
			continue
		fi
		if _mkar_matches_pattern_file "${_candidate}" "${_exclude_file}"; then
			continue
		fi
		_full_candidate="${_target_abs}/${_candidate}"
		if [ -L "${_full_candidate}" ] || [ -f "${_full_candidate}" ]; then
			printf '%s/%s\n' "${_target_base}" "${_candidate}"
		fi
	done > "${_final_list}"
}

### ================================
### ARCHIVE & COMPRESSION FALLBACKS
### ================================
_mkar_is_nonempty() {
	[ -f "$1" ] && [ -s "$1" ]
}

_mkar_list_has_non_ascii() {
	LC_ALL=C command grep -q '[^ -~]' "$1" 2> "/dev/null"
}

_mkar_find_sevenzip() {
	if command -v 7zz > "/dev/null" 2>&1; then
		echo "7zz"
	elif command -v 7z > "/dev/null" 2>&1; then
		echo "7z"
	elif command -v 7za > "/dev/null" 2>&1; then
		echo "7za"
	else
		return 1
	fi
}

_mkar_python_pack_zip() {
	local _target_parent="$1" _files_list="$2" _output_file="$3"
	command -v python3 > "/dev/null" 2>&1 || return 1
	PYTHONDONTWRITEBYTECODE=1 command python3 -c '
import os, stat, sys, time, zipfile

parent_dir, list_path, out_path = sys.argv[1], sys.argv[2], sys.argv[3]
with open(list_path, "r", encoding="utf-8") as handle:
    entries = [line.rstrip("\r\n") for line in handle if line.rstrip("\r\n")]

with zipfile.ZipFile(out_path, "w", compression=zipfile.ZIP_DEFLATED, allowZip64=True) as archive:
    for rel_path in entries:
        full_path = os.path.join(parent_dir, rel_path)
        st = os.lstat(full_path)
        mtime = time.localtime(max(st.st_mtime, 315532800))[:6]
        info = zipfile.ZipInfo(filename=rel_path.replace("\\", "/"), date_time=mtime)
        info.create_system = 3
        info.flag_bits |= 0x800
        info.external_attr = (st.st_mode & 0xFFFF) << 16
        if stat.S_ISLNK(st.st_mode):
            info.compress_type = zipfile.ZIP_STORED
            archive.writestr(info, os.readlink(full_path).encode("utf-8"))
        else:
            info.compress_type = zipfile.ZIP_DEFLATED
            with open(full_path, "rb") as src:
                archive.writestr(info, src.read())
' "${_target_parent}" "${_files_list}" "${_output_file}" 2> "/dev/null"
}

_mkar_python_pack_tar() {
	local _target_parent="$1" _files_list="$2" _output_file="$3"
	command -v python3 > "/dev/null" 2>&1 || return 1
	PYTHONDONTWRITEBYTECODE=1 command python3 -c '
import os, sys, tarfile

parent_dir, list_path, out_path = sys.argv[1], sys.argv[2], sys.argv[3]
with open(list_path, "r", encoding="utf-8") as handle:
    entries = [line.rstrip("\r\n") for line in handle if line.rstrip("\r\n")]

with tarfile.open(out_path, "w", format=tarfile.PAX_FORMAT) as archive:
    for rel_path in entries:
        full_path = os.path.join(parent_dir, rel_path)
        archive.add(full_path, arcname=rel_path.replace("\\", "/"), recursive=False)
' "${_target_parent}" "${_files_list}" "${_output_file}" 2> "/dev/null"
}

_mkar_python_compress() {
	local _format="$1" _input_tar="$2" _output_file="$3"
	command -v python3 > "/dev/null" 2>&1 || return 1
	PYTHONDONTWRITEBYTECODE=1 command python3 -c '
import bz2, ctypes, ctypes.util, gzip, lzma, shutil, sys

fmt, src_path, dst_path = sys.argv[1], sys.argv[2], sys.argv[3]

if fmt == "tgz":
    with open(src_path, "rb") as src, gzip.open(dst_path, "wb") as dst:
        shutil.copyfileobj(src, dst)
    sys.exit(0)

if fmt == "tbz2":
    with open(src_path, "rb") as src, bz2.open(dst_path, "wb") as dst:
        shutil.copyfileobj(src, dst)
    sys.exit(0)

if fmt == "txz":
    with open(src_path, "rb") as src, lzma.open(dst_path, "wb", format=lzma.FORMAT_XZ) as dst:
        shutil.copyfileobj(src, dst)
    sys.exit(0)

if fmt == "tlzma":
    with open(src_path, "rb") as src, lzma.open(dst_path, "wb", format=lzma.FORMAT_ALONE) as dst:
        shutil.copyfileobj(src, dst)
    sys.exit(0)

if fmt == "tbr":
    raw = open(src_path, "rb").read()
    for mod_name in ("brotli", "brotlicffi"):
        try:
            mod = __import__(mod_name)
            with open(dst_path, "wb") as dst:
                dst.write(mod.compress(raw))
            sys.exit(0)
        except Exception:
            pass
    sys.exit(1)

if fmt == "tzst":
    raw = open(src_path, "rb").read()
    try:
        from compression import zstd as std_zstd
        with open(dst_path, "wb") as dst:
            dst.write(std_zstd.compress(raw, level=3))
        sys.exit(0)
    except Exception:
        pass
    try:
        import zstandard
        with open(dst_path, "wb") as dst:
            dst.write(zstandard.ZstdCompressor(level=3).compress(raw))
        sys.exit(0)
    except Exception:
        pass
    try:
        lib_name = ctypes.util.find_library("zstd") or "libzstd.so.1"
        lib = ctypes.CDLL(lib_name)
        lib.ZSTD_compressBound.argtypes = [ctypes.c_size_t]
        lib.ZSTD_compressBound.restype = ctypes.c_size_t
        lib.ZSTD_compress.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_int]
        lib.ZSTD_compress.restype = ctypes.c_size_t
        lib.ZSTD_isError.argtypes = [ctypes.c_size_t]
        lib.ZSTD_isError.restype = ctypes.c_uint
        src_buf = ctypes.create_string_buffer(raw, len(raw))
        bound = lib.ZSTD_compressBound(len(raw))
        dst_buf = ctypes.create_string_buffer(bound)
        size = lib.ZSTD_compress(dst_buf, bound, src_buf, len(raw), 3)
        if not lib.ZSTD_isError(size):
            with open(dst_path, "wb") as dst:
                dst.write(dst_buf.raw[:size])
            sys.exit(0)
    except Exception:
        pass
    sys.exit(1)

if fmt == "tlz4":
    raw = open(src_path, "rb").read()
    try:
        import lz4.frame
        with open(dst_path, "wb") as dst:
            dst.write(lz4.frame.compress(raw))
        sys.exit(0)
    except Exception:
        pass
    try:
        lib_name = ctypes.util.find_library("lz4") or "liblz4.so.1"
        lib = ctypes.CDLL(lib_name)
        lib.LZ4F_compressFrameBound.argtypes = [ctypes.c_size_t, ctypes.c_void_p]
        lib.LZ4F_compressFrameBound.restype = ctypes.c_size_t
        lib.LZ4F_compressFrame.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p]
        lib.LZ4F_compressFrame.restype = ctypes.c_size_t
        lib.LZ4F_isError.argtypes = [ctypes.c_size_t]
        lib.LZ4F_isError.restype = ctypes.c_uint
        src_buf = ctypes.create_string_buffer(raw, len(raw))
        bound = lib.LZ4F_compressFrameBound(len(raw), None)
        dst_buf = ctypes.create_string_buffer(bound)
        size = lib.LZ4F_compressFrame(dst_buf, bound, src_buf, len(raw), None)
        if not lib.LZ4F_isError(size):
            with open(dst_path, "wb") as dst:
                dst.write(dst_buf.raw[:size])
            sys.exit(0)
    except Exception:
        pass
    sys.exit(1)

sys.exit(1)
' "${_format}" "${_input_tar}" "${_output_file}" 2> "/dev/null"
}

_mkar_try_infozip() {
	local _target_parent="$1" _files_list="$2" _output_file="$3"
	command -v zip > "/dev/null" 2>&1 || return 1
	command rm -f -- "${_output_file}"
	if (cd -- "${_target_parent}" && command zip -q -y -@ "${_output_file}" < "${_files_list}" > "/dev/null" 2>&1); then
		_mkar_is_nonempty "${_output_file}" && return 0
	fi
	command rm -f -- "${_output_file}"
	return 1
}

_mkar_pack_zip() {
	local _target_parent="$1" _files_list="$2" _output_file="$3" _sevenzip="" _has_unicode=0

	if _mkar_list_has_non_ascii "${_files_list}"; then
		_has_unicode=1
	fi

	if [ "${_has_unicode}" -eq 0 ]; then
		_mkar_try_infozip "${_target_parent}" "${_files_list}" "${_output_file}" && return 0
	fi

	if command -v bsdtar > "/dev/null" 2>&1; then
		command rm -f -- "${_output_file}"
		if (cd -- "${_target_parent}" && command bsdtar -a -n -T "${_files_list}" -cf "${_output_file}" 2> "/dev/null"); then
			_mkar_is_nonempty "${_output_file}" && return 0
		fi
	fi

	if command -v tar > "/dev/null" 2>&1; then
		case "$(command tar --version 2> "/dev/null" || true)" in
			*bsdtar*|*libarchive*)
				command rm -f -- "${_output_file}"
				if (cd -- "${_target_parent}" && command tar -a -n -T "${_files_list}" -cf "${_output_file}" 2> "/dev/null"); then
					_mkar_is_nonempty "${_output_file}" && return 0
				fi
				;;
		esac
	fi

	if _sevenzip="$(_mkar_find_sevenzip)"; then
		command rm -f -- "${_output_file}"
		if (cd -- "${_target_parent}" && command "${_sevenzip}" a -tzip -mcu=on -bb0 -bd "${_output_file}" "@${_files_list}" > "/dev/null" 2>&1); then
			_mkar_is_nonempty "${_output_file}" && return 0
		fi
	fi

	command rm -f -- "${_output_file}"
	if _mkar_python_pack_zip "${_target_parent}" "${_files_list}" "${_output_file}"; then
		_mkar_is_nonempty "${_output_file}" && return 0
	fi

	if [ "${_has_unicode}" -eq 1 ]; then
		_mkar_try_infozip "${_target_parent}" "${_files_list}" "${_output_file}" && return 0
	fi

	return 1
}

_mkar_pack_tar() {
	local _target_parent="$1" _files_list="$2" _output_file="$3" _sevenzip=""

	if command -v bsdtar > "/dev/null" 2>&1; then
		command rm -f -- "${_output_file}"
		if (cd -- "${_target_parent}" && command bsdtar -n -T "${_files_list}" -cf "${_output_file}" 2> "/dev/null"); then
			_mkar_is_nonempty "${_output_file}" && return 0
		fi
	fi

	if command -v gtar > "/dev/null" 2>&1; then
		command rm -f -- "${_output_file}"
		if (cd -- "${_target_parent}" && command gtar --no-recursion --verbatim-files-from -T "${_files_list}" -cf "${_output_file}" 2> "/dev/null"); then
			_mkar_is_nonempty "${_output_file}" && return 0
		fi
		command rm -f -- "${_output_file}"
		if (cd -- "${_target_parent}" && command gtar --no-recursion -T "${_files_list}" -cf "${_output_file}" 2> "/dev/null"); then
			_mkar_is_nonempty "${_output_file}" && return 0
		fi
	fi

	if command -v tar > "/dev/null" 2>&1; then
		command rm -f -- "${_output_file}"
		if (cd -- "${_target_parent}" && command tar --no-recursion --verbatim-files-from -T "${_files_list}" -cf "${_output_file}" 2> "/dev/null"); then
			_mkar_is_nonempty "${_output_file}" && return 0
		fi
		command rm -f -- "${_output_file}"
		if (cd -- "${_target_parent}" && command tar -n -T "${_files_list}" -cf "${_output_file}" 2> "/dev/null"); then
			_mkar_is_nonempty "${_output_file}" && return 0
		fi
		command rm -f -- "${_output_file}"
		if (cd -- "${_target_parent}" && command tar -T "${_files_list}" -cf "${_output_file}" 2> "/dev/null"); then
			_mkar_is_nonempty "${_output_file}" && return 0
		fi
		command rm -f -- "${_output_file}"
		if (cd -- "${_target_parent}" && command tar -I "${_files_list}" -cf "${_output_file}" 2> "/dev/null"); then
			_mkar_is_nonempty "${_output_file}" && return 0
		fi
	fi

	if _sevenzip="$(_mkar_find_sevenzip)"; then
		command rm -f -- "${_output_file}"
		if (cd -- "${_target_parent}" && command "${_sevenzip}" a -ttar -bb0 -bd "${_output_file}" "@${_files_list}" > "/dev/null" 2>&1); then
			_mkar_is_nonempty "${_output_file}" && return 0
		fi
	fi

	command rm -f -- "${_output_file}"
	if _mkar_python_pack_tar "${_target_parent}" "${_files_list}" "${_output_file}"; then
		_mkar_is_nonempty "${_output_file}" && return 0
	fi

	return 1
}

_mkar_try_stream_compressor() {
	local _input_tar="$1" _output_file="$2" _binary="$3"
	shift 3
	command -v "${_binary}" > "/dev/null" 2>&1 || return 1
	command rm -f -- "${_output_file}"
	if command "${_binary}" "$@" < "${_input_tar}" > "${_output_file}" 2> "/dev/null"; then
		_mkar_is_nonempty "${_output_file}" && return 0
	fi
	command rm -f -- "${_output_file}"
	return 1
}

_mkar_try_tar_native() {
	local _target_parent="$1" _files_list="$2" _output_file="$3" _flag="$4"
	if command -v bsdtar > "/dev/null" 2>&1; then
		command rm -f -- "${_output_file}"
		if (cd -- "${_target_parent}" && command bsdtar "${_flag}" -n -T "${_files_list}" -cf "${_output_file}" 2> "/dev/null"); then
			_mkar_is_nonempty "${_output_file}" && return 0
		fi
	fi
	if command -v tar > "/dev/null" 2>&1; then
		command rm -f -- "${_output_file}"
		if (cd -- "${_target_parent}" && command tar "${_flag}" --no-recursion --verbatim-files-from -T "${_files_list}" -cf "${_output_file}" 2> "/dev/null"); then
			_mkar_is_nonempty "${_output_file}" && return 0
		fi
		command rm -f -- "${_output_file}"
		if (cd -- "${_target_parent}" && command tar "${_flag}" -n -T "${_files_list}" -cf "${_output_file}" 2> "/dev/null"); then
			_mkar_is_nonempty "${_output_file}" && return 0
		fi
		command rm -f -- "${_output_file}"
		if (cd -- "${_target_parent}" && command tar "${_flag}" -I "${_files_list}" -cf "${_output_file}" 2> "/dev/null"); then
			_mkar_is_nonempty "${_output_file}" && return 0
		fi
	fi
	command rm -f -- "${_output_file}"
	return 1
}

_mkar_try_sevenzip_compress() {
	local _type="$1" _input_tar="$2" _output_file="$3" _sevenzip=""
	_sevenzip="$(_mkar_find_sevenzip)" || return 1
	command rm -f -- "${_output_file}"
	if command "${_sevenzip}" a "-t${_type}" -bb0 -bd "${_output_file}" "${_input_tar}" > "/dev/null" 2>&1; then
		_mkar_is_nonempty "${_output_file}" && return 0
	fi
	command rm -f -- "${_output_file}"
	return 1
}

_mkar_pack_tar_compressed() {
	local _format="$1" _target_parent="$2" _files_list="$3" _work_dir="$4" _output_file="$5"
	local _payload_tar="${_work_dir}/payload.tar"

	if _mkar_pack_tar "${_target_parent}" "${_files_list}" "${_payload_tar}"; then
		case "${_format}" in
			tgz)
				_mkar_try_stream_compressor "${_payload_tar}" "${_output_file}" pigz -c && return 0
				_mkar_try_stream_compressor "${_payload_tar}" "${_output_file}" gzip -c && return 0
				_mkar_try_sevenzip_compress gzip "${_payload_tar}" "${_output_file}" && return 0
				_mkar_python_compress tgz "${_payload_tar}" "${_output_file}" && _mkar_is_nonempty "${_output_file}" && return 0
				;;
			txz)
				_mkar_try_stream_compressor "${_payload_tar}" "${_output_file}" xz -T0 -c && return 0
				_mkar_try_stream_compressor "${_payload_tar}" "${_output_file}" xz -c && return 0
				_mkar_try_sevenzip_compress xz "${_payload_tar}" "${_output_file}" && return 0
				_mkar_python_compress txz "${_payload_tar}" "${_output_file}" && _mkar_is_nonempty "${_output_file}" && return 0
				;;
			tbz2)
				_mkar_try_stream_compressor "${_payload_tar}" "${_output_file}" pbzip2 -c && return 0
				_mkar_try_stream_compressor "${_payload_tar}" "${_output_file}" lbzip2 -c && return 0
				_mkar_try_stream_compressor "${_payload_tar}" "${_output_file}" bzip2 -c && return 0
				_mkar_try_sevenzip_compress bzip2 "${_payload_tar}" "${_output_file}" && return 0
				_mkar_python_compress tbz2 "${_payload_tar}" "${_output_file}" && _mkar_is_nonempty "${_output_file}" && return 0
				;;
			tzst)
				_mkar_try_stream_compressor "${_payload_tar}" "${_output_file}" zstd -T0 -q -c && return 0
				_mkar_try_stream_compressor "${_payload_tar}" "${_output_file}" zstd -q -c && return 0
				_mkar_try_sevenzip_compress zstd "${_payload_tar}" "${_output_file}" && return 0
				_mkar_python_compress tzst "${_payload_tar}" "${_output_file}" && _mkar_is_nonempty "${_output_file}" && return 0
				;;
			tlz4)
				_mkar_try_stream_compressor "${_payload_tar}" "${_output_file}" lz4 -q -c && return 0
				_mkar_try_stream_compressor "${_payload_tar}" "${_output_file}" lz4 -c && return 0
				_mkar_python_compress tlz4 "${_payload_tar}" "${_output_file}" && _mkar_is_nonempty "${_output_file}" && return 0
				;;
			tbr)
				_mkar_try_stream_compressor "${_payload_tar}" "${_output_file}" brotli -c && return 0
				_mkar_python_compress tbr "${_payload_tar}" "${_output_file}" && _mkar_is_nonempty "${_output_file}" && return 0
				;;
			tlz)
				_mkar_try_stream_compressor "${_payload_tar}" "${_output_file}" plzip -c && return 0
				_mkar_try_stream_compressor "${_payload_tar}" "${_output_file}" lzip -c && return 0
				;;
			tlzma)
				_mkar_try_stream_compressor "${_payload_tar}" "${_output_file}" lzma -c && return 0
				_mkar_try_stream_compressor "${_payload_tar}" "${_output_file}" xz --format=lzma -c && return 0
				_mkar_python_compress tlzma "${_payload_tar}" "${_output_file}" && _mkar_is_nonempty "${_output_file}" && return 0
				;;
			tlzo)
				_mkar_try_stream_compressor "${_payload_tar}" "${_output_file}" lzop -c && return 0
				;;
			tZ)
				_mkar_try_stream_compressor "${_payload_tar}" "${_output_file}" compress -c && return 0
				_mkar_try_stream_compressor "${_payload_tar}" "${_output_file}" ncompress -c && return 0
				;;
		esac
	fi

	case "${_format}" in
		tgz) _mkar_try_tar_native "${_target_parent}" "${_files_list}" "${_output_file}" -z && return 0 ;;
		txz) _mkar_try_tar_native "${_target_parent}" "${_files_list}" "${_output_file}" -J && return 0 ;;
		tbz2) _mkar_try_tar_native "${_target_parent}" "${_files_list}" "${_output_file}" -j && return 0 ;;
		tzst) _mkar_try_tar_native "${_target_parent}" "${_files_list}" "${_output_file}" --zstd && return 0 ;;
		tlz4) _mkar_try_tar_native "${_target_parent}" "${_files_list}" "${_output_file}" --lz4 && return 0 ;;
		tlz) _mkar_try_tar_native "${_target_parent}" "${_files_list}" "${_output_file}" --lzip && return 0 ;;
		tlzma) _mkar_try_tar_native "${_target_parent}" "${_files_list}" "${_output_file}" --lzma && return 0 ;;
		tlzo) _mkar_try_tar_native "${_target_parent}" "${_files_list}" "${_output_file}" --lzop && return 0 ;;
		tZ) _mkar_try_tar_native "${_target_parent}" "${_files_list}" "${_output_file}" -Z && return 0 ;;
	esac

	return 1
}

_mkar_missing_hint() {
	case "$1" in
		zip) echo "zip, bsdtar, 7z ou python3" ;;
		tar) echo "bsdtar, tar, 7z ou python3" ;;
		tgz) echo "pigz, gzip, tar, 7z ou python3" ;;
		txz) echo "xz, tar, 7z ou python3" ;;
		tbz2) echo "pbzip2, lbzip2, bzip2, tar, 7z ou python3" ;;
		tzst) echo "zstd, bsdtar, 7zz ou python3 (zstandard/libzstd)" ;;
		tlz4) echo "lz4, bsdtar ou python3 (lz4/liblz4)" ;;
		tbr) echo "brotli ou python3 (brotli/brotlicffi)" ;;
		tlz) echo "plzip, lzip ou bsdtar" ;;
		tlzma) echo "lzma, xz, bsdtar ou python3" ;;
		tlzo) echo "lzop ou bsdtar" ;;
		tZ) echo "compress, ncompress ou tar -Z" ;;
		*) echo "ferramenta compatível" ;;
	esac
}

### ================================
### PUBLIC ENTRYPOINT
### ================================
make-archive() {
	(
		[ -n "${ZSH_VERSION:-}" ] && emulate -L sh

		_work_dir="$(command mktemp -d "${TMPDIR:-/tmp}/mkar.XXXXXX" 2> "/dev/null" || true)"
		if [ -z "${_work_dir}" ] || [ ! -d "${_work_dir}" ]; then
			_work_dir="${TMPDIR:-/tmp}/mkar.$$"
			command mkdir -p -- "${_work_dir}" || {
				_ui_err "Não foi possível criar diretório temporário."
				exit 1
			}
		fi
		trap 'command rm -rf -- "${_work_dir}"' EXIT INT TERM HUP

		_exclude_file="${_work_dir}/exclude.list"
		_include_file="${_work_dir}/include.list"
		_raw_list="${_work_dir}/raw.list"
		_files_list="${_work_dir}/files.list"
		: > "${_exclude_file}"
		: > "${_include_file}"

		_format=""
		_output_arg=""
		_target_arg=""
		_include_all=0
		_dry_run=0
		_quiet=0
		_end_of_options=0

		while [ "$#" -gt 0 ]; do
			if [ "${_end_of_options}" -eq 1 ]; then
				if [ -n "${_target_arg}" ]; then
					_ui_err "Apenas um diretório alvo é suportado por execução."
					exit 1
				fi
				_target_arg="$1"
				shift
				continue
			fi
			case "$1" in
				-h|--help)
					_mkar_print_help
					exit 0
					;;
				-f|--format)
					if [ "$#" -lt 2 ]; then
						_ui_err "A opção '$1' requer um argumento de formato."
						exit 1
					fi
					_format="$(_mkar_normalize_format "$2")" || {
						_ui_err "Formato não suportado: '$2'"
						exit 1
					}
					shift 2
					;;
				--format=*)
					_format="$(_mkar_normalize_format "${1#--format=}")" || {
						_ui_err "Formato não suportado: '${1#--format=}'"
						exit 1
					}
					shift
					;;
				-o|--output)
					if [ "$#" -lt 2 ]; then
						_ui_err "A opção '$1' requer um caminho de saída."
						exit 1
					fi
					_output_arg="$2"
					shift 2
					;;
				--output=*)
					_output_arg="${1#--output=}"
					shift
					;;
				-x|--exclude)
					if [ "$#" -lt 2 ]; then
						_ui_err "A opção '$1' requer um padrão."
						exit 1
					fi
					printf '%s\n' "$2" >> "${_exclude_file}"
					shift 2
					;;
				--exclude=*)
					printf '%s\n' "${1#--exclude=}" >> "${_exclude_file}"
					shift
					;;
				-i|--include)
					if [ "$#" -lt 2 ]; then
						_ui_err "A opção '$1' requer um padrão."
						exit 1
					fi
					printf '%s\n' "$2" >> "${_include_file}"
					shift 2
					;;
				--include=*)
					printf '%s\n' "${1#--include=}" >> "${_include_file}"
					shift
					;;
				-a|--all)
					_include_all=1
					shift
					;;
				-n|--dry-run)
					_dry_run=1
					shift
					;;
				-q|--quiet)
					_quiet=1
					shift
					;;
				--)
					_end_of_options=1
					shift
					;;
				-*)
					_ui_err "Opção desconhecida: '$1' (use -h para ajuda)"
					exit 1
					;;
				*)
					if [ -n "${_target_arg}" ]; then
						_ui_err "Apenas um diretório alvo é suportado por execução."
						exit 1
					fi
					_target_arg="$1"
					shift
					;;
			esac
		done

		_invoked_pwd="$(pwd -P)"
		[ -n "${_target_arg}" ] || _target_arg="."
		if [ ! -d "${_target_arg}" ]; then
			_ui_err "Diretório alvo não encontrado: '${_target_arg}'"
			exit 1
		fi

		_target_abs="$(cd -- "${_target_arg}" && pwd -P)"
		if [ "${_target_abs}" = "/" ]; then
			_ui_err "Recusado empacotar a raiz do sistema '/'."
			exit 1
		fi
		_target_parent="$(command dirname -- "${_target_abs}")"
		_target_base="$(command basename -- "${_target_abs}")"

		if [ -z "${_format}" ] && [ -n "${_output_arg}" ]; then
			_format="$(_mkar_infer_format_from_path "${_output_arg}" || true)"
		fi
		if [ -z "${_format}" ]; then
			_format="$(_mkar_prompt_format)" || exit 1
		fi

		_extension="$(_mkar_format_extension "${_format}")" || {
			_ui_err "Formato não suportado: '${_format}'"
			exit 1
		}

		if [ -z "${_output_arg}" ]; then
			_output_path="${_invoked_pwd}/${_target_base}${_extension}"
		elif [ -d "${_output_arg}" ]; then
			_output_path="${_output_arg%/}/${_target_base}${_extension}"
		else
			case "${_output_arg}" in
				*/)
					_output_path="${_output_arg%/}/${_target_base}${_extension}"
					;;
				*)
					if _mkar_infer_format_from_path "${_output_arg}" > "/dev/null" 2>&1; then
						_output_path="${_output_arg}"
					else
						_output_path="${_output_arg}${_extension}"
					fi
					;;
			esac
		fi

		_output_dir="$(command dirname -- "${_output_path}")"
		_output_name="$(command basename -- "${_output_path}")"
		if [ ! -d "${_output_dir}" ]; then
			command mkdir -p -- "${_output_dir}" || {
				_ui_err "Não foi possível criar diretório de saída: '${_output_dir}'"
				exit 1
			}
		fi
		_output_dir_abs="$(cd -- "${_output_dir}" && pwd -P)"
		_output_abs="${_output_dir_abs}/${_output_name}"

		_self_relative=""
		case "${_output_abs}" in
			"${_target_abs}"/*) _self_relative="${_output_abs#${_target_abs}/}" ;;
		esac

		_mkar_collect_files \
			"${_target_abs}" \
			"${_target_base}" \
			"${_self_relative}" \
			"${_include_all}" \
			"${_exclude_file}" \
			"${_include_file}" \
			"${_raw_list}" \
			"${_files_list}"

		_file_count="$(command wc -l < "${_files_list}" | command tr -d '[:space:]')"
		if [ -z "${_file_count}" ] || [ "${_file_count}" -eq 0 ]; then
			_ui_warn "Nenhum arquivo elegível encontrado em '${_target_arg}'."
			exit 1
		fi

		if [ "${_dry_run}" -eq 1 ]; then
			[ "${_quiet}" -eq 0 ] && _ui_step "Simulação (${_format}): ${_file_count} arquivo(s) -> ${_output_abs}"
			command cat "${_files_list}"
			exit 0
		fi

		[ "${_quiet}" -eq 0 ] && _ui_step "Empacotando ${_file_count} arquivo(s) de '${_target_base}' em '${_output_name}' (${_format})..."

		_tmp_archive="${_work_dir}/archive${_extension}"
		_packed=0
		case "${_format}" in
			zip)
				_mkar_pack_zip "${_target_parent}" "${_files_list}" "${_tmp_archive}" && _packed=1
				;;
			tar)
				_mkar_pack_tar "${_target_parent}" "${_files_list}" "${_tmp_archive}" && _packed=1
				;;
			*)
				_mkar_pack_tar_compressed "${_format}" "${_target_parent}" "${_files_list}" "${_work_dir}" "${_tmp_archive}" && _packed=1
				;;
		esac

		if [ "${_packed}" -ne 1 ] || [ ! -s "${_tmp_archive}" ]; then
			_ui_err "Falha ao gerar arquivo '${_output_name}' (verifique se possui: $(_mkar_missing_hint "${_format}"))."
			exit 1
		fi

		command mv -f -- "${_tmp_archive}" "${_output_abs}" || {
			command cp -f -- "${_tmp_archive}" "${_output_abs}" || {
				_ui_err "Falha ao gravar arquivo de destino: '${_output_abs}'"
				exit 1
			}
		}

		[ "${_quiet}" -eq 0 ] && _ui_ok "Arquivo criado com sucesso: ${_output_abs}"
		exit 0
	)
}
