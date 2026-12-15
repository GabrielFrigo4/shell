# ----------------------------------------------------------------
# Library: Clean Working-Tree Archive Builder & Extractor
# ----------------------------------------------------------------

### ================================
### FORMAT REGISTRY & HELPERS
### ================================
_mkar_print_help() {
	cat <<- 'EOF'
		Uso: make-archive [opções] [diretório...]
		     mkar [opções] [diretório...]
		     mkzip | mktar | mktgz | mktxz | mktbz2 | mktzst [opções] [diretório...]
		     mktlz4 | mktbr | mktlz | mktlzma | mktlzo | mktZ | mktz [opções] [diretório...]

		Empacota o estado atual de um ou mais diretórios ignorando metadados .git e lixo de build.
		Respeita .gitignore tanto na raiz quanto em repositórios Git aninhados.

		Opções:
		  -f, --format <fmt>     Formato: zip, tar, tgz, txz, tbz2, tzst, tlz4,
		                         tbr, tlz, tlzma, tlzo, tZ (padrão interativo: menu;
		                         não-interativo: zip)
		  -o, --output <caminho> Arquivo ou diretório de saída (padrão: ./<dir><ext>)
		  -p, --profile <modo>   Perfil de filtragem: default, lean (sem mídia/binários
		                         pesados/logs/arquivos compactados) ou code (apenas
		                         texto e código-fonte por inspeção real de conteúdo)
		  -P, --include-private  Inclui repositórios privados gitignored (com .git)
		  --ip                   Atalho para --include-private
		  -S, --max-size <tam>   Ignora arquivos maiores que <tam> (ex.: 500K, 2M)
		  -B, --max-total <tam>  Orçamento máximo de entrada (ex.: 25M, 50M); sem --fit
		                         aborta com diagnóstico Pareto/percentual dos culpados
		  --fit                  Com -B, prioriza código/docs e corta excedentes até caber
		  -x, --exclude <glob>   Exclusão extra pontual (pode repetir)
		  -I, --include <glob>   Inclusão extra pontual mesmo se ignorado (pode repetir)
		  --only <subcaminho>    Restringe a seleção a um subcaminho relativo (pode repetir)
		  -a, --all              Ignora filtros e inclui tudo exceto .git e auto-inclusão
		  -n, --dry-run          Lista arquivos selecionados sem gerar pacote
		  -q, --quiet            Reduz saída informativa no sucesso
		  -i, --info             Exibe cartão de identidade do comando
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
	local _directory="$1" _prefix="$2" _include_private="${3:-0}" _entry="" _full_path="" _ign_dir=""
	command git -C "${_directory}" -c core.quotePath=false ls-files --cached --others --exclude-standard 2> "/dev/null" | while IFS= read -r _entry || [ -n "${_entry}" ]; do
		[ -n "${_entry}" ] || continue
		_full_path="${_directory}/${_entry}"
		if [ -L "${_full_path}" ] || [ -f "${_full_path}" ]; then
			printf '%s%s\n' "${_prefix}" "${_entry}"
		elif [ -d "${_full_path}" ] && [ -e "${_full_path}/.git" ]; then
			_mkar_emit_git_tree "${_full_path}" "${_prefix}${_entry}/" "${_include_private}"
		fi
	done

	if [ "${_include_private}" -eq 1 ]; then
		command git -C "${_directory}" -c core.quotePath=false ls-files --others --ignored --exclude-standard --directory 2> "/dev/null" | while IFS= read -r _ign_dir || [ -n "${_ign_dir}" ]; do
			_ign_dir="${_ign_dir%/}"
			[ -n "${_ign_dir}" ] || continue
			_full_path="${_directory}/${_ign_dir}"
			if [ -d "${_full_path}" ] && [ -e "${_full_path}/.git" ]; then
				_mkar_emit_git_tree "${_full_path}" "${_prefix}${_ign_dir}/" "${_include_private}"
			fi
		done
	fi
}

_mkar_walk_nongit_tree() {
	local _directory="$1" _prefix="$2" _include_private="$3" _include_file="$4"
	local _entry="" _name="" _rel=""
	for _entry in "${_directory}"/* "${_directory}"/.[!.]* "${_directory}"/..?*; do
		[ -e "${_entry}" ] || [ -L "${_entry}" ] || continue
		_name="${_entry##*/}"
		[ "${_name}" = ".git" ] && continue
		_rel="${_prefix}${_name}"
		if [ -L "${_entry}" ] || [ -f "${_entry}" ]; then
			if _mkar_matches_pattern_file "${_rel}" "${_include_file}" || ! _mkar_is_default_ignored "${_rel}"; then
				printf '%s\n' "${_rel}"
			fi
		elif [ -d "${_entry}" ]; then
			if [ -e "${_entry}/.git" ] && command -v git > "/dev/null" 2>&1; then
				_mkar_emit_git_tree "${_entry}" "${_rel}/" "${_include_private}"
			elif _mkar_matches_pattern_file "${_rel}" "${_include_file}" || ! _mkar_is_default_ignored "${_rel}/x"; then
				_mkar_walk_nongit_tree "${_entry}" "${_rel}/" "${_include_private}" "${_include_file}"
			fi
		fi
	done
}

_mkar_filter_and_budget() {
	local _target_abs="$1" _target_base="$2" _files_list="$3" _profile="$4"
	local _max_size="$5" _max_total="$6" _fit_budget="$7" _quiet="$8"
	if [ "${_profile}" = "default" ] && [ -z "${_max_size}" ] && [ -z "${_max_total}" ]; then
		return 0
	fi
	if ! command -v python3 > "/dev/null" 2>&1; then
		_ui_warn "python3 indisponível; filtros avançados (-p/-S/-B) ignorados."
		return 0
	fi
	PYTHONDONTWRITEBYTECODE=1 command python3 -c '
import mimetypes
import os
import re
import sys
from collections import defaultdict

target_abs, target_base, files_list, profile, max_size_s, max_total_s, fit_flag, quiet_flag = sys.argv[1:9]
fit_mode = fit_flag == "1"
quiet = quiet_flag == "1"

def parse_size(raw):
    if not raw:
        return None
    m = re.match(r"^\s*([0-9]+(?:\.[0-9]+)?)\s*([bkmgt]?)(?:i?b)?\s*$", raw, re.I)
    if not m:
        print(f"Erro: tamanho inválido: {raw!r}", file=sys.stderr)
        sys.exit(2)
    mult = {"": 1, "b": 1, "k": 1024, "m": 1024**2, "g": 1024**3, "t": 1024**4}[m.group(2).lower()]
    return int(float(m.group(1)) * mult)

def fmt_size(n):
    val = float(n)
    for unit in ("B", "K", "M", "G", "T"):
        if val < 1024.0 or unit == "T":
            return f"{int(val)}B" if unit == "B" else f"{val:.1f}{unit}"
        val /= 1024.0
    return f"{n}B"

max_size = parse_size(max_size_s)
max_total = parse_size(max_total_s)
if profile == "code" and max_size is None:
    max_size = 2 * 1024 * 1024

NOISE_TEXT_EXTS = {
    ".log", ".dmp", ".heapsnapshot", ".har", ".trace", ".map",
}
LEAN_HEAVY_EXTS = {
    ".pdf", ".epub", ".djvu", ".mobi", ".azw3", ".ps", ".eps",
    ".doc", ".docx", ".xls", ".xlsx", ".ppt", ".pptx", ".odt", ".ods", ".odp",
    ".zip", ".tar", ".gz", ".tgz", ".bz2", ".tbz2", ".xz", ".txz", ".zst", ".tzst",
    ".lz4", ".br", ".lz", ".lzma", ".lzo", ".7z", ".rar", ".cab", ".iso", ".img",
    ".dmg", ".ova", ".vmdk", ".qcow2", ".vdi", ".deb", ".rpm", ".apk", ".pkg",
    ".wav", ".wave", ".aiff", ".aif", ".flac", ".ogg", ".oga", ".opus", ".mp3",
    ".m4a", ".aac", ".wma", ".mid", ".midi",
    ".mp4", ".m4v", ".mov", ".avi", ".mkv", ".webm", ".wmv", ".flv", ".mpeg", ".mpg", ".3gp",
    ".jpg", ".jpeg", ".png", ".gif", ".bmp", ".webp", ".avif", ".heic", ".heif",
    ".tif", ".tiff", ".ico", ".icns", ".psd", ".xcf", ".pbm", ".pgm", ".ppm", ".pnm",
    ".exr", ".hdr", ".qoi", ".jp2", ".jxl", ".raw", ".cr2", ".nef", ".dng",
    ".woff", ".woff2", ".ttf", ".otf", ".eot",
    ".sqlite", ".sqlite3", ".db", ".mdb", ".accdb", ".parquet", ".arrow", ".feather",
    ".h5", ".hdf5", ".npy", ".npz", ".pkl", ".pickle", ".joblib",
    ".gguf", ".safetensors", ".onnx", ".ckpt", ".pt", ".pth", ".bin", ".pack", ".idx",
    ".wasm", ".jar", ".war", ".ear", ".pyc", ".pyo", ".so", ".dylib", ".dll", ".exe",
}
LEAN_MIME_PREFIXES = ("image/", "audio/", "video/", "font/")

MAGIC_PREFIXES = (
    b"PK\x03\x04", b"PK\x05\x06", b"\x1f\x8b", b"BZh", b"\xfd7zXZ\x00",
    b"\x28\xb5\x2f\xfd", b"7z\xbc\xaf\x27\x1c", b"Rar!", b"\x04\"M\x18",
    b"!<arch>\n", b"MSCF",
    b"RIFF", b"\x1a\x45\xdf\xa3", b"OggS", b"fLaC", b"ID3", b"FORM", b"MThd",
    b"\x89PNG\r\n\x1a\n", b"\xff\xd8\xff", b"GIF87a", b"GIF89a", b"BM",
    b"II*\x00", b"MM\x00*", b"8BPS", b"\x00\x00\x01\x00", b"v/1\x01", b"qoif",
    b"%PDF-", b"AT&TFORM", b"\xd0\xcf\x11\xe0",
    b"\x7fELF", b"\xfe\xed\xfa\xce", b"\xce\xfa\xed\xfe", b"\xfe\xed\xfa\xcf",
    b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe", b"\x00asm",
    b"SQLite format 3\x00", b"PAR1", b"GGUF", b"\x89HDF\r\n\x1a\n",
    b"wOFF", b"wOF2", b"OTTO",
)

def is_noise_text_name(name_lower):
    if name_lower.endswith((".min.js", ".min.css", ".bundle.js", ".chunk.js")):
        return True
    if ".log." in name_lower:
        return True
    _, ext = os.path.splitext(name_lower)
    return ext in NOISE_TEXT_EXTS

def is_binary_chunk(chunk):
    if not chunk:
        return False
    if chunk.startswith((b"\xff\xfe", b"\xfe\xff")):
        return False
    if b"\x00" in chunk:
        return True
    ctrl = sum(1 for b in chunk if b < 9 or (14 <= b < 32) or b == 127)
    return (ctrl / len(chunk)) > 0.02

def has_heavy_magic(chunk):
    if not chunk:
        return False
    for sig in MAGIC_PREFIXES:
        if chunk.startswith(sig):
            return True
    if len(chunk) >= 12 and chunk[4:8] == b"ftyp":
        return True
    if len(chunk) >= 262 and chunk[257:262] == b"ustar":
        return True
    if len(chunk) >= 2 and chunk[:2] in (b"P4", b"P5", b"P6") and chunk[2:3] in (b" ", b"\n", b"\r", b"\t"):
        return True
    return False

def classify(full_path, rel_path, size):
    name_lower = os.path.basename(rel_path).lower()
    _, ext = os.path.splitext(name_lower)
    mime, _ = mimetypes.guess_type(name_lower)
    try:
        with open(full_path, "rb") as fp:
            chunk = fp.read(8192)
    except OSError:
        return "binary", False
    binary = is_binary_chunk(chunk)
    heavy = (
        ext in LEAN_HEAVY_EXTS
        or (mime is not None and mime.startswith(LEAN_MIME_PREFIXES) and ext != ".svg")
        or has_heavy_magic(chunk)
    )
    if ext == ".svg" and size > 256 * 1024:
        heavy = True
    noise = is_noise_text_name(name_lower)
    if not binary and not heavy and not noise:
        return "text", True
    if noise:
        return "noise", False
    if heavy:
        return "heavy", False
    return ("binary", False) if binary else ("text", True)

with open(files_list, "r", encoding="utf-8", errors="surrogateescape") as fp:
    entries = [ln.rstrip("\n") for ln in fp if ln.strip()]

prefix = target_base + "/"
kept = []
skipped_profile = []
skipped_size = []

for entry in entries:
    rel = entry[len(prefix):] if entry.startswith(prefix) else entry
    full = os.path.join(target_abs, rel)
    try:
        st = os.lstat(full)
        size = 0 if os.path.islink(full) else st.st_size
    except OSError:
        size = 0

    if max_size is not None and size > max_size:
        skipped_size.append((size, rel))
        continue

    if profile in ("lean", "code"):
        kind, is_clean_text = classify(full, rel, size)
        if profile == "lean" and kind in ("heavy", "noise"):
            skipped_profile.append((size, rel))
            continue
        if profile == "code" and not is_clean_text:
            skipped_profile.append((size, rel))
            continue
    else:
        kind = "any"

    kept.append((size, rel, entry, kind))

total_kept = sum(x[0] for x in kept)
skipped_budget = []

if max_total is not None and total_kept > max_total:
    if fit_mode:
        def priority_key(item):
            sz, rel, _, kind = item
            if kind == "any":
                kind, _ = classify(os.path.join(target_abs, rel), rel, sz)
            if kind == "text" and sz <= 256 * 1024:
                tier = 0
            elif kind == "text":
                tier = 1
            elif kind == "binary":
                tier = 2
            else:
                tier = 3
            return (tier, sz, rel)

        ordered = sorted(kept, key=priority_key)
        fitted = []
        acc = 0
        for item in ordered:
            if acc + item[0] <= max_total:
                fitted.append(item)
                acc += item[0]
            else:
                skipped_budget.append((item[0], item[1]))
        kept = sorted(fitted, key=lambda x: x[2])
        total_kept = acc
    else:
        print(
            f"[x] Orçamento excedido: {fmt_size(total_kept)} selecionado(s) > limite {fmt_size(max_total)} ({len(kept)} arquivos).",
            file=sys.stderr,
        )
        by_dir = defaultdict(int)
        for sz, rel, _, _ in kept:
            segs = rel.split("/")
            key = "/".join(segs[:2]) if len(segs) > 2 else (segs[0] if len(segs) > 1 else ".")
            by_dir[key] += sz
        print("    Diretórios culpados (Pareto >= 80% do volume):", file=sys.stderr)
        acc_d = 0
        for idx, (dname, dsz) in enumerate(sorted(by_dir.items(), key=lambda x: -x[1])):
            acc_d += dsz
            pct = (dsz / total_kept * 100.0) if total_kept else 0.0
            print(f"      {fmt_size(dsz):>8} ({pct:4.1f}%)  {dname}", file=sys.stderr)
            if idx + 1 >= 5 and (acc_d / total_kept >= 0.80 or idx + 1 >= 15):
                break
        by_file = sorted(kept, key=lambda x: -x[0])
        min_show = max(5, int(len(by_file) * 0.10))
        max_show = min(25, len(by_file))
        print("    Arquivos culpados (Pareto >= 80% ou top 10% dinâmico):", file=sys.stderr)
        acc_f = 0
        for idx, (sz, rel, _, _) in enumerate(by_file[:max_show]):
            acc_f += sz
            pct = (sz / total_kept * 100.0) if total_kept else 0.0
            print(f"      {fmt_size(sz):>8} ({pct:4.1f}%)  {rel}", file=sys.stderr)
            if idx + 1 >= min_show and (acc_f / total_kept >= 0.80):
                break
        print("    Dica: use -p lean, -p code, -S <tam> ou adicione --fit para cortar automaticamente.", file=sys.stderr)
        sys.exit(3)

with open(files_list, "w", encoding="utf-8", errors="surrogateescape") as fp:
    for _, _, entry, _ in kept:
        fp.write(entry + "\n")

if not quiet:
    notes = []
    if skipped_profile:
        notes.append(f"perfil {profile}: -{len(skipped_profile)} arq ({fmt_size(sum(x[0] for x in skipped_profile))})")
    if skipped_size:
        notes.append(f"max-size: -{len(skipped_size)} arq ({fmt_size(sum(x[0] for x in skipped_size))})")
    if skipped_budget:
        notes.append(f"fit: -{len(skipped_budget)} arq ({fmt_size(sum(x[0] for x in skipped_budget))})")
    if notes:
        print(f"[i] Filtro ativo -> {len(kept)} arq ({fmt_size(total_kept)}) | ignorados: " + "; ".join(notes), file=sys.stderr)
' "${_target_abs}" "${_target_base}" "${_files_list}" "${_profile}" "${_max_size}" "${_max_total}" "${_fit_budget}" "${_quiet}"
}

_mkar_collect_files() {
	local _target_abs="$1" _target_base="$2" _self_relative="$3" _include_all="$4"
	local _exclude_file="$5" _include_file="$6" _raw_list="$7" _final_list="$8"
	local _include_private="${9:-0}"
	local _is_git_repo=0 _candidate="" _ignored_entry="" _full_candidate=""

	: > "${_raw_list}"
	: > "${_final_list}"

	if [ "${_include_all}" -eq 0 ] && command -v git > "/dev/null" 2>&1; then
		if command git -C "${_target_abs}" rev-parse --is-inside-work-tree > "/dev/null" 2>&1; then
			_is_git_repo=1
		fi
	fi

	if [ "${_is_git_repo}" -eq 1 ]; then
		_mkar_emit_git_tree "${_target_abs}" "" "${_include_private}" > "${_raw_list}"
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
	elif [ "${_include_all}" -eq 1 ]; then
		(
			cd -- "${_target_abs}" || exit 1
			command find . \( -name .git -prune \) -o \( -type f -o -type l \) -print 2> "/dev/null"
		) | while IFS= read -r _candidate || [ -n "${_candidate}" ]; do
			_candidate="${_candidate#./}"
			[ -n "${_candidate}" ] || continue
			printf '%s\n' "${_candidate}"
		done > "${_raw_list}"
	else
		_mkar_walk_nongit_tree "${_target_abs}" "" "${_include_private}" "${_include_file}" > "${_raw_list}"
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
		_only_file="${_work_dir}/only.list"
		_targets_file="${_work_dir}/targets.list"
		_raw_list="${_work_dir}/raw.list"
		_files_list="${_work_dir}/files.list"
		: > "${_exclude_file}"
		: > "${_include_file}"
		: > "${_only_file}"
		: > "${_targets_file}"

		_format=""
		_output_arg=""
		_target_count=0
		_first_target=""
		_profile="${MKAR_PROFILE:-default}"
		_include_private=0
		_max_size=""
		_max_total=""
		_fit_budget=0
		_include_all=0
		_dry_run=0
		_quiet=0
		_end_of_options=0

		while [ "$#" -gt 0 ]; do
			if [ "${_end_of_options}" -eq 1 ]; then
				printf '%s\n' "$1" >> "${_targets_file}"
				_target_count=$((_target_count + 1))
				[ -z "${_first_target}" ] && _first_target="$1"
				shift
				continue
			fi
			case "$1" in
				-h|--help)
					_mkar_print_help
					exit 0
					;;
				-i|--info)
					command -v _shell_cmd_info > "/dev/null" 2>&1 || { [ -f "${_SHELL_ROOT:-${SHELL_REPO_DIR:-.}}/core/cmd-info.sh" ] && . "${_SHELL_ROOT:-${SHELL_REPO_DIR:-.}}/core/cmd-info.sh"; }
					_shell_cmd_info "${_cmd_name:-make-archive}"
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
				-I|--include)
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
				--only)
					if [ "$#" -lt 2 ]; then
						_ui_err "A opção '$1' requer um subcaminho."
						exit 1
					fi
					printf '%s\n' "$2" >> "${_only_file}"
					shift 2
					;;
				--only=*)
					printf '%s\n' "${1#--only=}" >> "${_only_file}"
					shift
					;;
				-p|--profile)
					if [ "$#" -lt 2 ]; then
						_ui_err "A opção '$1' requer um perfil (default, lean ou code)."
						exit 1
					fi
					case "$2" in
						default|lean|code) _profile="$2" ;;
						*) _ui_err "Perfil inválido: '$2' (use: default, lean ou code)"; exit 1 ;;
					esac
					shift 2
					;;
				--profile=*)
					_profile="${1#--profile=}"
					case "${_profile}" in
						default|lean|code) ;;
						*) _ui_err "Perfil inválido: '${_profile}' (use: default, lean ou code)"; exit 1 ;;
					esac
					shift
					;;
				-P|--include-private|--ip)
					_include_private=1
					shift
					;;
				-S|--max-size)
					if [ "$#" -lt 2 ]; then
						_ui_err "A opção '$1' requer um tamanho (ex.: 2M, 500K)."
						exit 1
					fi
					_max_size="$2"
					shift 2
					;;
				--max-size=*)
					_max_size="${1#--max-size=}"
					shift
					;;
				-B|--max-total)
					if [ "$#" -lt 2 ]; then
						_ui_err "A opção '$1' requer um orçamento (ex.: 25M, 50M)."
						exit 1
					fi
					_max_total="$2"
					shift 2
					;;
				--max-total=*)
					_max_total="${1#--max-total=}"
					shift
					;;
				--fit)
					_fit_budget=1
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
					printf '%s\n' "$1" >> "${_targets_file}"
					_target_count=$((_target_count + 1))
					[ -z "${_first_target}" ] && _first_target="$1"
					shift
					;;
			esac
		done

		_invoked_pwd="$(pwd -P)"
		if [ "${_target_count}" -eq 0 ]; then
			printf '%s\n' "." > "${_targets_file}"
			_target_count=1
			_first_target="."
		fi

		_targets_abs="${_work_dir}/targets_abs.list"
		: > "${_targets_abs}"
		while IFS= read -r _targ || [ -n "${_targ}" ]; do
			[ -n "${_targ}" ] || continue
			if [ ! -d "${_targ}" ]; then
				_ui_err "Diretório alvo não encontrado: '${_targ}'"
				exit 1
			fi
			_tabs="$(cd -- "${_targ}" && pwd -P)"
			if [ "${_tabs}" = "/" ]; then
				_ui_err "Recusado empacotar a raiz do sistema '/'."
				exit 1
			fi
			printf '%s\n' "${_tabs}" >> "${_targets_abs}"
		done < "${_targets_file}"

		if [ "${_target_count}" -eq 1 ]; then
			_target_abs="$(command head -n 1 "${_targets_abs}")"
			_target_parent="$(command dirname -- "${_target_abs}")"
			_target_base="$(command basename -- "${_target_abs}")"
			_filter_root="${_target_abs}"
			_filter_base="${_target_base}"
			_default_name="${_target_base}"
		else
			_common_parent="$(PYTHONDONTWRITEBYTECODE=1 command python3 -c '
import posixpath, sys
paths = [ln.rstrip("\r\n") for ln in open(sys.argv[1], encoding="utf-8") if ln.strip()]
common = posixpath.commonpath(paths)
if common in paths:
    common = posixpath.dirname(common)
print(common)
' "${_targets_abs}")"
			if [ -z "${_common_parent}" ] || [ "${_common_parent}" = "/" ]; then
				_common_parent="/"
			fi
			_target_parent="${_common_parent}"
			_target_base="$(command basename -- "${_common_parent}")"
			[ -n "${_target_base}" ] || _target_base="archive"
			_filter_root="${_common_parent}"
			_filter_base=""
			_default_name="${_target_base}"
		fi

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
			_output_path="${_invoked_pwd}/${_default_name}${_extension}"
		elif [ -d "${_output_arg}" ]; then
			_output_path="${_output_arg%/}/${_default_name}${_extension}"
		else
			case "${_output_arg}" in
				*/)
					_output_path="${_output_arg%/}/${_default_name}${_extension}"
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

		: > "${_files_list}"
		_tidx=0
		while IFS= read -r _tabs || [ -n "${_tabs}" ]; do
			[ -n "${_tabs}" ] || continue
			_tidx=$((_tidx + 1))
			if [ "${_target_count}" -eq 1 ]; then
				_trel="${_target_base}"
			elif [ "${_target_parent}" = "/" ]; then
				_trel="${_tabs#/}"
			else
				_trel="${_tabs#${_target_parent}/}"
			fi
			_self_relative=""
			case "${_output_abs}" in
				"${_tabs}"/*) _self_relative="${_output_abs#${_tabs}/}" ;;
			esac
			_part_raw="${_work_dir}/raw.${_tidx}.list"
			_part_files="${_work_dir}/files.${_tidx}.list"
			_mkar_collect_files \
				"${_tabs}" \
				"${_trel}" \
				"${_self_relative}" \
				"${_include_all}" \
				"${_exclude_file}" \
				"${_include_file}" \
				"${_part_raw}" \
				"${_part_files}" \
				"${_include_private}"
			command cat "${_part_files}" >> "${_files_list}"
		done < "${_targets_abs}"

		if [ "${_target_count}" -gt 1 ] && [ -s "${_files_list}" ]; then
			PYTHONDONTWRITEBYTECODE=1 command python3 -c '
import sys
p = sys.argv[1]
seen = set()
out = []
with open(p, encoding="utf-8", errors="surrogateescape") as fp:
    for ln in fp:
        if ln not in seen:
            seen.add(ln)
            out.append(ln)
with open(p, "w", encoding="utf-8", errors="surrogateescape") as fp:
    fp.writelines(out)
' "${_files_list}"
		fi

		if [ -s "${_only_file}" ] && [ -s "${_files_list}" ]; then
			PYTHONDONTWRITEBYTECODE=1 command python3 -c '
import sys
files_p, only_p, root_prefix = sys.argv[1], sys.argv[2], sys.argv[3]
patterns = []
with open(only_p, encoding="utf-8") as fp:
    for ln in fp:
        s = ln.strip().strip("/")
        while s.startswith("./"):
            s = s[2:]
        if s:
            patterns.append(s)
if patterns:
    kept = []
    with open(files_p, encoding="utf-8", errors="surrogateescape") as fp:
        for ln in fp:
            entry = ln.rstrip("\n")
            rel = entry[len(root_prefix) + 1:] if root_prefix and entry.startswith(root_prefix + "/") else entry
            if any(rel == pat or rel.startswith(pat + "/") or entry == pat or entry.startswith(pat + "/") for pat in patterns):
                kept.append(ln)
    with open(files_p, "w", encoding="utf-8", errors="surrogateescape") as fp:
        fp.writelines(kept)
' "${_files_list}" "${_only_file}" "${_filter_base}"
		fi

		_mkar_filter_and_budget \
			"${_filter_root}" \
			"${_filter_base}" \
			"${_files_list}" \
			"${_profile}" \
			"${_max_size}" \
			"${_max_total}" \
			"${_fit_budget}" \
			"${_quiet}" || exit 1

		_file_count="$(command wc -l < "${_files_list}" | command tr -d '[:space:]')"
		if [ -z "${_file_count}" ] || [ "${_file_count}" -eq 0 ]; then
			_ui_warn "Nenhum arquivo elegível encontrado em '${_first_target}'."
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
### ================================
### UNIVERSAL ARCHIVE EXTRACTOR
### ================================
_extract_print_help() {
	cat <<- 'EOF'
		Uso: extract-archive [opções] <arquivo> [arquivo...]
		     extract [opções] <arquivo> [arquivo...]
		     x [opções] <arquivo> [arquivo...]

		Descompacta arquivos .zip, .tar, .tar.gz/.tgz, .tar.xz/.txz, .tar.bz2/.tbz2,
		.tar.zst/.tzst, .tar.lz4/.tlz4, .tar.br/.tbr, .tar.lz/.tlz, .tar.lzma,
		.tar.lzo/.tlzo, .tar.Z, streams (.gz, .bz2, .xz, .zst, .lz4, .br, .lz,
		.lzma, .lzo, .Z), .7z, .rar e .deb/.ar com cascata automática de fallbacks.

		Opções:
		  -C, --directory <dir>  Diretório de destino (padrão: diretório atual)
		  -q, --quiet            Reduz saída informativa no sucesso
		  -i, --info             Exibe cartão de identidade do comando
		  -h, --help             Exibe esta ajuda
	EOF
}

_extract_is_bsdtar() {
	command -v tar > "/dev/null" 2>&1 || return 1
	command tar --version 2> "/dev/null" | command grep -qiE 'bsdtar|libarchive'
}

_extract_try_stream_to_tar() {
	local _bin="$1" _flag="$2" _src="$3" _dest="$4"
	command -v "${_bin}" > "/dev/null" 2>&1 || return 1
	command -v tar > "/dev/null" 2>&1 || return 1
	command "${_bin}" ${_flag} "${_src}" 2> "/dev/null" | command tar -xf - -C "${_dest}" 2> "/dev/null"
}

_extract_try_sevenzip() {
	local _src="$1" _dest="$2" _sevenzip=""
	_sevenzip="$(_mkar_find_sevenzip)" || return 1
	command "${_sevenzip}" x -y "-o${_dest}" "${_src}" > "/dev/null" 2>&1
}

_extract_try_stream_single() {
	local _bin="$1" _flag="$2" _src="$3" _out_file="$4"
	command -v "${_bin}" > "/dev/null" 2>&1 || return 1
	command "${_bin}" ${_flag} "${_src}" > "${_out_file}" 2> "/dev/null" && [ -f "${_out_file}" ]
}

_extract_python_archive() {
	local _kind="$1" _src="$2" _dest="$3" _out_name="${4:-}"
	command -v python3 > "/dev/null" 2>&1 || return 1
	PYTHONDONTWRITEBYTECODE=1 command python3 -c '
import bz2, ctypes, ctypes.util, gzip, io, lzma, os, re, shutil, stat, sys, tarfile, zipfile
from pathlib import Path, PurePosixPath

kind, src_path, dest_dir, out_name = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]

def is_unsafe_member(member_name):
    norm = member_name.replace("\\", "/")
    if norm.startswith("/") or re.match(r"^[A-Za-z]:", norm):
        return True
    return ".." in PurePosixPath(norm).parts

def is_unsafe_symlink(member_name, target):
    if not target:
        return True
    norm_t = target.replace("\\", "/")
    if norm_t.startswith("/") or re.match(r"^[A-Za-z]:", norm_t):
        return True
    parent_parts = PurePosixPath(member_name.replace("\\", "/")).parent.parts
    if ".." in parent_parts:
        return True
    depth = sum(1 for p in parent_parts if p not in ("", "."))
    for seg in PurePosixPath(norm_t).parts:
        if seg in ("", "."):
            continue
        if seg == "..":
            depth -= 1
            if depth < 0:
                return True
        else:
            depth += 1
    return False

def decompress_zstd(raw):
    if not raw:
        raise RuntimeError("empty zstd")
    try:
        from compression import zstd as std_zstd
        return std_zstd.decompress(raw)
    except Exception:
        pass
    try:
        import zstandard
        return zstandard.ZstdDecompressor().stream_reader(io.BytesIO(raw)).read()
    except Exception:
        pass
    class _ZIn(ctypes.Structure):
        _fields_ = [("src", ctypes.c_void_p), ("size", ctypes.c_size_t), ("pos", ctypes.c_size_t)]
    class _ZOut(ctypes.Structure):
        _fields_ = [("dst", ctypes.c_void_p), ("size", ctypes.c_size_t), ("pos", ctypes.c_size_t)]
    lib_name = ctypes.util.find_library("zstd") or "libzstd.so.1"
    lib = ctypes.CDLL(lib_name)
    lib.ZSTD_createDStream.restype = ctypes.c_void_p
    lib.ZSTD_initDStream.argtypes = [ctypes.c_void_p]
    lib.ZSTD_initDStream.restype = ctypes.c_size_t
    lib.ZSTD_decompressStream.argtypes = [ctypes.c_void_p, ctypes.POINTER(_ZOut), ctypes.POINTER(_ZIn)]
    lib.ZSTD_decompressStream.restype = ctypes.c_size_t
    lib.ZSTD_isError.argtypes = [ctypes.c_size_t]
    lib.ZSTD_isError.restype = ctypes.c_uint
    lib.ZSTD_freeDStream.argtypes = [ctypes.c_void_p]
    stream = lib.ZSTD_createDStream()
    if not stream:
        raise RuntimeError("zstd init failed")
    try:
        if lib.ZSTD_isError(lib.ZSTD_initDStream(stream)):
            raise RuntimeError("zstd init error")
        src_buf = ctypes.create_string_buffer(raw, len(raw))
        in_buf = _ZIn(ctypes.addressof(src_buf), len(raw), 0)
        chunk = ctypes.create_string_buffer(65536)
        parts = []
        while True:
            prev = in_buf.pos
            out_buf = _ZOut(ctypes.addressof(chunk), len(chunk), 0)
            rc = lib.ZSTD_decompressStream(stream, ctypes.byref(out_buf), ctypes.byref(in_buf))
            if lib.ZSTD_isError(rc):
                raise RuntimeError("zstd stream error")
            if out_buf.pos:
                parts.append(chunk.raw[:out_buf.pos])
            if in_buf.pos == in_buf.size and rc == 0:
                break
            if in_buf.pos == prev and out_buf.pos == 0:
                raise RuntimeError("zstd stalled")
        return b"".join(parts)
    finally:
        lib.ZSTD_freeDStream(stream)

def decompress_lz4(raw):
    if not raw:
        raise RuntimeError("empty lz4")
    try:
        import lz4.frame
        return lz4.frame.decompress(raw)
    except Exception:
        pass
    lib_name = ctypes.util.find_library("lz4") or "liblz4.so.1"
    lib = ctypes.CDLL(lib_name)
    lib.LZ4F_createDecompressionContext.argtypes = [ctypes.POINTER(ctypes.c_void_p), ctypes.c_uint]
    lib.LZ4F_createDecompressionContext.restype = ctypes.c_size_t
    lib.LZ4F_freeDecompressionContext.argtypes = [ctypes.c_void_p]
    lib.LZ4F_freeDecompressionContext.restype = ctypes.c_size_t
    lib.LZ4F_decompress.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.POINTER(ctypes.c_size_t), ctypes.c_void_p, ctypes.POINTER(ctypes.c_size_t), ctypes.c_void_p]
    lib.LZ4F_decompress.restype = ctypes.c_size_t
    lib.LZ4F_isError.argtypes = [ctypes.c_size_t]
    lib.LZ4F_isError.restype = ctypes.c_uint
    ctx = ctypes.c_void_p()
    if lib.LZ4F_isError(lib.LZ4F_createDecompressionContext(ctypes.byref(ctx), 100)):
        raise RuntimeError("lz4 ctx failed")
    try:
        src_buf = ctypes.create_string_buffer(raw, len(raw))
        chunk = ctypes.create_string_buffer(65536)
        offset = 0
        parts = []
        while True:
            rem = ctypes.c_size_t(len(raw) - offset)
            cap = ctypes.c_size_t(len(chunk))
            rc = lib.LZ4F_decompress(ctx, chunk, ctypes.byref(cap), ctypes.byref(src_buf, offset), ctypes.byref(rem), None)
            if lib.LZ4F_isError(rc):
                raise RuntimeError("lz4 decompress error")
            if cap.value:
                parts.append(chunk.raw[:cap.value])
            offset += rem.value
            if offset == len(raw) and rc == 0:
                break
            if rem.value == 0 and cap.value == 0:
                raise RuntimeError("lz4 stalled")
        return b"".join(parts)
    finally:
        lib.LZ4F_freeDecompressionContext(ctx)

def decompress_payload(stream_kind, path_str):
    if stream_kind == "gz":
        with gzip.open(path_str, "rb") as fp:
            return fp.read()
    if stream_kind == "bz2":
        with bz2.open(path_str, "rb") as fp:
            return fp.read()
    if stream_kind == "xz":
        with lzma.open(path_str, "rb", format=lzma.FORMAT_XZ) as fp:
            return fp.read()
    if stream_kind == "lzma":
        with lzma.open(path_str, "rb", format=lzma.FORMAT_AUTO) as fp:
            return fp.read()
    raw = Path(path_str).read_bytes()
    if stream_kind == "br":
        for mod_name in ("brotli", "brotlicffi"):
            try:
                return __import__(mod_name).decompress(raw)
            except Exception:
                pass
        raise RuntimeError("brotli unavailable")
    if stream_kind == "zst":
        return decompress_zstd(raw)
    if stream_kind == "lz4":
        return decompress_lz4(raw)
    raise RuntimeError("unsupported stream")

def extract_tar_stream(tar_obj, dest_root):
    dest_abs = Path(dest_root).resolve()
    members = tar_obj.getmembers()
    for member in members:
        if is_unsafe_member(member.name):
            raise RuntimeError(f"unsafe path: {member.name}")
        if member.issym() and is_unsafe_symlink(member.name, member.linkname):
            raise RuntimeError(f"unsafe symlink: {member.name}")
        if member.islnk() and (not member.linkname or is_unsafe_member(member.linkname)):
            raise RuntimeError(f"unsafe hardlink: {member.name}")
    for member in members:
        target = dest_abs / PurePosixPath(member.name.replace("\\", "/"))
        if member.isdir():
            target.mkdir(parents=True, exist_ok=True)
        elif member.issym():
            target.parent.mkdir(parents=True, exist_ok=True)
            if target.exists() or target.is_symlink():
                target.unlink()
            os.symlink(member.linkname, target)
        elif member.islnk():
            target.parent.mkdir(parents=True, exist_ok=True)
            link_src = dest_abs / PurePosixPath(member.linkname.replace("\\", "/"))
            if target.exists() or target.is_symlink():
                target.unlink()
            os.link(link_src, target)
        elif member.isfile():
            target.parent.mkdir(parents=True, exist_ok=True)
            extracted = tar_obj.extractfile(member)
            if extracted is not None:
                with open(target, "wb") as out_fp:
                    shutil.copyfileobj(extracted, out_fp)
                if member.mode:
                    try:
                        os.chmod(target, member.mode & 0o777)
                    except OSError:
                        pass

dest_root = Path(dest_dir).resolve()
dest_root.mkdir(parents=True, exist_ok=True)

if kind == "zip":
    with zipfile.ZipFile(src_path, "r") as zf:
        for info in zf.infolist():
            if is_unsafe_member(info.filename):
                raise RuntimeError(f"unsafe zip path: {info.filename}")
            unix_mode = (info.external_attr >> 16) & 0xFFFF
            target = dest_root / PurePosixPath(info.filename.replace("\\", "/"))
            if info.is_dir():
                target.mkdir(parents=True, exist_ok=True)
            elif stat.S_ISLNK(unix_mode):
                link_target = zf.read(info.filename).decode("utf-8", errors="replace")
                if is_unsafe_symlink(info.filename, link_target):
                    raise RuntimeError(f"unsafe zip symlink: {info.filename}")
                target.parent.mkdir(parents=True, exist_ok=True)
                if target.exists() or target.is_symlink():
                    target.unlink()
                os.symlink(link_target, target)
            else:
                target.parent.mkdir(parents=True, exist_ok=True)
                with zf.open(info, "r") as src_fp, open(target, "wb") as dst_fp:
                    shutil.copyfileobj(src_fp, dst_fp)
                perm = unix_mode & 0o777
                if perm:
                    try:
                        os.chmod(target, perm)
                    except OSError:
                        pass
    sys.exit(0)

if kind == "tar":
    with tarfile.open(src_path, "r:") as tf:
        extract_tar_stream(tf, dest_root)
    sys.exit(0)

if kind.startswith("tar:"):
    payload = decompress_payload(kind.split(":", 1)[1], src_path)
    with tarfile.open(fileobj=io.BytesIO(payload), mode="r:") as tf:
        extract_tar_stream(tf, dest_root)
    sys.exit(0)

if kind.startswith("stream:"):
    payload = decompress_payload(kind.split(":", 1)[1], src_path)
    out_path = dest_root / out_name
    out_path.write_bytes(payload)
    sys.exit(0)

sys.exit(1)
' "${_kind}" "${_src}" "${_dest}" "${_out_name}" 2> "/dev/null"
}

_extract_single_file() {
	local _src="$1" _dest="$2" _quiet="$3"
	local _base="" _stem="" _ok=0 _sevenzip=""
	if [ ! -f "${_src}" ]; then
		_ui_err "Arquivo '${_src}' não encontrado."
		return 1
	fi

	_base="$(command basename -- "${_src}")"

	case "${_src}" in
		*.zip|*.ZIP)
			if _extract_is_bsdtar && command tar -xf "${_src}" -C "${_dest}" 2> "/dev/null"; then
				_ok=1
			elif command -v unzip > "/dev/null" 2>&1 && command unzip -oq "${_src}" -d "${_dest}" 2> "/dev/null"; then
				_ok=1
			elif _extract_try_sevenzip "${_src}" "${_dest}"; then
				_ok=1
			elif _extract_python_archive "zip" "${_src}" "${_dest}"; then
				_ok=1
			fi
			;;
		*.tar.gz|*.tgz|*.TAR.GZ|*.TGZ)
			if command -v tar > "/dev/null" 2>&1 && command tar -xzf "${_src}" -C "${_dest}" 2> "/dev/null"; then
				_ok=1
			elif _extract_try_stream_to_tar "pigz" "-dc" "${_src}" "${_dest}" || _extract_try_stream_to_tar "gzip" "-dc" "${_src}" "${_dest}"; then
				_ok=1
			elif _extract_python_archive "tar:gz" "${_src}" "${_dest}"; then
				_ok=1
			fi
			;;
		*.tar.bz2|*.tbz2|*.TAR.BZ2|*.TBZ2)
			if command -v tar > "/dev/null" 2>&1 && command tar -xjf "${_src}" -C "${_dest}" 2> "/dev/null"; then
				_ok=1
			elif _extract_try_stream_to_tar "pbzip2" "-dc" "${_src}" "${_dest}" || _extract_try_stream_to_tar "lbzip2" "-dc" "${_src}" "${_dest}" || _extract_try_stream_to_tar "bzip2" "-dc" "${_src}" "${_dest}"; then
				_ok=1
			elif _extract_python_archive "tar:bz2" "${_src}" "${_dest}"; then
				_ok=1
			fi
			;;
		*.tar.xz|*.txz|*.TAR.XZ|*.TXZ)
			if command -v tar > "/dev/null" 2>&1 && command tar -xJf "${_src}" -C "${_dest}" 2> "/dev/null"; then
				_ok=1
			elif _extract_try_stream_to_tar "xz" "-dc" "${_src}" "${_dest}"; then
				_ok=1
			elif _extract_python_archive "tar:xz" "${_src}" "${_dest}"; then
				_ok=1
			fi
			;;
		*.tar.zst|*.tzst|*.TAR.ZST|*.TZST)
			if _extract_try_stream_to_tar "zstd" "-dc" "${_src}" "${_dest}" || _extract_try_stream_to_tar "unzstd" "-c" "${_src}" "${_dest}"; then
				_ok=1
			elif command -v tar > "/dev/null" 2>&1 && (command tar --zstd -xf "${_src}" -C "${_dest}" 2> "/dev/null" || command tar -xf "${_src}" -C "${_dest}" 2> "/dev/null"); then
				_ok=1
			elif _extract_python_archive "tar:zst" "${_src}" "${_dest}"; then
				_ok=1
			fi
			;;
		*.tar.lz4|*.tlz4|*.TAR.LZ4|*.TLZ4)
			if _extract_try_stream_to_tar "lz4" "-dc" "${_src}" "${_dest}" || _extract_try_stream_to_tar "unlz4" "-c" "${_src}" "${_dest}"; then
				_ok=1
			elif command -v tar > "/dev/null" 2>&1 && (command tar --use-compress-program=lz4 -xf "${_src}" -C "${_dest}" 2> "/dev/null" || command tar -xf "${_src}" -C "${_dest}" 2> "/dev/null"); then
				_ok=1
			elif _extract_python_archive "tar:lz4" "${_src}" "${_dest}"; then
				_ok=1
			fi
			;;
		*.tar.br|*.tbr|*.TAR.BR|*.TBR)
			if _extract_try_stream_to_tar "brotli" "-dc" "${_src}" "${_dest}"; then
				_ok=1
			elif _extract_python_archive "tar:br" "${_src}" "${_dest}"; then
				_ok=1
			fi
			;;
		*.tar.lz|*.tlz|*.TAR.LZ|*.TLZ)
			if _extract_try_stream_to_tar "plzip" "-dc" "${_src}" "${_dest}" || _extract_try_stream_to_tar "lzip" "-dc" "${_src}" "${_dest}"; then
				_ok=1
			elif command -v tar > "/dev/null" 2>&1 && (command tar --lzip -xf "${_src}" -C "${_dest}" 2> "/dev/null" || command tar -xf "${_src}" -C "${_dest}" 2> "/dev/null"); then
				_ok=1
			fi
			;;
		*.tar.lzma|*.TAR.LZMA)
			if _extract_try_stream_to_tar "lzma" "-dc" "${_src}" "${_dest}" || _extract_try_stream_to_tar "xz" "--format=lzma -dc" "${_src}" "${_dest}"; then
				_ok=1
			elif command -v tar > "/dev/null" 2>&1 && (command tar --lzma -xf "${_src}" -C "${_dest}" 2> "/dev/null" || command tar -xf "${_src}" -C "${_dest}" 2> "/dev/null"); then
				_ok=1
			elif _extract_python_archive "tar:lzma" "${_src}" "${_dest}"; then
				_ok=1
			fi
			;;
		*.tar.lzo|*.tlzo|*.TAR.LZO|*.TLZO)
			if _extract_try_stream_to_tar "lzop" "-dc" "${_src}" "${_dest}"; then
				_ok=1
			elif command -v tar > "/dev/null" 2>&1 && (command tar --lzop -xf "${_src}" -C "${_dest}" 2> "/dev/null" || command tar -xf "${_src}" -C "${_dest}" 2> "/dev/null"); then
				_ok=1
			fi
			;;
		*.tar.Z)
			if _extract_try_stream_to_tar "uncompress" "-c" "${_src}" "${_dest}" || _extract_try_stream_to_tar "gzip" "-dc" "${_src}" "${_dest}"; then
				_ok=1
			elif command -v tar > "/dev/null" 2>&1 && (command tar -xZf "${_src}" -C "${_dest}" 2> "/dev/null" || command tar -xf "${_src}" -C "${_dest}" 2> "/dev/null"); then
				_ok=1
			fi
			;;
		*.tar|*.TAR)
			if command -v tar > "/dev/null" 2>&1 && command tar -xf "${_src}" -C "${_dest}" 2> "/dev/null"; then
				_ok=1
			elif _extract_try_sevenzip "${_src}" "${_dest}"; then
				_ok=1
			elif _extract_python_archive "tar" "${_src}" "${_dest}"; then
				_ok=1
			fi
			;;
		*.gz|*.GZ)
			_stem="${_base%.*}"
			if _extract_try_stream_single "pigz" "-dc" "${_src}" "${_dest}/${_stem}" || _extract_try_stream_single "gzip" "-dc" "${_src}" "${_dest}/${_stem}" || _extract_python_archive "stream:gz" "${_src}" "${_dest}" "${_stem}"; then
				_ok=1
			fi
			;;
		*.bz2|*.BZ2)
			_stem="${_base%.*}"
			if _extract_try_stream_single "pbzip2" "-dc" "${_src}" "${_dest}/${_stem}" || _extract_try_stream_single "bzip2" "-dc" "${_src}" "${_dest}/${_stem}" || _extract_python_archive "stream:bz2" "${_src}" "${_dest}" "${_stem}"; then
				_ok=1
			fi
			;;
		*.xz|*.XZ)
			_stem="${_base%.*}"
			if _extract_try_stream_single "xz" "-dc" "${_src}" "${_dest}/${_stem}" || _extract_python_archive "stream:xz" "${_src}" "${_dest}" "${_stem}"; then
				_ok=1
			fi
			;;
		*.zst|*.ZST)
			_stem="${_base%.*}"
			if _extract_try_stream_single "zstd" "-dc" "${_src}" "${_dest}/${_stem}" || _extract_try_stream_single "unzstd" "-c" "${_src}" "${_dest}/${_stem}" || _extract_python_archive "stream:zst" "${_src}" "${_dest}" "${_stem}"; then
				_ok=1
			fi
			;;
		*.lz4|*.LZ4)
			_stem="${_base%.*}"
			if _extract_try_stream_single "lz4" "-dc" "${_src}" "${_dest}/${_stem}" || _extract_try_stream_single "unlz4" "-c" "${_src}" "${_dest}/${_stem}" || _extract_python_archive "stream:lz4" "${_src}" "${_dest}" "${_stem}"; then
				_ok=1
			fi
			;;
		*.br|*.BR)
			_stem="${_base%.*}"
			if _extract_try_stream_single "brotli" "-dc" "${_src}" "${_dest}/${_stem}" || _extract_python_archive "stream:br" "${_src}" "${_dest}" "${_stem}"; then
				_ok=1
			fi
			;;
		*.lz|*.LZ)
			_stem="${_base%.*}"
			if _extract_try_stream_single "plzip" "-dc" "${_src}" "${_dest}/${_stem}" || _extract_try_stream_single "lzip" "-dc" "${_src}" "${_dest}/${_stem}"; then
				_ok=1
			fi
			;;
		*.lzma|*.LZMA)
			_stem="${_base%.*}"
			if _extract_try_stream_single "lzma" "-dc" "${_src}" "${_dest}/${_stem}" || _extract_try_stream_single "xz" "--format=lzma -dc" "${_src}" "${_dest}/${_stem}" || _extract_python_archive "stream:lzma" "${_src}" "${_dest}" "${_stem}"; then
				_ok=1
			fi
			;;
		*.lzo|*.LZO)
			_stem="${_base%.*}"
			if _extract_try_stream_single "lzop" "-dc" "${_src}" "${_dest}/${_stem}"; then
				_ok=1
			fi
			;;
		*.Z)
			_stem="${_base%.*}"
			if _extract_try_stream_single "uncompress" "-c" "${_src}" "${_dest}/${_stem}" || _extract_try_stream_single "gzip" "-dc" "${_src}" "${_dest}/${_stem}"; then
				_ok=1
			fi
			;;
		*.7z|*.7Z)
			if _extract_try_sevenzip "${_src}" "${_dest}"; then
				_ok=1
			elif _extract_is_bsdtar && command tar -xf "${_src}" -C "${_dest}" 2> "/dev/null"; then
				_ok=1
			fi
			;;
		*.rar|*.RAR)
			if command -v unrar > "/dev/null" 2>&1 && command unrar x -o+ "${_src}" "${_dest}/" > "/dev/null" 2>&1; then
				_ok=1
			elif _extract_try_sevenzip "${_src}" "${_dest}"; then
				_ok=1
			elif _extract_is_bsdtar && command tar -xf "${_src}" -C "${_dest}" 2> "/dev/null"; then
				_ok=1
			fi
			;;
		*.deb|*.DEB)
			if command -v dpkg-deb > "/dev/null" 2>&1 && command dpkg-deb -x "${_src}" "${_dest}" 2> "/dev/null"; then
				_ok=1
			elif command -v ar > "/dev/null" 2>&1 && (cd -- "${_dest}" && command ar x "${_src}" 2> "/dev/null"); then
				_ok=1
			fi
			;;
		*.ar|*.a)
			if command -v ar > "/dev/null" 2>&1; then
				local _src_abs=""
				_src_abs="$(cd -- "$(command dirname -- "${_src}")" && pwd -P)/${_base}"
				(cd -- "${_dest}" && command ar x "${_src_abs}" 2> "/dev/null") && _ok=1
			fi
			;;
		*)
			_ui_err "Formato não suportado para extração: '${_src}'"
			return 1
			;;
	esac

	if [ "${_ok}" -ne 1 ]; then
		_ui_err "Falha ao extrair '${_src}' (ferramenta compatível indisponível ou arquivo corrompido)."
		return 1
	fi

	[ "${_quiet}" -eq 0 ] && _ui_ok "Extraído com sucesso: ${_src} -> ${_dest}"
	return 0
}

extract-archive() {
	local _dest="." _quiet=0 _end_of_opts=0 _rc=0 _arg="" _target=""
	local _files_seen=0

	while [ "$#" -gt 0 ]; do
		if [ "${_end_of_opts}" -eq 1 ]; then
			break
		fi
		case "$1" in
			-h|--help)
				_extract_print_help
				return 0
				;;
			-i|--info)
				command -v _shell_cmd_info > "/dev/null" 2>&1 || { [ -f "${_SHELL_ROOT:-${SHELL_REPO_DIR:-.}}/core/cmd-info.sh" ] && . "${_SHELL_ROOT:-${SHELL_REPO_DIR:-.}}/core/cmd-info.sh"; }
				_shell_cmd_info "extract-archive"
				return 0
				;;
			-C|--directory)
				[ "$#" -ge 2 ] || { _ui_err "A opção '$1' requer um diretório de destino."; return 1; }
				_dest="$2"
				shift 2
				;;
			--directory=*)
				_dest="${1#*=}"
				shift
				;;
			-q|--quiet)
				_quiet=1
				shift
				;;
			--)
				_end_of_opts=1
				shift
				;;
			-*)
				_ui_err "Opção desconhecida: '$1' (use -h para ajuda)"
				return 1
				;;
			*)
				break
				;;
		esac
	done

	if [ "$#" -eq 0 ]; then
		_ui_err "Uso: extract [-C <dir>] <arquivo> [arquivo...]"
		return 1
	fi

	command mkdir -p -- "${_dest}" || {
		_ui_err "Falha ao criar diretório de destino: '${_dest}'"
		return 1
	}

	for _arg in "$@"; do
		_files_seen=1
		_extract_single_file "${_arg}" "${_dest}" "${_quiet}" || _rc=1
	done

	[ "${_files_seen}" -eq 1 ] || return 1
	return "${_rc}"
}
