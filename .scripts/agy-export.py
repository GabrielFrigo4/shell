#!/usr/bin/env python3
# ----------------------------------------------------------------
# Utility: Antigravity CLI Session Exporter (stdlib-only)
# ----------------------------------------------------------------
"""Export Antigravity CLI sessions to redacted Markdown or tar.gz bundles."""

import argparse, datetime, io, json, os, re, shutil, subprocess, sys, tarfile, tempfile

REDACT_RULES = [
    ("PRIVATE_KEY", re.compile(r"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z0-9 ]*PRIVATE KEY-----")),
    ("GITHUB_TOKEN", re.compile(r"\b(?:github_pat_[A-Za-z0-9_]{20,}|gh[pousr]_[A-Za-z0-9]{20,})\b")),
    ("GOOGLE_API_KEY", re.compile(r"\bAIza[0-9A-Za-z_-]{20,}\b")),
    ("API_KEY", re.compile(r"\bsk-(?:proj-|ant-)?[0-9A-Za-z_-]{20,}\b")),
    ("BEARER_TOKEN", re.compile(r"(Authorization\s*:\s*Bearer\s+)([^\s\"']+)", re.IGNORECASE)),
]


def load_vault_literals():
    out = []
    vdir = os.environ.get("VAULT_DIR", "")
    paths = [os.environ.get("VAULT_KEY_FILE", ""), os.path.join(vdir, "keys", "vault.key") if vdir else "", os.path.expanduser("~/.local/share/vault/keys/vault.key")]
    for path in paths:
        if not path or not os.path.isfile(path):
            continue
        try:
            with open(path, "rb") as fp:
                raw = fp.read()
            txt = raw.decode("utf-8", errors="ignore").strip()
            if len(txt) >= 16:
                out.append(txt)
            hx = raw.hex()
            if len(hx) >= 32:
                out.append(hx)
        except OSError:
            pass
    return out


def redact_text(text, vault_literals):
    count = 0
    for kind, pat in REDACT_RULES:
        text, n = pat.subn(r"\1[REDACTED:BEARER_TOKEN]" if kind == "BEARER_TOKEN" else f"[REDACTED:{kind}]", text)
        count += n
    for lit in vault_literals:
        if lit in text:
            count += text.count(lit)
            text = text.replace(lit, "[REDACTED:VAULT_KEY]")
    return text, count


def safe_fence(text, lang=""):
    longest = max((len(m.group(0)) for m in re.finditer(r"`+", text)), default=0)
    fence = "`" * max(3, longest + 1)
    return f"{fence}{lang}\n{text if text.endswith(chr(10)) else text + chr(10)}{fence}\n"


def detect_git_root(cwd):
    try:
        out = subprocess.check_output(["git", "-C", cwd, "rev-parse", "--show-toplevel"], stderr=subprocess.DEVNULL, text=True).strip()
        return os.path.realpath(out) if out else ""
    except Exception:
        return ""


def parse_last_conversations(root):
    mapping, path = {}, os.path.join(root, "last_conversations.json")
    if not os.path.isfile(path):
        return mapping
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as fp:
            data = json.load(fp)
    except Exception:
        return mapping
    if isinstance(data, dict):
        for k, v in data.items():
            uid = v if isinstance(v, str) else (v.get("conversationId") or v.get("conversation_id") or v.get("id") or v.get("uuid") if isinstance(v, dict) else None)
            if isinstance(uid, str) and uid.strip():
                mapping[os.path.realpath(k)] = uid.strip()
    elif isinstance(data, list):
        for it in data:
            if isinstance(it, dict):
                ws = it.get("workspace") or it.get("cwd") or it.get("path")
                uid = it.get("conversationId") or it.get("conversation_id") or it.get("id") or it.get("uuid")
                if isinstance(ws, str) and isinstance(uid, str) and ws and uid:
                    mapping[os.path.realpath(ws)] = uid.strip()
    return mapping


def parse_history_workspaces(root):
    ws_by_id, path = {}, os.path.join(root, "history.jsonl")
    if not os.path.isfile(path):
        return ws_by_id
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as fp:
            for line in fp:
                try:
                    obj = json.loads(line)
                except Exception:
                    continue
                if isinstance(obj, dict):
                    uid = obj.get("conversationId") or obj.get("conversation_id") or obj.get("id") or obj.get("uuid")
                    ws = obj.get("workspace") or obj.get("cwd") or obj.get("project")
                    if isinstance(uid, str) and isinstance(ws, str) and uid and ws:
                        ws_by_id[uid] = ws
    except OSError:
        pass
    return ws_by_id


def discover_sessions(root):
    brain = os.path.join(root, "brain")
    if not os.path.isdir(brain):
        return []
    inv_ws = {uid: ws for ws, uid in parse_last_conversations(root).items()}
    hist_ws = parse_history_workspaces(root)
    sessions = []
    for name in os.listdir(brain):
        sdir = os.path.join(brain, name)
        if not os.path.isdir(sdir) or name.startswith("."):
            continue
        logs = os.path.join(sdir, ".system_generated", "logs")
        t_std, t_full = os.path.join(logs, "transcript.jsonl"), os.path.join(logs, "transcript_full.jsonl")
        size = os.path.getsize(t_std) if os.path.isfile(t_std) else (os.path.getsize(t_full) if os.path.isfile(t_full) else 0)
        mtime = max(os.path.getmtime(p) for p in (sdir, t_std, t_full) if os.path.exists(p))
        sessions.append({"id": name, "dir": sdir, "transcript": t_std if os.path.isfile(t_std) else "", "transcript_full": t_full if os.path.isfile(t_full) else "", "size": size, "mtime": mtime, "workspace": inv_ws.get(name) or hist_ws.get(name) or "-"})
    return sorted(sessions, key=lambda s: s["mtime"], reverse=True)


def resolve_session(root, sessions, req_id, cwd):
    if req_id:
        matches = [s for s in sessions if s["id"] == req_id or s["id"].startswith(req_id)]
        if len(matches) == 1:
            return matches[0]
        if len(matches) > 1:
            sys.stderr.write(f"❌ Prefixo ambíguo '{req_id}'. Candidatos:\n" + "".join(f"  - {m['id']} ({m['workspace']})\n" for m in matches[:10]))
        else:
            sys.stderr.write(f"❌ Sessão não encontrada para '{req_id}'.\n")
        sys.exit(1)
    ws_map, probes = parse_last_conversations(root), [os.path.realpath(cwd)]
    groot = detect_git_root(cwd)
    if groot and groot not in probes:
        probes.append(groot)
    non_empty = [s for s in sessions if s["size"] > 0]
    pool = non_empty or sessions
    for probe in probes:
        uid = ws_map.get(probe)
        for s in pool:
            if uid and s["id"] == uid:
                return s
    return pool[0] if pool else None


def extract_entry(obj, full_mode):
    role = str(obj.get("role") or obj.get("author") or obj.get("sender") or obj.get("type") or "event").lower()
    blocks = []
    for k in ("text", "message"):
        if isinstance(obj.get(k), str) and obj[k].strip():
            blocks.append(("text", obj[k]))
    content = obj.get("content")
    if isinstance(content, str) and content.strip():
        blocks.append(("text", content))
    elif isinstance(content, list):
        for it in content:
            if isinstance(it, str) and it.strip():
                blocks.append(("text", it))
            elif isinstance(it, dict):
                itype = str(it.get("type") or "").lower()
                if itype in ("text", "output_text", "input_text") and it.get("text"):
                    blocks.append(("text", str(it["text"])))
                elif itype in ("tool_use", "tool_call", "function_call"):
                    inp = json.dumps(it.get("input") or it.get("args") or {}, ensure_ascii=False)
                    blocks.append(("tool", f"`{it.get('name') or it.get('tool') or 'tool'}` {inp if full_mode or len(inp) <= 220 else inp[:217] + '...'}"))
                elif itype in ("tool_result", "function_response"):
                    out = str(it.get("content") or it.get("output") or "")
                    blocks.append(("tool_out", out if full_mode or len(out) <= 400 else out[:397] + "\n... [truncado; use --full]"))
                elif it.get("text"):
                    blocks.append(("text", str(it["text"])))
    for part in obj.get("parts") or []:
        if isinstance(part, dict):
            if part.get("text"):
                blocks.append(("text", str(part["text"])))
            elif part.get("functionCall"):
                fc = part["functionCall"]
                args = json.dumps(fc.get("args") or {}, ensure_ascii=False)
                blocks.append(("tool", f"`{fc.get('name', 'tool')}` {args if full_mode or len(args) <= 220 else args[:217] + '...'}"))
            elif part.get("functionResponse"):
                out = json.dumps(part["functionResponse"].get("response") or {}, ensure_ascii=False)
                blocks.append(("tool_out", out if full_mode or len(out) <= 400 else out[:397] + "..."))
    if obj.get("error"):
        blocks.append(("error", str(obj["error"])))
    return role, blocks


def render_markdown(session, full_mode, with_artifacts):
    src = session["transcript_full"] if (full_mode and session["transcript_full"]) else (session["transcript"] or session["transcript_full"])
    ts = datetime.datetime.fromtimestamp(session["mtime"]).strftime("%Y-%m-%d %H:%M:%S")
    out = [f"# Sessão Antigravity CLI ({session['id']})\n\n- **Workspace:** `{session['workspace']}`\n- **Atualizada em:** `{ts}`\n- **Fonte:** `{os.path.basename(src) if src else 'indisponível'}`\n\n## Transcrição\n\n"]
    labels = {"user": "Usuário", "assistant": "Assistente", "model": "Assistente", "tool": "Ferramenta", "system": "Sistema"}
    if src and os.path.isfile(src):
        with open(src, "r", encoding="utf-8", errors="replace") as fp:
            for line in fp:
                try:
                    obj = json.loads(line)
                except Exception:
                    continue
                if not isinstance(obj, dict):
                    continue
                role, blocks = extract_entry(obj, full_mode)
                if not blocks:
                    continue
                out.append(f"### {labels.get(role, role.capitalize())}\n\n")
                for btype, val in blocks:
                    if btype == "text":
                        out.append(val.rstrip() + "\n\n")
                    elif btype == "tool":
                        out.append(f"- **Tool call:** {val}\n\n")
                    elif btype == "tool_out":
                        out.append(safe_fence(val, "text") + "\n")
                    elif btype == "error":
                        out.append(f"> Erro: {val}\n\n")
    else:
        out.append("_Nenhum arquivo transcript JSONL encontrado nesta sessão._\n\n")
    if with_artifacts:
        mds = sorted(f for f in os.listdir(session["dir"]) if f.endswith(".md") and os.path.isfile(os.path.join(session["dir"], f)))
        if mds:
            out.append("## Artefatos da Sessão\n\n")
            for fn in mds:
                with open(os.path.join(session["dir"], fn), "r", encoding="utf-8", errors="replace") as fp:
                    out.append(f"### `{fn}`\n\n" + safe_fence(fp.read(), "markdown") + "\n")
    return "".join(out)


def write_bundle(session, out_path, with_artifacts, do_redact, vault_literals):
    files = [(session[k], f"logs/{os.path.basename(session[k])}") for k in ("transcript", "transcript_full") if session[k] and os.path.isfile(session[k])]
    if with_artifacts:
        files.extend((os.path.join(session["dir"], fn), f"artifacts/{fn}") for fn in sorted(os.listdir(session["dir"])) if fn.endswith(".md") and os.path.isfile(os.path.join(session["dir"], fn)))
    redactions = 0
    tmp_fd, tmp_tar = tempfile.mkstemp(prefix="agy-bundle-", suffix=".tar.gz")
    os.close(tmp_fd)
    try:
        with tarfile.open(tmp_tar, "w:gz") as tar:
            for src, arcname in files:
                with open(src, "r", encoding="utf-8", errors="replace") as fp:
                    text = fp.read()
                if do_redact:
                    text, n = redact_text(text, vault_literals)
                    redactions += n
                raw = text.encode("utf-8")
                info = tarfile.TarInfo(name=f"{session['id'][:8]}/{arcname}")
                info.size = len(raw)
                tar.addfile(info, io.BytesIO(raw))
        os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
        shutil.move(tmp_tar, out_path)
    finally:
        if os.path.exists(tmp_tar):
            os.remove(tmp_tar)
    return len(files), redactions


def build_parser() -> argparse.ArgumentParser:
    """Build the CLI argument parser for `agy-export`."""
    p = argparse.ArgumentParser(prog="agy-export", description="Exporta sessões do Antigravity CLI em Markdown limpo ou pacote .tar.gz.")
    p.add_argument("session_ref", nargs="?", help="UUID completo ou prefixo único da sessão")
    p.add_argument("--id", dest="session_id", help="UUID completo ou prefixo único da sessão")
    p.add_argument("-l", "--list", action="store_true", help="Lista sessões disponíveis (oculta 0B por padrão)")
    p.add_argument("-a", "--include-empty", action="store_true", help="Inclui sessões 0B (sem transcript) no --list")
    p.add_argument("--full", action="store_true", help="Usa transcript_full.jsonl sem truncamento")
    p.add_argument("--with-artifacts", "--all", dest="with_artifacts", action="store_true", help="Inclui artefatos *.md da sessão")
    p.add_argument("--bundle", "--raw", dest="bundle", action="store_true", help="Gera pacote .tar.gz enxuto (sem scratch/ nem *.pb)")
    p.add_argument("--stdout", action="store_true", help="Imprime o Markdown diretamente no stdout")
    p.add_argument("-o", "--out", dest="out_path", help="Grava a saída no arquivo indicado")
    p.add_argument("--clip", action="store_true", help="Copia o Markdown para o clipboard do sistema")
    p.add_argument("--no-redact", action="store_true", help="Desativa redação automática de segredos")
    p.add_argument("--root", default=os.environ.get("AGY_HOME", os.path.expanduser("~/.gemini/antigravity-cli")), help=argparse.SUPPRESS)
    return p


def main():
    """Run the `agy-export` CLI entrypoint."""
    args = build_parser().parse_args()
    root = os.path.expanduser(args.root)
    if not os.path.isdir(root):
        sys.stderr.write(f"❌ Diretório do Antigravity CLI não encontrado: {root}\n")
        return 1
    sessions = discover_sessions(root)
    if args.list:
        shown = sessions if args.include_empty else [s for s in sessions if s["size"] > 0]
        hidden = len(sessions) - len(shown)
        if not shown:
            sys.stderr.write(f"ℹ️ Nenhuma sessão com transcript encontrada ({hidden} sessão(ões) 0B ocultada(s); use --include-empty).\n")
            return 0
        print(f"{'ID':<10} {'DATA':<19} {'TAMANHO':>9}  WORKSPACE")
        for s in shown:
            dt = datetime.datetime.fromtimestamp(s["mtime"]).strftime("%Y-%m-%d %H:%M:%S")
            sz = f"{s['size']}B" if s["size"] < 1024 else f"{s['size'] / 1024:.1f}KB"
            print(f"{s['id'][:8]:<10} {dt:<19} {sz:>9}  {s['workspace']}")
        if hidden > 0:
            sys.stderr.write(f"ℹ️ {hidden} sessão(ões) 0B ocultada(s) (use -a/--include-empty para exibir todas).\n")
        return 0
    if not sessions:
        sys.stderr.write("❌ Nenhuma sessão disponível para exportar.\n")
        return 1
    session = resolve_session(root, sessions, args.session_id or args.session_ref, os.getcwd())
    do_redact = not args.no_redact
    if args.no_redact:
        sys.stderr.write("⚠️ Redação de segredos desativada (--no-redact).\n")
    vault_literals = load_vault_literals() if do_redact else []
    if args.bundle:
        target = args.out_path or f"agy-session-{session['id'][:8]}.tar.gz"
        nfiles, redactions = write_bundle(session, target, args.with_artifacts, do_redact, vault_literals)
        sys.stderr.write(f"✅ Pacote gerado: {target} ({nfiles} arquivo(s), {redactions} redação(ões))\n")
        return 0
    md = render_markdown(session, args.full, args.with_artifacts)
    redactions = 0
    if do_redact:
        md, redactions = redact_text(md, vault_literals)
        if redactions > 0:
            sys.stderr.write(f"🔒 Redação de segredos aplicada: {redactions} ocorrência(s) mascarada(s).\n")
    lines = md.count("\n")
    if args.out_path:
        os.makedirs(os.path.dirname(os.path.abspath(args.out_path)), exist_ok=True)
        with open(args.out_path, "w", encoding="utf-8", newline="") as fp:
            fp.write(md)
        sys.stderr.write(f"✅ Sessão {session['id'][:8]} exportada para {args.out_path} ({lines} linhas, {len(md)} bytes).\n")
        return 0
    if args.stdout or (not args.clip and not sys.stdout.isatty()):
        sys.stdout.write(md)
        return 0
    clip_cmd = next((c for c in (["wl-copy"], ["xclip", "-selection", "clipboard"], ["xsel", "--clipboard", "--input"], ["pbcopy"], ["clip.exe"]) if shutil.which(c[0])), None)
    if clip_cmd:
        subprocess.run(clip_cmd, input=md.encode("utf-8"), check=True)
        sys.stderr.write(f"✅ Sessão {session['id'][:8]} copiada para o clipboard ({lines} linhas, {len(md)} bytes, {redactions} redação(ões)).\n")
        return 0
    sys.stderr.write("❌ Nenhum utilitário de clipboard encontrado (wl-copy, xclip, xsel, pbcopy, clip.exe).\n" if args.clip else "ℹ️ Nenhum clipboard detectado em terminal interativo; use --stdout ou -o <arquivo>.\n")
    return 1


if __name__ == "__main__":
    sys.exit(main())
