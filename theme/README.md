# 🖌️ theme/ — Temas de Prompt & Identidade Visual

Esta pasta gerencia a arquitetura modular de renderização de prompt e estilos visuais (`0644`, carregados via `source`) do **Universal Shell Environment**, com suporte a **Zsh**, **Bash**, **POSIX Sh** e **KornShell (`ksh`)** nos modos **PTY** (gráfico / Nerd Fonts) e **TTY** (console puro ASCII), em paridade visual total com **Fish** (`target/common/fish/prompt.fish`), **NuShell** (`target/common/nushell/env.nu`), **PowerShell** e **CMD/Clink**.

---

## 📁 Arquitetura de Diretórios

A renderização é desacoplada através de helpers compartilhados (`common/`), temas universais (`styles/pty/` e `styles/tty/`) e entrypoints nativos por interpretador:

| Caminho                     | Papel                                                                                                 |
| :-------------------------- | :---------------------------------------------------------------------------------------------------- |
| `common/colors.sh`          | Paleta ANSI e `PROMPT_OS_COLOR` (`red`, `green`, `yellow`, `blue`, `magenta`, `cyan`, `white`)        |
| `common/git.sh`             | Leitura zero-fork de `.git/HEAD` e `.got/head-ref` (com fallback `got info`)                          |
| `styles/pty/single.sh`      | Layout PTY Single (cápsula de ambiente OS/kernel/shell à esquerda + corpo aberto pasta/git)           |
| `styles/pty/single-mini.sh` | Layout PTY Single-Mini (tipografia pura sem cápsulas: shell, pasta e branch; root só pela cor)        |
| `styles/pty/multi.sh`       | Layout PTY Multi (3 linhas completo: relógio, data, kernel, usuário, pasta e branch)                  |
| `styles/pty/multi-mini.sh`  | Layout PTY Multi-Mini (2 linhas compacto em árvore para `zsh`, `bash` e `ksh`)                        |
| `styles/tty/single.sh`      | Layout TTY Single (1 linha ASCII estruturado: `user@host (shell):[pasta] (branch*) $`)                |
| `styles/tty/single-mini.sh` | Layout TTY Single-Mini (1 linha ASCII compacto sem `user@host`: `(shell):[pasta] (branch*) $`)        |
| `zsh.sh`                    | Entrypoint Zsh com proteção anti-injeção `_theme_ps1_*` + escape `%` (preserva glifos PUA)            |
| `bash.sh`                   | Entrypoint Bash com proteção anti-injeção `_theme_ps1_*` + `promptvars`                               |
| `ksh.sh`                    | Entrypoint Ksh (`pdksh`/`oksh`) com escapes hex `\x1b` (`_THEME_ESCAPE`) e delimitadores `\[...\]`    |
| `sh.sh`                     | Entrypoint e motor de buffer do FreeBSD `sh` (`_create_trigger cd git got` preservando `$_exit_code`) |

---

## 🎨 Matriz de Temas (2×2 no PTY + 2 no TTY)

O Universal Shell oferece **4 estilos no PTY** (`multi`, `multi-mini`, `single`, `single-mini`) e **2 estilos ASCII espelhados no TTY** (`single`, `single-mini`):

### 1. PTY — `single` (1 Linha Normal — Cápsula de Ambiente + Corpo Aberto)

- **Visual (Linux):** ` 44  7.2.11  zsh  shell 󰊢 main*  `
- **Visual (BSD / macOS / illumos):** ` 15.1  sh  shell 󰊢 main*  `
- **Descrição:** Cápsula de ambiente à esquerda (`OS [kernel] shell` nas cores canônicas do ecossistema) seguido de corpo aberto próximo ao cursor (` pasta` em amarelo/ciano + `󰊢 branch*` em vermelho/magenta, omitindo usuário comum); privilégios de `root` são sinalizados pelo chevron `` em vermelho.
- **Suporte:** Zsh, Bash, Ksh e **padrão no PTY e TTY do FreeBSD `sh`** quando `PROMPT_BUFFER_LIMIT >= 192`.

### 2. PTY — `single-mini` (1 Linha Mini — Tipografia Pura)

- **Visual:** ` sh  shell 󰊢 main*  `
- **Descrição:** Estilo minimalista sem cápsulas Powerline e sem OS/usuário (` shell` + ` pasta` + `󰊢 branch*` nas cores canônicas do ecossistema), maximizando o espaço horizontal perto do cursor; privilégios de `root` são sinalizados pelo chevron `` em vermelho.
- **Suporte:** Zsh, Bash, Ksh e FreeBSD `sh` (fallback automático quando FreeBSD ≤ 13 ou `PROMPT_BUFFER_LIMIT < 192`).

### 3. PTY — `multi` (Multilinha Normal — 3 Linhas Informativo)

- **Visual (Linux):**
    ```text
     44  7.2.11  zsh
    ┌── 22:30:15─ 17/09/26─ shell─  operator 󰊢 main*
    └─
    ```
- **Visual (BSD / Windows / macOS / illumos):**
    ```text
     15.1  zsh
    ┌── 22:30:15─ 17/09/26─ shell─  operator 󰊢 main*
    └─
    ```
- **Descrição:** Prompt completo de 3 linhas com relógio, calendário, kernel, pasta, usuário e controle de versão.
- **Suporte:** Padrão no PTY de Zsh, Bash, Ksh, Fish, NuShell, PowerShell e CMD/Clink; degrada automaticamente para `single` (ou `single-mini` se `< 192B`) no PTY do FreeBSD `sh` por limitação estrutural da `libedit`.

### 4. PTY — `multi-mini` (Multilinha Mini — 2 Linhas em Árvore)

- **Visual:**
    ```text
    ┌─ 15.1  zsh─ shell─󰊢 main*
    └─
    ```
- **Descrição:** Prompt multilinha compacto de 2 linhas em árvore, mantendo as cápsulas fechadas de OS, shell, diretório e branch (exibindo ` root` apenas sob privilégios elevados).
- **Suporte:** Zsh, Bash, Ksh, Fish, NuShell, PowerShell e CMD/Clink (degrada automaticamente para `single` ou `single-mini` no PTY do FreeBSD `sh` por limitação estrutural da `libedit`).

### 5. TTY — `single` (ASCII Estruturado de 1 Linha)

- **Visual:** `operator@freebsd (sh):[shell] (main*) $ `
- **Descrição:** Prompt ASCII limpo em cores brilhantes para consoles VGA, VT100 ou sessões seriais, destacando usuário (`root@host` e `#` em vermelho sob privilégios elevados), host, shell e branch sem caracteres especiais.
- **Suporte:** Zsh, Bash, Ksh e FreeBSD `sh` (padrão em consoles puros).

### 6. TTY — `single-mini` (ASCII Compacto de 1 Linha)

- **Visual:** `(sh):[shell] (main*) $ `
- **Descrição:** Espelho minimalista do `single` no console bruto: remove `user@host` preservando o identificador do shell, pasta e branch, e sinaliza `root` apenas pelo `#` em vermelho.
- **Suporte:** Zsh, Bash, Ksh e FreeBSD `sh`.

---

## ⚡ Configuração Dinâmica & Segurança

Para alternar entre os temas, exporte `PROMPT_STYLE` (`multi`, `multi-mini`, `single`, `single-mini`) ou `PROMPT_OS_COLOR` (`red`, `green`, `yellow`, `blue`, `magenta`, `cyan`, `white`):

```sh
export PROMPT_STYLE="multi-mini"
export PROMPT_OS_COLOR="blue"
```

### Regras de Auto-Fallback & Invariantes:

1. **Fallback TTY & Cursor:** Se o terminal for um console puro (`_is_raw_tty`), os estilos `multi` e `multi-mini` comutam automaticamente para `single` (ASCII estruturado) e o prompt assegura cursor estático em bloco sólido (`\e%G\e[?16;238;0c` no Linux VT ou `\e[1 q` em PTYs via `$'\e'` / `printf '\x1b[1 q'`), prevenindo pisque e distorções cromáticas.
2. **Proteção contra Injeção em `PS1`:** Zsh protege campos dinâmicos via `_theme_ps1_*` + escape `%` (`[[ -o promptsubst ]]`), preservando glifos PUA sem `\ue62a`; Bash valida `shopt -q promptvars` e referencia variáveis `_theme_ps1_*` sem reavaliação de nomes de diretórios/branches arbitrários.
3. **OpenBSD `pdksh`/`oksh` & Triggers POSIX `sh`:** `ksh.sh` usa escapes hexadecimais `_THEME_ESCAPE` (`printf '\x1b'`, zero notação octal) e delimitadores `\[...\]` suportados nativamente por `dopprompt()` (compatíveis com redesenho multilinha após `prompt_skip`), com `multi` como padrão no PTY; `sh.sh` usa `_create_trigger cd git got` preservando `$_exit_code` e evitando disparo duplo do hook `zoxide`.
4. **Salvaguarda do FreeBSD `sh` (`libedit` estritamente 1 linha):** Como a `libedit` do FreeBSD assume `PS1` de linha única em `re_putc()` e duplica linhas superiores a `\n` em redesenhos completos (`re_refresh` / `CC_REDISPLAY`), `theme/sh.sh` opera estritamente em 1 linha (`single` como padrão no PTY e no TTY bruto quando `PROMPT_BUFFER_LIMIT >= 192`, degradação de `multi`/`multi-mini` para `single`, e auto-fallback para `single-mini` quando `PROMPT_BUFFER_LIMIT < 192`).
5. **Desempenho Zero-I/O:** Leitura direta de `.git/HEAD` e `.got/head-ref` (fallback `got info`) e renderização 100% em memória garantem latência < 32ms (classificação ULTRA).

Consulte a documentação completa em **[docs/THEMES.md](../docs/THEMES.md)**.
