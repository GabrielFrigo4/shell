#!/usr/bin/env sh
# ----------------------------------------------------------------
# Test: Antigravity CLI Session Exporter (agy-export)
# ----------------------------------------------------------------

set -eu

_repo_root="$(cd "$(dirname "$0")/.." && pwd -P)"
export SHELL_REPO_DIR="${_repo_root}"

if ! command -v python3 > "/dev/null" 2>&1; then
	printf 'SKIP: python3 não encontrado; pulando test-agy-export.sh\n'
	exit 0
fi

. "${_repo_root}/library/functions.sh"

_tmp="$(mktemp -d)"
trap 'rm -rf -- "${_tmp}"' EXIT INT TERM

_agy_home="${_tmp}/antigravity-cli"
_ws_a="${_tmp}/ws_alpha"
_ws_b="${_tmp}/ws_other"
_vault_key="${_tmp}/vault.key"
mkdir -p "${_ws_a}" "${_ws_b}"
printf 'SUPER_SECRET_VAULT_LITERAL_KEY_9876543210\n' > "${_vault_key}"

_id_a="1111aaaa-2222-3333-4444-555555555555"
_id_b="9999bbbb-2222-3333-4444-666666666666"
_id_c="1111aaab-2222-3333-4444-777777777777"
_id_empty="0000eeee-2222-3333-4444-888888888888"

mkdir -p \
	"${_agy_home}/brain/${_id_a}/.system_generated/logs" \
	"${_agy_home}/brain/${_id_a}/scratch" \
	"${_agy_home}/brain/${_id_b}/.system_generated/logs" \
	"${_agy_home}/brain/${_id_c}/.system_generated/logs" \
	"${_agy_home}/brain/${_id_empty}" \
	"${_agy_home}/conversations"

printf 'binary-pb-payload' > "${_agy_home}/conversations/${_id_a}.pb"
printf 'scratch-should-never-appear\n' > "${_agy_home}/brain/${_id_a}/scratch/notes.md"
printf '# Plano de Implementação\n\n- Passo 1 com ```bloco```\n' > "${_agy_home}/brain/${_id_a}/implementation_plan.md"

cat << EOF > "${_agy_home}/last_conversations.json"
{
  "${_ws_a}": "${_id_a}"
}
EOF

cat << 'EOF' > "${_agy_home}/brain/${_id_a}/.system_generated/logs/transcript.jsonl"
{"role":"user","content":"Preciso exportar a sessão com ```code``` dentro."}
{"role":"assistant","content":[{"type":"text","text":"Token ghp_abcdefghijklmnopqrstuvwxyz123456 e AIzaSyD1234567890abcdef1234567890 e sk-proj-1234567890abcdefghijklmnop e Authorization: Bearer mysecrettoken123 e SUPER_SECRET_VAULT_LITERAL_KEY_9876543210"},{"type":"tool_use","name":"run_cmd","input":{"cmd":"uname -a"}},{"type":"tool_result","content":"FreeBSD 15.1"}]}
{"role":"assistant","text":"-----BEGIN OPENSSH PRIVATE KEY-----\nABC123SECRET\n-----END OPENSSH PRIVATE KEY-----"}
EOF

cat << 'EOF' > "${_agy_home}/brain/${_id_a}/.system_generated/logs/transcript_full.jsonl"
{"role":"user","content":"Versão completa"}
{"role":"assistant","content":"FULL_UNTRUNCATED_MARKER_XYZ"}
EOF

cat << 'EOF' > "${_agy_home}/brain/${_id_b}/.system_generated/logs/transcript.jsonl"
{"role":"user","content":"Sessão mais recente de fallback"}
EOF

cat << 'EOF' > "${_agy_home}/brain/${_id_c}/.system_generated/logs/transcript.jsonl"
{"role":"user","content":"Sessão para teste de prefixo ambíguo"}
EOF

# Garante que _id_b tem mtime mais recente que _id_a e _id_c
PYTHONDONTWRITEBYTECODE=1 python3 - "${_agy_home}" "${_id_a}" "${_id_b}" "${_id_c}" << 'PYEOF'
import os, sys, time
root, a, b, c = sys.argv[1:5]
now = time.time()
for uid, delta in ((c, -120), (a, -60), (b, 0)):
    p = os.path.join(root, "brain", uid, ".system_generated", "logs", "transcript.jsonl")
    os.utime(p, (now + delta, now + delta))
    os.utime(os.path.join(root, "brain", uid), (now + delta, now + delta))
PYEOF

export AGY_HOME="${_agy_home}"
export VAULT_KEY_FILE="${_vault_key}"

# 1. --list oculta 0B por padrão e --include-empty exibe tudo
_list_out="$(agy-export --list 2> "/dev/null")"
printf '%s\n' "${_list_out}" | grep -q "1111aaaa"
printf '%s\n' "${_list_out}" | grep -q "9999bbbb"
if printf '%s\n' "${_list_out}" | grep -q "0000eeee"; then exit 1; fi
_list_all="$(agy-export --list --include-empty 2> "/dev/null")"
printf '%s\n' "${_list_all}" | grep -q "0000eeee"

# 2. Resolução automática por workspace + redação padrão + contagem no stderr
_err_file="${_tmp}/err.txt"
_md_out="$(cd "${_ws_a}" && agy-export --stdout --with-artifacts 2> "${_err_file}")"
printf '%s\n' "${_md_out}" | grep -q "1111aaaa-2222-3333-4444-555555555555"
printf '%s\n' "${_md_out}" | grep -q '\[REDACTED:GITHUB_TOKEN\]'
printf '%s\n' "${_md_out}" | grep -q '\[REDACTED:GOOGLE_API_KEY\]'
printf '%s\n' "${_md_out}" | grep -q '\[REDACTED:API_KEY\]'
printf '%s\n' "${_md_out}" | grep -q '\[REDACTED:BEARER_TOKEN\]'
printf '%s\n' "${_md_out}" | grep -q '\[REDACTED:PRIVATE_KEY\]'
printf '%s\n' "${_md_out}" | grep -q '\[REDACTED:VAULT_KEY\]'
if printf '%s\n' "${_md_out}" | grep -q "ghp_abcdefghijklmnopqrstuvwxyz123456"; then exit 1; fi
if printf '%s\n' "${_md_out}" | grep -q "SUPER_SECRET_VAULT_LITERAL_KEY_9876543210"; then exit 1; fi
printf '%s\n' "${_md_out}" | grep -q "implementation_plan.md"
printf '%s\n' "${_md_out}" | grep -q '````markdown'
if printf '%s\n' "${_md_out}" | grep -q "scratch-should-never-appear"; then exit 1; fi
if printf '%s\n' "${_md_out}" | grep -q "binary-pb-payload"; then exit 1; fi
grep -q "Redação de segredos aplicada" "${_err_file}"

# 3. --no-redact opt-out com aviso no stderr
_no_red_err="${_tmp}/nored.err"
_no_red_out="$(cd "${_ws_a}" && agy-export --stdout --no-redact 2> "${_no_red_err}")"
printf '%s\n' "${_no_red_out}" | grep -q "ghp_abcdefghijklmnopqrstuvwxyz123456"
grep -q -- "--no-redact" "${_no_red_err}"

# 4. --full lê transcript_full.jsonl
_full_out="$(cd "${_ws_a}" && agy-export --stdout --full 2> "/dev/null")"
printf '%s\n' "${_full_out}" | grep -q "FULL_UNTRUNCATED_MARKER_XYZ"

# 5. Fallback para sessão mais recente quando workspace não está mapeado
_fb_out="$(cd "${_ws_b}" && agy-export --stdout 2> "/dev/null")"
printf '%s\n' "${_fb_out}" | grep -q "9999bbbb-2222-3333-4444-666666666666"
printf '%s\n' "${_fb_out}" | grep -q "Sessão mais recente de fallback"

# 6. --bundle gera .tar.gz sem scratch/ nem *.pb e com redação
_bundle_path="${_tmp}/out.tar.gz"
agy-export --id "1111aaaa" --bundle --with-artifacts -o "${_bundle_path}" 2> "/dev/null"
[ -s "${_bundle_path}" ]
_tar_list="$(tar -tzf "${_bundle_path}")"
printf '%s\n' "${_tar_list}" | grep -q "transcript.jsonl"
printf '%s\n' "${_tar_list}" | grep -q "implementation_plan.md"
if printf '%s\n' "${_tar_list}" | grep -q "scratch"; then exit 1; fi
if printf '%s\n' "${_tar_list}" | grep -q "\.pb"; then exit 1; fi

# 7. Erros graciosos: prefixo ambíguo, UUID inexistente e AGY_HOME ausente
if agy-export --id "1111aaa" --stdout > "/dev/null" 2>&1; then exit 1; fi
if agy-export --id "deadbeef" --stdout > "/dev/null" 2>&1; then exit 1; fi
if AGY_HOME="${_tmp}/nao_existe" agy-export --list > "/dev/null" 2>&1; then exit 1; fi

# 8. Zero __pycache__ gerado no repositório
if find "${_repo_root}" -type d -name "__pycache__" ! -path "*/.git/*" | grep -q .; then
	printf 'FAIL: __pycache__ encontrado após execução de agy-export\n' >&2
	exit 1
fi

printf 'OK: test-agy-export.sh\n'
