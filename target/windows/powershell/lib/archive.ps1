# ----------------------------------------------------------------
# Module: PowerShell Archive & Extract Engine (Standalone/Lazy)
# ----------------------------------------------------------------
if (-not (Get-Command _ui_err -ErrorAction SilentlyContinue)) {
	function _ui_err([string]$msg) { [Console]::Error.WriteLine("$([char]27)[1;31m  ❌$([char]27)[0m $msg") }
	function _ui_ok([string]$msg) { Write-Host "$([char]27)[1;32m  ✅$([char]27)[0m $msg" }
	function _ui_step([string]$msg) { Write-Host "$([char]27)[1;34m==>$([char]27)[0m $msg" }
	function _ui_sub([string]$msg) { Write-Host "$([char]27)[36m  ↳$([char]27)[0m $msg" }
	function _ui_info([string]$msg) { Write-Host "$([char]27)[33m  ℹ$([char]27)[0m $msg" }
}

function _Mkar-Fail([string]$message) {
	_ui_err $message
	$global:LASTEXITCODE = 1
}

function _Extract-PrintHelp {
	Write-Host @"
Uso: extract-archive [opções] <arquivo> [arquivo...]
     extract [opções] <arquivo> [arquivo...]
     x [opções] <arquivo> [arquivo...]

Descompacta arquivos .zip, .tar, .tar.gz/.tgz, .tar.xz/.txz, .tar.bz2/.tbz2,
.tar.zst/.tzst, .tar.lz4/.tlz4, .tar.br/.tbr, .tar.lz/.tlz, .tar.lzma,
.tar.lzo/.tlzo, .tar.Z, streams (.gz, .bz2, .xz, .zst, .lz4, .br, .lz,
.lzma, .lzo, .Z), .7z e .rar com cascata automática de fallbacks.

Opções:
  -C, --directory <dir>  Diretório de destino (padrão: diretório atual)
  -q, --quiet            Reduz saída informativa no sucesso
  -h, --help             Exibe esta ajuda
"@
}

function _Extract-TryDotNetZip([string]$archiveFile, [string]$destDir) {
	try {
		Add-Type -AssemblyName System.IO.Compression -ErrorAction Stop
		Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
		$destFull = [System.IO.Path]::GetFullPath($destDir).TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
		$zip = [System.IO.Compression.ZipFile]::OpenRead($archiveFile)
		try {
			foreach ($entry in $zip.Entries) {
				$rel = $entry.FullName.Replace('/', [System.IO.Path]::DirectorySeparatorChar)
				$targetPath = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($destDir, $rel))
				if (-not $targetPath.StartsWith($destFull, [System.StringComparison]::OrdinalIgnoreCase)) {
					return $false
				}
				if ($entry.FullName.EndsWith("/") -or $entry.FullName.EndsWith("\")) {
					[System.IO.Directory]::CreateDirectory($targetPath) | Out-Null
					continue
				}
				$parentDir = [System.IO.Path]::GetDirectoryName($targetPath)
				if ($parentDir -and -not [System.IO.Directory]::Exists($parentDir)) {
					[System.IO.Directory]::CreateDirectory($parentDir) | Out-Null
				}
				$inStream = $entry.Open()
				try {
					$outStream = [System.IO.File]::Create($targetPath)
					try {
						$inStream.CopyTo($outStream)
					} finally {
						$outStream.Dispose()
					}
				} finally {
					$inStream.Dispose()
				}
			}
		} finally {
			$zip.Dispose()
		}
		return $true
	} catch {
		return $false
	}
}

function _Extract-TryDotNetGunzip([string]$inputFile, [string]$outputFile) {
	if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
	try {
		$inStream = [System.IO.File]::OpenRead($inputFile)
		try {
			$gzStream = New-Object System.IO.Compression.GZipStream($inStream, [System.IO.Compression.CompressionMode]::Decompress)
			try {
				$outStream = [System.IO.File]::Create($outputFile)
				try {
					$gzStream.CopyTo($outStream)
				} finally {
					$outStream.Dispose()
				}
			} finally {
				$gzStream.Dispose()
			}
		} finally {
			$inStream.Dispose()
		}
		return [System.IO.File]::Exists($outputFile)
	} catch {
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
		return $false
	}
}

function _Extract-TryTarUnpack([string]$tarFile, [string]$destDir, [string[]]$extraFlags) {
	$tarExe = _Mkar-FindTool @("bsdtar", "tar.exe", "tar")
	if (-not $tarExe) { return $false }
	$argsList = @()
	if ($extraFlags) { $argsList += $extraFlags }
	$argsList += @("-xf", $tarFile, "-C", $destDir)
	& $tarExe @argsList 2>$null
	return ($LASTEXITCODE -eq 0)
}

function _Extract-TrySevenZip([string]$archiveFile, [string]$destDir) {
	$sevenZip = _Mkar-FindTool @("7zz", "7z", "7za")
	if (-not $sevenZip) { return $false }
	& $sevenZip x -y "-o$destDir" $archiveFile >$null 2>&1
	return ($LASTEXITCODE -eq 0)
}

function _Extract-PythonArchive([string]$kind, [string]$srcFile, [string]$destDir, [string]$outName) {
	$py = _Mkar-FindPython
	if (-not $py) { return $false }
	$code = @'
import bz2, gzip, io, lzma, os, re, shutil, sys, tarfile, zipfile
from pathlib import Path, PurePosixPath

kind, src_path, dest_dir, out_name = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]

def is_unsafe(member_name):
    norm = member_name.replace("\\", "/")
    if norm.startswith("/") or re.match(r"^[A-Za-z]:", norm):
        return True
    return ".." in PurePosixPath(norm).parts

def decompress_payload(stream_kind, path_str):
    if stream_kind == "gz":
        with gzip.open(path_str, "rb") as fp: return fp.read()
    if stream_kind == "bz2":
        with bz2.open(path_str, "rb") as fp: return fp.read()
    if stream_kind == "xz":
        with lzma.open(path_str, "rb", format=lzma.FORMAT_XZ) as fp: return fp.read()
    if stream_kind == "lzma":
        with lzma.open(path_str, "rb", format=lzma.FORMAT_AUTO) as fp: return fp.read()
    raw = Path(path_str).read_bytes()
    if stream_kind == "br":
        for mod_name in ("brotli", "brotlicffi"):
            try: return __import__(mod_name).decompress(raw)
            except Exception: pass
        raise RuntimeError("brotli unavailable")
    if stream_kind == "zst":
        try:
            from compression import zstd as std_zstd
            return std_zstd.decompress(raw)
        except Exception:
            import zstandard
            return zstandard.ZstdDecompressor().stream_reader(io.BytesIO(raw)).read()
    if stream_kind == "lz4":
        import lz4.frame
        return lz4.frame.decompress(raw)
    raise RuntimeError("unsupported")

def unpack_tar(tf, dest_root):
    for m in tf.getmembers():
        if is_unsafe(m.name): raise RuntimeError(m.name)
    for m in tf.getmembers():
        target = dest_root / PurePosixPath(m.name.replace("\\", "/"))
        if m.isdir():
            target.mkdir(parents=True, exist_ok=True)
        elif m.isfile():
            target.parent.mkdir(parents=True, exist_ok=True)
            ex = tf.extractfile(m)
            if ex is not None:
                with open(target, "wb") as out_fp: shutil.copyfileobj(ex, out_fp)

dest_root = Path(dest_dir).resolve()
dest_root.mkdir(parents=True, exist_ok=True)
if kind == "zip":
    with zipfile.ZipFile(src_path, "r") as zf:
        for info in zf.infolist():
            if is_unsafe(info.filename): raise RuntimeError(info.filename)
            target = dest_root / PurePosixPath(info.filename.replace("\\", "/"))
            if info.is_dir():
                target.mkdir(parents=True, exist_ok=True)
            else:
                target.parent.mkdir(parents=True, exist_ok=True)
                with zf.open(info, "r") as s, open(target, "wb") as d: shutil.copyfileobj(s, d)
elif kind == "tar":
    with tarfile.open(src_path, "r:") as tf: unpack_tar(tf, dest_root)
elif kind.startswith("tar:"):
    data = decompress_payload(kind.split(":", 1)[1], src_path)
    with tarfile.open(fileobj=io.BytesIO(data), mode="r:") as tf: unpack_tar(tf, dest_root)
elif kind.startswith("stream:"):
    data = decompress_payload(kind.split(":", 1)[1], src_path)
    (dest_root / out_name).write_bytes(data)
else:
    sys.exit(1)
'@
	$allArgs = $py.Prefix + @("-c", $code, $kind, $srcFile, $destDir, $outName)
	& $py.Exe @allArgs 2>$null
	return ($LASTEXITCODE -eq 0)
}

function _Extract-DecompressStream([string]$kind, [string]$srcFile, [string]$outFile) {
	$candidates = switch ($kind) {
		"gz"   { @( @{ Bin = "pigz"; Args = @("-dc") }, @{ Bin = "gzip"; Args = @("-dc") } ) }
		"bz2"  { @( @{ Bin = "pbzip2"; Args = @("-dc") }, @{ Bin = "lbzip2"; Args = @("-dc") }, @{ Bin = "bzip2"; Args = @("-dc") } ) }
		"xz"   { @( @{ Bin = "xz"; Args = @("-dc") } ) }
		"zst"  { @( @{ Bin = "zstd"; Args = @("-dc") }, @{ Bin = "unzstd"; Args = @("-c") } ) }
		"lz4"  { @( @{ Bin = "lz4"; Args = @("-dc") }, @{ Bin = "unlz4"; Args = @("-c") } ) }
		"br"   { @( @{ Bin = "brotli"; Args = @("-dc") } ) }
		"lz"   { @( @{ Bin = "plzip"; Args = @("-dc") }, @{ Bin = "lzip"; Args = @("-dc") } ) }
		"lzma" { @( @{ Bin = "lzma"; Args = @("-dc") }, @{ Bin = "xz"; Args = @("--format=lzma", "-dc") } ) }
		"lzo"  { @( @{ Bin = "lzop"; Args = @("-dc") } ) }
		"Z"    { @( @{ Bin = "uncompress"; Args = @("-c") }, @{ Bin = "gzip"; Args = @("-dc") } ) }
		default { @() }
	}
	foreach ($step in $candidates) {
		$binPath = _Mkar-FindTool @($step.Bin)
		if ($binPath -and (_Mkar-InvokeStreamCompressor $binPath $step.Args $srcFile $outFile)) {
			return $true
		}
	}
	if ($kind -eq "gz" -and (_Extract-TryDotNetGunzip $srcFile $outFile)) {
		return $true
	}
	return $false
}

function _Extract-TarCompressed([string]$kind, [string]$srcFile, [string]$destDir) {
	$nativeFlag = switch ($kind) {
		"gz"  { @("-z") }
		"bz2" { @("-j") }
		"xz"  { @("-J") }
		"Z"   { @("-Z") }
		default { @() }
	}
	if (_Extract-TryTarUnpack $srcFile $destDir $nativeFlag) { return $true }
	if ($nativeFlag.Count -gt 0 -and (_Extract-TryTarUnpack $srcFile $destDir @())) { return $true }

	$workDir = [System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), "extar_" + [System.Guid]::NewGuid().ToString("N"))
	[System.IO.Directory]::CreateDirectory($workDir) | Out-Null
	try {
		$tmpTar = [System.IO.Path]::Combine($workDir, "payload.tar")
		if (_Extract-DecompressStream $kind $srcFile $tmpTar) {
			if (_Extract-TryTarUnpack $tmpTar $destDir @()) { return $true }
			if (_Extract-PythonArchive "tar" $tmpTar $destDir "") { return $true }
		}
	} finally {
		if ([System.IO.Directory]::Exists($workDir)) {
			Remove-Item -LiteralPath $workDir -Recurse -Force -ErrorAction SilentlyContinue
		}
	}

	if (_Extract-PythonArchive "tar:$kind" $srcFile $destDir "") { return $true }
	return $false
}

function _Extract-SingleFile([string]$file, [string]$destDir, [bool]$quiet) {
	if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
		_Mkar-Fail "Arquivo '$file' não encontrado."
		return $false
	}
	$fullFile = (Resolve-Path -LiteralPath $file).ProviderPath
	$lower = $fullFile.ToLowerInvariant()
	$baseName = [System.IO.Path]::GetFileName($fullFile)
	$ok = $false

	if ($lower.EndsWith(".zip")) {
		if (_Extract-TryDotNetZip $fullFile $destDir) { $ok = $true }
		elseif (_Extract-TryTarUnpack $fullFile $destDir @()) { $ok = $true }
		elseif (_Extract-TrySevenZip $fullFile $destDir) { $ok = $true }
		elseif (_Extract-PythonArchive "zip" $fullFile $destDir "") { $ok = $true }
		else {
			try {
				Expand-Archive -LiteralPath $fullFile -DestinationPath $destDir -Force -ErrorAction Stop
				$ok = $true
			} catch {
			}
		}
	} elseif ($lower.EndsWith(".tar.gz") -or $lower.EndsWith(".tgz")) {
		$ok = _Extract-TarCompressed "gz" $fullFile $destDir
	} elseif ($lower.EndsWith(".tar.bz2") -or $lower.EndsWith(".tbz2")) {
		$ok = _Extract-TarCompressed "bz2" $fullFile $destDir
	} elseif ($lower.EndsWith(".tar.xz") -or $lower.EndsWith(".txz")) {
		$ok = _Extract-TarCompressed "xz" $fullFile $destDir
	} elseif ($lower.EndsWith(".tar.zst") -or $lower.EndsWith(".tzst")) {
		$ok = _Extract-TarCompressed "zst" $fullFile $destDir
	} elseif ($lower.EndsWith(".tar.lz4") -or $lower.EndsWith(".tlz4")) {
		$ok = _Extract-TarCompressed "lz4" $fullFile $destDir
	} elseif ($lower.EndsWith(".tar.br") -or $lower.EndsWith(".tbr")) {
		$ok = _Extract-TarCompressed "br" $fullFile $destDir
	} elseif ($lower.EndsWith(".tar.lz") -or $lower.EndsWith(".tlz")) {
		$ok = _Extract-TarCompressed "lz" $fullFile $destDir
	} elseif ($lower.EndsWith(".tar.lzma")) {
		$ok = _Extract-TarCompressed "lzma" $fullFile $destDir
	} elseif ($lower.EndsWith(".tar.lzo") -or $lower.EndsWith(".tlzo")) {
		$ok = _Extract-TarCompressed "lzo" $fullFile $destDir
	} elseif ($fullFile.EndsWith(".tar.Z")) {
		$ok = _Extract-TarCompressed "Z" $fullFile $destDir
	} elseif ($lower.EndsWith(".tar")) {
		if (_Extract-TryTarUnpack $fullFile $destDir @()) { $ok = $true }
		elseif (_Extract-TrySevenZip $fullFile $destDir) { $ok = $true }
		elseif (_Extract-PythonArchive "tar" $fullFile $destDir "") { $ok = $true }
	} elseif ($lower -match '\.(gz|bz2|xz|zst|lz4|br|lz|lzma|lzo)$' -or $fullFile.EndsWith(".Z")) {
		$streamKind = if ($fullFile.EndsWith(".Z")) { "Z" } else { $Matches[1] }
		$stem = [System.IO.Path]::GetFileNameWithoutExtension($baseName)
		$outFile = [System.IO.Path]::Combine($destDir, $stem)
		if (_Extract-DecompressStream $streamKind $fullFile $outFile) { $ok = $true }
		elseif (_Extract-PythonArchive "stream:$streamKind" $fullFile $destDir $stem) { $ok = $true }
	} elseif ($lower.EndsWith(".7z")) {
		if (_Extract-TrySevenZip $fullFile $destDir) { $ok = $true }
		elseif (_Extract-TryTarUnpack $fullFile $destDir @()) { $ok = $true }
	} elseif ($lower.EndsWith(".rar")) {
		$unrar = _Mkar-FindTool @("unrar")
		if ($unrar) {
			& $unrar x -o+ $fullFile "$destDir\" >$null 2>&1
			if ($LASTEXITCODE -eq 0) { $ok = $true }
		}
		if (-not $ok -and (_Extract-TrySevenZip $fullFile $destDir)) { $ok = $true }
		if (-not $ok -and (_Extract-TryTarUnpack $fullFile $destDir @())) { $ok = $true }
	} else {
		_Mkar-Fail "Formato não suportado para extração: '$file'"
		return $false
	}

	if (-not $ok) {
		_Mkar-Fail "Falha ao extrair '$file' (ferramenta compatível indisponível ou arquivo corrompido)."
		return $false
	}
	if (-not $quiet) { _ui_ok "Extraído com sucesso: $file -> $destDir" }
	return $true
}

function Invoke-ExtractArchive {
	$rawArgs = @($args)
	$destDir = "."
	$quiet = $false
	$endOfOptions = $false
	$files = New-Object System.Collections.Generic.List[string]

	$index = 0
	while ($index -lt $rawArgs.Count) {
		$token = [string]$rawArgs[$index]
		if ($endOfOptions) {
			$files.Add($token)
			$index++
			continue
		}
		if ($token -eq "-h" -or $token -eq "--help") {
			_Extract-PrintHelp
			$global:LASTEXITCODE = 0
			return
		} elseif ($token -eq "-C" -or $token -eq "--directory") {
			if ($index + 1 -ge $rawArgs.Count) {
				_Mkar-Fail "A opção '$token' requer um diretório de destino."
				return
			}
			$destDir = [string]$rawArgs[$index + 1]
			$index += 2
		} elseif ($token.StartsWith("--directory=")) {
			$destDir = $token.Substring(12)
			$index++
		} elseif ($token -eq "-q" -or $token -eq "--quiet") {
			$quiet = $true
			$index++
		} elseif ($token -eq "--") {
			$endOfOptions = $true
			$index++
		} elseif ($token.StartsWith("-")) {
			_Mkar-Fail "Opção desconhecida: '$token' (use -h para ajuda)"
			return
		} else {
			$files.Add($token)
			$index++
		}
	}

	if ($files.Count -eq 0) {
		_Mkar-Fail "Uso: extract [-C <dir>] <arquivo> [arquivo...]"
		return
	}

	$invokedPwd = (Get-Location).ProviderPath
	if (-not [System.IO.Path]::IsPathRooted($destDir)) {
		$destDir = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($invokedPwd, $destDir))
	} else {
		$destDir = [System.IO.Path]::GetFullPath($destDir)
	}
	if (-not [System.IO.Directory]::Exists($destDir)) {
		[System.IO.Directory]::CreateDirectory($destDir) | Out-Null
	}

	$allOk = $true
	foreach ($item in $files) {
		if (-not (_Extract-SingleFile $item $destDir $quiet)) {
			$allOk = $false
		}
	}
	if ($allOk) {
		$global:LASTEXITCODE = 0
	} else {
		$global:LASTEXITCODE = 1
	}
}
### --------------------------------
### CLEAN ARCHIVE BUILDER
### --------------------------------
function _Mkar-PrintHelp {
	Write-Host @"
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
"@
}

function _Mkar-NormalizeFormat([string]$rawFormat) {
	if ([string]::IsNullOrWhiteSpace($rawFormat)) { return $null }
	switch -CaseSensitive ($rawFormat) {
		"tZ" { return "tZ" }
		"Z" { return "tZ" }
		"tar.Z" { return "tZ" }
		".tar.Z" { return "tZ" }
	}
	switch ($rawFormat.ToLowerInvariant()) {
		"zip" { return "zip" }
		".zip" { return "zip" }
		"tar" { return "tar" }
		".tar" { return "tar" }
		"tgz" { return "tgz" }
		"tar.gz" { return "tgz" }
		".tar.gz" { return "tgz" }
		"gz" { return "tgz" }
		"gzip" { return "tgz" }
		"txz" { return "txz" }
		"tar.xz" { return "txz" }
		".tar.xz" { return "txz" }
		"xz" { return "txz" }
		"tbz2" { return "tbz2" }
		"tar.bz2" { return "tbz2" }
		".tar.bz2" { return "tbz2" }
		"bz2" { return "tbz2" }
		"bzip2" { return "tbz2" }
		"tzst" { return "tzst" }
		"tar.zst" { return "tzst" }
		".tar.zst" { return "tzst" }
		"zst" { return "tzst" }
		"zstd" { return "tzst" }
		"tlz4" { return "tlz4" }
		"tar.lz4" { return "tlz4" }
		".tar.lz4" { return "tlz4" }
		"lz4" { return "tlz4" }
		"tbr" { return "tbr" }
		"tar.br" { return "tbr" }
		".tar.br" { return "tbr" }
		"br" { return "tbr" }
		"brotli" { return "tbr" }
		"tlz" { return "tlz" }
		"tar.lz" { return "tlz" }
		".tar.lz" { return "tlz" }
		"lz" { return "tlz" }
		"lzip" { return "tlz" }
		"tlzma" { return "tlzma" }
		"tar.lzma" { return "tlzma" }
		".tar.lzma" { return "tlzma" }
		"lzma" { return "tlzma" }
		"tlzo" { return "tlzo" }
		"tar.lzo" { return "tlzo" }
		".tar.lzo" { return "tlzo" }
		"lzo" { return "tlzo" }
		"lzop" { return "tlzo" }
		"tz" { return "tZ" }
		"compress" { return "tZ" }
		default { return $null }
	}
}

function _Mkar-FormatExtension([string]$format) {
	switch -CaseSensitive ($format) {
		"zip" { return ".zip" }
		"tar" { return ".tar" }
		"tgz" { return ".tar.gz" }
		"txz" { return ".tar.xz" }
		"tbz2" { return ".tar.bz2" }
		"tzst" { return ".tar.zst" }
		"tlz4" { return ".tar.lz4" }
		"tbr" { return ".tar.br" }
		"tlz" { return ".tar.lz" }
		"tlzma" { return ".tar.lzma" }
		"tlzo" { return ".tar.lzo" }
		"tZ" { return ".tar.Z" }
		default { return $null }
	}
}

function _Mkar-InferFormatFromPath([string]$pathValue) {
	if ([string]::IsNullOrWhiteSpace($pathValue)) { return $null }
	if ($pathValue.EndsWith(".tar.Z", [System.StringComparison]::Ordinal)) { return "tZ" }
	$lower = $pathValue.ToLowerInvariant()
	if ($lower.EndsWith(".tar.gz") -or $lower.EndsWith(".tgz")) { return "tgz" }
	if ($lower.EndsWith(".tar.xz") -or $lower.EndsWith(".txz")) { return "txz" }
	if ($lower.EndsWith(".tar.bz2") -or $lower.EndsWith(".tbz2")) { return "tbz2" }
	if ($lower.EndsWith(".tar.zst") -or $lower.EndsWith(".tzst")) { return "tzst" }
	if ($lower.EndsWith(".tar.lz4") -or $lower.EndsWith(".tlz4")) { return "tlz4" }
	if ($lower.EndsWith(".tar.br") -or $lower.EndsWith(".tbr")) { return "tbr" }
	if ($lower.EndsWith(".tar.lz") -or $lower.EndsWith(".tlz")) { return "tlz" }
	if ($lower.EndsWith(".tar.lzma")) { return "tlzma" }
	if ($lower.EndsWith(".tar.lzo") -or $lower.EndsWith(".tlzo")) { return "tlzo" }
	if ($lower.EndsWith(".tar.z")) { return "tZ" }
	if ($lower.EndsWith(".tar")) { return "tar" }
	if ($lower.EndsWith(".zip")) { return "zip" }
	return $null
}

function _Mkar-PromptFormat {
	if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) {
		return "zip"
	}
	_ui_step "Escolha o formato do arquivo (Enter = 0):"
	Write-Host "  [0]  zip (.zip) [padrão]"
	Write-Host "  [1]  tar (.tar)"
	Write-Host "  [2]  tar.gz (.tar.gz)"
	Write-Host "  [3]  tar.xz (.tar.xz)"
	Write-Host "  [4]  tar.bz2 (.tar.bz2)"
	Write-Host "  [5]  tar.zst (.tar.zst)"
	Write-Host "  [6]  tar.lz4 (.tar.lz4)"
	Write-Host "  [7]  tar.br (.tar.br)"
	Write-Host "  [8]  tar.lz (.tar.lz)"
	Write-Host "  [9]  tar.lzma (.tar.lzma)"
	Write-Host "  [10] tar.lzo (.tar.lzo)"
	Write-Host "  [11] tar.Z (.tar.Z)"
	$choice = Read-Host "Formato [0]"
	if ($null -eq $choice) { return $null }
	$trimmed = $choice.Trim()
	switch ($trimmed) {
		"" { return "zip" }
		"0" { return "zip" }
		"1" { return "tar" }
		"2" { return "tgz" }
		"3" { return "txz" }
		"4" { return "tbz2" }
		"5" { return "tzst" }
		"6" { return "tlz4" }
		"7" { return "tbr" }
		"8" { return "tlz" }
		"9" { return "tlzma" }
		"10" { return "tlzo" }
		"11" { return "tZ" }
	}
	$resolved = _Mkar-NormalizeFormat $trimmed
	if ($resolved) { return $resolved }
	_ui_err "Formato inválido: '$trimmed'"
	return $null
}

function _Mkar-IsGitMetadata([string]$relativePath) {
	$norm = $relativePath.Replace('\', '/')
	if ($norm -eq ".git") { return $true }
	if ($norm.StartsWith(".git/") -or $norm.EndsWith("/.git") -or $norm.Contains("/.git/")) { return $true }
	return $false
}

function _Mkar-MatchesGlob([string]$relativePath, [string]$pattern) {
	$clean = $pattern.Replace('\', '/').Trim()
	while ($clean.StartsWith("./")) { $clean = $clean.Substring(2) }
	$clean = $clean.TrimEnd('/')
	if ([string]::IsNullOrEmpty($clean)) { return $false }
	$norm = $relativePath.Replace('\', '/')
	$baseName = [System.IO.Path]::GetFileName($norm)
	if ($norm -like $clean) { return $true }
	if ($norm -like "$clean/*") { return $true }
	if ($norm -like "*/$clean") { return $true }
	if ($norm -like "*/$clean/*") { return $true }
	if ($baseName -like $clean) { return $true }
	return $false
}

function _Mkar-MatchesAnyPattern([string]$relativePath, [string[]]$patterns) {
	foreach ($pat in $patterns) {
		if (_Mkar-MatchesGlob $relativePath $pat) { return $true }
	}
	return $false
}

function _Mkar-IsDefaultIgnored([string]$relativePath) {
	$norm = $relativePath.Replace('\', '/')
	$wrapped = "/$norm/"
	$ignoredDirs = @(
		"/.git/", "/.svn/", "/.hg/", "/.bzr/", "/_darcs/", "/.fossil-settings/",
		"/__pycache__/", "/.pytest_cache/", "/.mypy_cache/", "/.ruff_cache/",
		"/.tox/", "/.nox/", "/.cache/", "/.parcel-cache/", "/.eslintcache/",
		"/node_modules/", "/.venv/", "/venv/", "/.direnv/",
		"/.build/", "/CMakeFiles/", "/.cmake/", "/.gradle/", "/.next/", "/.nuxt/",
		"/.turbo/", "/.svelte-kit/", "/.angular/", "/.vite/", "/.output/",
		"/zig-cache/", "/.zig-cache/", "/zig-out/", "/DerivedData/", "/.dart_tool/",
		"/.eggs/", "/.vs/"
	)
	foreach ($dirToken in $ignoredDirs) {
		if ($wrapped.IndexOf($dirToken, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
			return $true
		}
	}
	if ($wrapped -like "*.egg-info/*" -or $wrapped -like "*.dSYM/*") {
		return $true
	}
	$baseName = [System.IO.Path]::GetFileName($norm)
	$ignoredFilePatterns = @(
		".git", ".DS_Store", "Thumbs.db", "Desktop.ini",
		"*.swp", "*.swo", "*~", "*.tmp", "*.bak", "*.orig", "*.rej",
		"*.o", "*.obj", "*.a", "*.lib", "*.so", "*.so.*", "*.dylib", "*.dll", "*.exe", "*.pdb", "*.ilk", "*.exp",
		"*.pyc", "*.pyo", "*.pyd", "*.class", "*.beam", "*.elc", "*.hi", "*.cmi", "*.cmo", "*.cmx", "*.rlib", "*.rmeta",
		"*.suo", "*.user", "*.core", "core.*"
	)
	foreach ($filePat in $ignoredFilePatterns) {
		if ($baseName -like $filePat) { return $true }
	}
	return $false
}

function _Mkar-RunGitLines([string]$workingDir, [string[]]$gitArgs) {
	$gitCmd = Get-Command git -ErrorAction SilentlyContinue
	if (-not $gitCmd) { return @() }
	$psi = New-Object System.Diagnostics.ProcessStartInfo
	$psi.FileName = $gitCmd.Source
	$escaped = @("-C", $workingDir, "-c", "core.quotePath=false") + $gitArgs | ForEach-Object {
		'"' + $_.Replace('"', '\"') + '"'
	}
	$psi.Arguments = ($escaped -join ' ')
	$psi.UseShellExecute = $false
	$psi.RedirectStandardOutput = $true
	$psi.RedirectStandardError = $true
	$psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
	$psi.CreateNoWindow = $true
	$proc = [System.Diagnostics.Process]::Start($psi)
	$stderrTask = $proc.StandardError.ReadToEndAsync()
	$stdout = $proc.StandardOutput.ReadToEnd()
	$proc.WaitForExit()
	$null = $stderrTask.GetAwaiter().GetResult()
	if ($proc.ExitCode -ne 0) { return @() }
	$result = New-Object System.Collections.Generic.List[string]
	foreach ($line in ($stdout -split "`r?`n")) {
		if (-not [string]::IsNullOrEmpty($line)) {
			$result.Add($line.Replace('\', '/'))
		}
	}
	return $result.ToArray()
}

function _Mkar-EmitGitTree([string]$directory, [string]$prefix, [System.Collections.Generic.List[string]]$collector) {
	$entries = @(_Mkar-RunGitLines $directory @("ls-files", "--cached", "--others", "--exclude-standard"))
	foreach ($entry in $entries) {
		$fullPath = [System.IO.Path]::Combine($directory, $entry.Replace('/', [System.IO.Path]::DirectorySeparatorChar))
		if ([System.IO.File]::Exists($fullPath)) {
			$collector.Add("$prefix$entry")
		} elseif ([System.IO.Directory]::Exists($fullPath)) {
			$dirInfo = New-Object System.IO.DirectoryInfo($fullPath)
			if (($dirInfo.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
			$subGit = [System.IO.Path]::Combine($fullPath, ".git")
			if ([System.IO.File]::Exists($subGit) -or [System.IO.Directory]::Exists($subGit)) {
				_Mkar-EmitGitTree $fullPath "$prefix$entry/" $collector
			}
		}
	}
}

function _Mkar-WalkDirectory([string]$rootAbs, [string]$currentAbs, [bool]$pruneDefaults, [System.Collections.Generic.List[string]]$collector) {
	$pruneSet = @(
		".git", ".svn", ".hg", ".bzr", "_darcs", ".fossil-settings",
		"__pycache__", ".pytest_cache", ".mypy_cache", ".ruff_cache",
		".tox", ".nox", ".cache", ".parcel-cache", ".eslintcache",
		"node_modules", ".venv", "venv", ".direnv",
		".build", "CMakeFiles", ".cmake", ".gradle", ".next", ".nuxt",
		".turbo", ".svelte-kit", ".angular", ".vite", ".output",
		"zig-cache", ".zig-cache", "zig-out", "DerivedData", ".dart_tool",
		".eggs", ".vs"
	)
	try {
		foreach ($filePath in [System.IO.Directory]::GetFiles($currentAbs)) {
			$rel = $filePath.Substring($rootAbs.Length).TrimStart('\', '/').Replace('\', '/')
			if (-not (_Mkar-IsGitMetadata $rel)) {
				$collector.Add($rel)
			}
		}
		foreach ($subDir in [System.IO.Directory]::GetDirectories($currentAbs)) {
			$subDirInfo = New-Object System.IO.DirectoryInfo($subDir)
			if (($subDirInfo.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
			$dirName = [System.IO.Path]::GetFileName($subDir)
			if ($dirName -eq ".git") { continue }
			if ($pruneDefaults) {
				$shouldSkip = $false
				foreach ($p in $pruneSet) {
					if ($dirName.Equals($p, [System.StringComparison]::OrdinalIgnoreCase)) {
						$shouldSkip = $true
						break
					}
				}
				if ($shouldSkip -or $dirName -like "*.egg-info" -or $dirName -like "*.dSYM") { continue }
			}
			_Mkar-WalkDirectory $rootAbs $subDir $pruneDefaults $collector
		}
	} catch {
	}
}

function _Mkar-CollectFiles([string]$targetAbs, [string]$targetBase, [string]$selfRelative, [bool]$includeAll, [string[]]$excludePatterns, [string[]]$includePatterns) {
	$raw = New-Object System.Collections.Generic.List[string]
	$isGitRepo = $false
	if (-not $includeAll -and (Get-Command git -ErrorAction SilentlyContinue)) {
		$checkGit = @(_Mkar-RunGitLines $targetAbs @("rev-parse", "--is-inside-work-tree"))
		if ($checkGit.Count -gt 0 -and ([string]$checkGit[0]).Trim() -eq "true") {
			$isGitRepo = $true
		}
	}

	if ($isGitRepo) {
		_Mkar-EmitGitTree $targetAbs "" $raw
		if ($includePatterns.Count -gt 0) {
			$ignoredEntries = @(_Mkar-RunGitLines $targetAbs @("ls-files", "--others", "--ignored", "--exclude-standard"))
			foreach ($ignored in $ignoredEntries) {
				$full = [System.IO.Path]::Combine($targetAbs, $ignored.Replace('/', [System.IO.Path]::DirectorySeparatorChar))
				if ([System.IO.File]::Exists($full) -and (_Mkar-MatchesAnyPattern $ignored $includePatterns)) {
					$raw.Add($ignored)
				}
			}
		}
	} else {
		$pruneDefaults = (-not $includeAll) -and ($includePatterns.Count -eq 0)
		$walked = New-Object System.Collections.Generic.List[string]
		_Mkar-WalkDirectory $targetAbs $targetAbs $pruneDefaults $walked
		foreach ($cand in $walked) {
			if ($includeAll) {
				$raw.Add($cand)
			} elseif ($includePatterns.Count -gt 0 -and (_Mkar-MatchesAnyPattern $cand $includePatterns)) {
				$raw.Add($cand)
			} elseif (-not (_Mkar-IsDefaultIgnored $cand)) {
				$raw.Add($cand)
			}
		}
	}

	$seen = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::Ordinal)
	$final = New-Object System.Collections.Generic.List[string]
	foreach ($item in $raw) {
		$norm = $item.Replace('\', '/')
		if ([string]::IsNullOrEmpty($norm)) { continue }
		if (_Mkar-IsGitMetadata $norm) { continue }
		if (-not [string]::IsNullOrEmpty($selfRelative) -and $norm.Equals($selfRelative, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
		if ($excludePatterns.Count -gt 0 -and (_Mkar-MatchesAnyPattern $norm $excludePatterns)) { continue }
		if ($seen.Add($norm)) {
			$final.Add("$targetBase/$norm")
		}
	}
	$final.Sort([System.StringComparer]::Ordinal)
	return $final.ToArray()
}

function _Mkar-IsNonEmptyFile([string]$pathValue) {
	return ([System.IO.File]::Exists($pathValue) -and ((Get-Item -LiteralPath $pathValue).Length -gt 0))
}

function _Mkar-FindTool([string[]]$candidates) {
	foreach ($candidate in $candidates) {
		$cmd = Get-Command $candidate -ErrorAction SilentlyContinue
		if ($cmd) { return $cmd.Source }
	}
	return $null
}

function _Mkar-FindPython {
	foreach ($candidate in @("python3", "python", "py")) {
		$cmd = Get-Command $candidate -ErrorAction SilentlyContinue
		if ($cmd) {
			if ($candidate -eq "py") {
				return @{ Exe = $cmd.Source; Prefix = @("-3") }
			}
			return @{ Exe = $cmd.Source; Prefix = @() }
		}
	}
	return $null
}

function _Mkar-InvokeStreamCompressor([string]$binaryPath, [string[]]$binaryArgs, [string]$inputFile, [string]$outputFile) {
	if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
	try {
		$psi = New-Object System.Diagnostics.ProcessStartInfo
		$psi.FileName = $binaryPath
		$psi.Arguments = ($binaryArgs -join ' ')
		$psi.UseShellExecute = $false
		$psi.RedirectStandardInput = $true
		$psi.RedirectStandardOutput = $true
		$psi.RedirectStandardError = $true
		$psi.CreateNoWindow = $true
		$proc = [System.Diagnostics.Process]::Start($psi)
		$outStream = [System.IO.File]::Create($outputFile)
		try {
			$copyOutTask = $proc.StandardOutput.BaseStream.CopyToAsync($outStream)
			$errTask = $proc.StandardError.ReadToEndAsync()
			$inStream = [System.IO.File]::OpenRead($inputFile)
			try {
				$inStream.CopyTo($proc.StandardInput.BaseStream)
			} finally {
				$inStream.Dispose()
				$proc.StandardInput.Close()
			}
			$copyOutTask.Wait()
			$errTask.Wait()
			$proc.WaitForExit()
		} finally {
			$outStream.Dispose()
		}
		if ($proc.ExitCode -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile)) { return $true }
	} catch {
	}
	if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
	return $false
}

function _Mkar-PythonPackZip([string]$targetParent, [string]$listFile, [string]$outputFile) {
	$py = _Mkar-FindPython
	if (-not $py) { return $false }
	$code = 'import os,sys,zipfile;p,l,o=sys.argv[1],sys.argv[2],sys.argv[3];e=[x.rstrip("\r\n") for x in open(l,encoding="utf-8") if x.rstrip("\r\n")];z=zipfile.ZipFile(o,"w",zipfile.ZIP_DEFLATED,allowZip64=True);[z.write(os.path.join(p,r),arcname=r.replace("\\","/")) for r in e];z.close()'
	$allArgs = $py.Prefix + @("-c", $code, $targetParent, $listFile, $outputFile)
	& $py.Exe @allArgs 2>$null
	return ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile))
}

function _Mkar-PythonPackTar([string]$targetParent, [string]$listFile, [string]$outputFile) {
	$py = _Mkar-FindPython
	if (-not $py) { return $false }
	$code = 'import os,sys,tarfile;p,l,o=sys.argv[1],sys.argv[2],sys.argv[3];e=[x.rstrip("\r\n") for x in open(l,encoding="utf-8") if x.rstrip("\r\n")];t=tarfile.open(o,"w",format=tarfile.PAX_FORMAT);[t.add(os.path.join(p,r),arcname=r.replace("\\","/"),recursive=False) for r in e];t.close()'
	$allArgs = $py.Prefix + @("-c", $code, $targetParent, $listFile, $outputFile)
	& $py.Exe @allArgs 2>$null
	return ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile))
}

function _Mkar-PythonCompress([string]$format, [string]$inputTar, [string]$outputFile) {
	$py = _Mkar-FindPython
	if (-not $py) { return $false }
	$code = @'
import bz2, gzip, lzma, shutil, sys
fmt, src, dst = sys.argv[1], sys.argv[2], sys.argv[3]
if fmt == "tgz":
    with open(src, "rb") as s, gzip.open(dst, "wb") as d: shutil.copyfileobj(s, d)
elif fmt == "tbz2":
    with open(src, "rb") as s, bz2.open(dst, "wb") as d: shutil.copyfileobj(s, d)
elif fmt == "txz":
    with open(src, "rb") as s, lzma.open(dst, "wb", format=lzma.FORMAT_XZ) as d: shutil.copyfileobj(s, d)
elif fmt == "tlzma":
    with open(src, "rb") as s, lzma.open(dst, "wb", format=lzma.FORMAT_ALONE) as d: shutil.copyfileobj(s, d)
elif fmt == "tbr":
    raw = open(src, "rb").read()
    for name in ("brotli", "brotlicffi"):
        try:
            open(dst, "wb").write(__import__(name).compress(raw)); sys.exit(0)
        except Exception:
            pass
    sys.exit(1)
elif fmt == "tzst":
    raw = open(src, "rb").read()
    try:
        from compression import zstd as z
        open(dst, "wb").write(z.compress(raw, level=3)); sys.exit(0)
    except Exception:
        pass
    try:
        import zstandard
        open(dst, "wb").write(zstandard.ZstdCompressor(level=3).compress(raw)); sys.exit(0)
    except Exception:
        sys.exit(1)
elif fmt == "tlz4":
    raw = open(src, "rb").read()
    try:
        import lz4.frame
        open(dst, "wb").write(lz4.frame.compress(raw)); sys.exit(0)
    except Exception:
        sys.exit(1)
else:
    sys.exit(1)
'@
	$allArgs = $py.Prefix + @("-c", $code, $format, $inputTar, $outputFile)
	& $py.Exe @allArgs 2>$null
	return ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile))
}

function _Mkar-PackZip([string]$targetParent, [string[]]$relativeEntries, [string]$listFile, [string]$outputFile) {
	try {
		Add-Type -AssemblyName System.IO.Compression -ErrorAction Stop
		Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
		$zipStream = [System.IO.File]::Create($outputFile)
		try {
			$addedCount = 0
			$archive = New-Object System.IO.Compression.ZipArchive($zipStream, [System.IO.Compression.ZipArchiveMode]::Create, $false, [System.Text.Encoding]::UTF8)
			try {
				foreach ($entryRel in $relativeEntries) {
					$fullPath = [System.IO.Path]::Combine($targetParent, $entryRel.Replace('/', [System.IO.Path]::DirectorySeparatorChar))
					$entry = $archive.CreateEntry($entryRel.Replace('\', '/'), [System.IO.Compression.CompressionLevel]::Optimal)
					$minZipUtc = New-Object System.DateTime(1980, 1, 1, 0, 0, 0, [System.DateTimeKind]::Utc)
					$writeUtc = [System.IO.File]::GetLastWriteTimeUtc($fullPath)
					if ($writeUtc -lt $minZipUtc) { $writeUtc = $minZipUtc }
					$entry.LastWriteTime = New-Object System.DateTimeOffset($writeUtc, [System.TimeSpan]::Zero)
					$entryStream = $entry.Open()
					try {
						$srcStream = [System.IO.File]::OpenRead($fullPath)
						try {
							$srcStream.CopyTo($entryStream)
						} finally {
							$srcStream.Dispose()
						}
					} finally {
						$entryStream.Dispose()
					}
					$addedCount++
				}
			} finally {
				$archive.Dispose()
			}
		} finally {
			$zipStream.Dispose()
		}
		if ($addedCount -gt 0 -and [System.IO.File]::Exists($outputFile) -and ((Get-Item -LiteralPath $outputFile).Length -gt 22)) { return $true }
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
	} catch {
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
	}

	$tarExe = _Mkar-FindTool @("bsdtar", "tar.exe", "tar")
	if ($tarExe) {
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
		& $tarExe -a -n -C $targetParent -T $listFile -cf $outputFile 2>$null
		if ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile)) { return $true }
	}

	$sevenZip = _Mkar-FindTool @("7zz", "7z", "7za")
	if ($sevenZip) {
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
		Push-Location -LiteralPath $targetParent
		try {
			& $sevenZip a -tzip -mcu=on -bb0 -bd $outputFile "@$listFile" >$null 2>&1
		} finally {
			Pop-Location
		}
		if ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile)) { return $true }
	}

	$zipExe = _Mkar-FindTool @("zip")
	if ($zipExe) {
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
		Push-Location -LiteralPath $targetParent
		try {
			Get-Content -LiteralPath $listFile -Encoding UTF8 | & $zipExe -q -@ $outputFile >$null 2>&1
		} finally {
			Pop-Location
		}
		if ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile)) { return $true }
	}

	if (_Mkar-PythonPackZip $targetParent $listFile $outputFile) { return $true }
	return $false
}

function _Mkar-PackTar([string]$targetParent, [string]$listFile, [string]$outputFile) {
	$tarExe = _Mkar-FindTool @("bsdtar", "tar.exe", "tar")
	if ($tarExe) {
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
		& $tarExe -n -C $targetParent -T $listFile -cf $outputFile 2>$null
		if ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile)) { return $true }
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
		& $tarExe -C $targetParent -T $listFile -cf $outputFile 2>$null
		if ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile)) { return $true }
	}

	$sevenZip = _Mkar-FindTool @("7zz", "7z", "7za")
	if ($sevenZip) {
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
		Push-Location -LiteralPath $targetParent
		try {
			& $sevenZip a -ttar -bb0 -bd $outputFile "@$listFile" >$null 2>&1
		} finally {
			Pop-Location
		}
		if ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile)) { return $true }
	}

	if (_Mkar-PythonPackTar $targetParent $listFile $outputFile) { return $true }
	return $false
}

function _Mkar-TrySevenZipCompress([string]$typeName, [string]$inputTar, [string]$outputFile) {
	$sevenZip = _Mkar-FindTool @("7zz", "7z", "7za")
	if (-not $sevenZip) { return $false }
	if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
	& $sevenZip a "-t$typeName" -bb0 -bd $outputFile $inputTar >$null 2>&1
	return ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile))
}

function _Mkar-TryDotNetGzip([string]$inputTar, [string]$outputFile) {
	try {
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
		$inStream = [System.IO.File]::OpenRead($inputTar)
		try {
			$outStream = [System.IO.File]::Create($outputFile)
			try {
				$gzStream = New-Object System.IO.Compression.GZipStream($outStream, [System.IO.Compression.CompressionLevel]::Optimal)
				try {
					$inStream.CopyTo($gzStream)
				} finally {
					$gzStream.Dispose()
				}
			} finally {
				$outStream.Dispose()
			}
		} finally {
			$inStream.Dispose()
		}
		return (_Mkar-IsNonEmptyFile $outputFile)
	} catch {
		return $false
	}
}

function _Mkar-PackTarCompressed([string]$format, [string]$targetParent, [string]$listFile, [string]$workDir, [string]$outputFile) {
	$payloadTar = [System.IO.Path]::Combine($workDir, "payload.tar")
	if (_Mkar-PackTar $targetParent $listFile $payloadTar) {
		$pipeline = switch -CaseSensitive ($format) {
			"tgz" { @( @{ Bin = "pigz"; Args = @("-c") }, @{ Bin = "gzip"; Args = @("-c") } ) }
			"txz" { @( @{ Bin = "xz"; Args = @("-T0", "-c") }, @{ Bin = "xz"; Args = @("-c") } ) }
			"tbz2" { @( @{ Bin = "pbzip2"; Args = @("-c") }, @{ Bin = "lbzip2"; Args = @("-c") }, @{ Bin = "bzip2"; Args = @("-c") } ) }
			"tzst" { @( @{ Bin = "zstd"; Args = @("-T0", "-q", "-c") }, @{ Bin = "zstd"; Args = @("-q", "-c") } ) }
			"tlz4" { @( @{ Bin = "lz4"; Args = @("-q", "-c") }, @{ Bin = "lz4"; Args = @("-c") } ) }
			"tbr" { @( @{ Bin = "brotli"; Args = @("-c") } ) }
			"tlz" { @( @{ Bin = "plzip"; Args = @("-c") }, @{ Bin = "lzip"; Args = @("-c") } ) }
			"tlzma" { @( @{ Bin = "lzma"; Args = @("-c") }, @{ Bin = "xz"; Args = @("--format=lzma", "-c") } ) }
			"tlzo" { @( @{ Bin = "lzop"; Args = @("-c") } ) }
			"tZ" { @( @{ Bin = "compress"; Args = @("-c") }, @{ Bin = "ncompress"; Args = @("-c") } ) }
			default { @() }
		}

		foreach ($step in $pipeline) {
			$binPath = _Mkar-FindTool @($step.Bin)
			if ($binPath -and (_Mkar-InvokeStreamCompressor $binPath $step.Args $payloadTar $outputFile)) {
				return $true
			}
		}

		switch -CaseSensitive ($format) {
			"tgz" {
				if (_Mkar-TrySevenZipCompress "gzip" $payloadTar $outputFile) { return $true }
				if (_Mkar-TryDotNetGzip $payloadTar $outputFile) { return $true }
				if (_Mkar-PythonCompress "tgz" $payloadTar $outputFile) { return $true }
			}
			"txz" {
				if (_Mkar-TrySevenZipCompress "xz" $payloadTar $outputFile) { return $true }
				if (_Mkar-PythonCompress "txz" $payloadTar $outputFile) { return $true }
			}
			"tbz2" {
				if (_Mkar-TrySevenZipCompress "bzip2" $payloadTar $outputFile) { return $true }
				if (_Mkar-PythonCompress "tbz2" $payloadTar $outputFile) { return $true }
			}
			"tzst" {
				if (_Mkar-TrySevenZipCompress "zstd" $payloadTar $outputFile) { return $true }
				if (_Mkar-PythonCompress "tzst" $payloadTar $outputFile) { return $true }
			}
			"tlz4" { if (_Mkar-PythonCompress "tlz4" $payloadTar $outputFile) { return $true } }
			"tbr" { if (_Mkar-PythonCompress "tbr" $payloadTar $outputFile) { return $true } }
			"tlzma" { if (_Mkar-PythonCompress "tlzma" $payloadTar $outputFile) { return $true } }
		}
	}

	$tarExe = _Mkar-FindTool @("bsdtar", "tar.exe", "tar")
	if ($tarExe) {
		$tarFlag = switch -CaseSensitive ($format) {
			"tgz" { "-z" }
			"txz" { "-J" }
			"tbz2" { "-j" }
			"tzst" { "--zstd" }
			"tlz4" { "--lz4" }
			"tlz" { "--lzip" }
			"tlzma" { "--lzma" }
			"tlzo" { "--lzop" }
			"tZ" { "-Z" }
			default { $null }
		}
		if ($tarFlag) {
			if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
			& $tarExe $tarFlag -n -C $targetParent -T $listFile -cf $outputFile 2>$null
			if ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile)) { return $true }
		}
	}

	return $false
}

function Invoke-MakeArchive {
	$rawArgs = @($args)
	$format = $null
	$outputArg = $null
	$targetArg = $null
	$includeAll = $false
	$dryRun = $false
	$quiet = $false
	$endOfOptions = $false
	$excludePatterns = New-Object System.Collections.Generic.List[string]
	$includePatterns = New-Object System.Collections.Generic.List[string]

	$index = 0
	while ($index -lt $rawArgs.Count) {
		$token = [string]$rawArgs[$index]
		if ($endOfOptions) {
			if ($targetArg) {
				_Mkar-Fail "Apenas um diretório alvo é suportado por execução."
				return
			}
			$targetArg = $token
			$index++
			continue
		}
		if ($token -eq "-h" -or $token -eq "--help") {
			_Mkar-PrintHelp
			$global:LASTEXITCODE = 0
			return
		} elseif ($token -eq "-f" -or $token -eq "--format") {
			if ($index + 1 -ge $rawArgs.Count) {
				_Mkar-Fail "A opção '$token' requer um argumento de formato."
				return
			}
			$normalized = _Mkar-NormalizeFormat ([string]$rawArgs[$index + 1])
			if (-not $normalized) {
				_Mkar-Fail "Formato não suportado: '$($rawArgs[$index + 1])'"
				return
			}
			$format = $normalized
			$index += 2
		} elseif ($token.StartsWith("--format=")) {
			$val = $token.Substring(9)
			$normalized = _Mkar-NormalizeFormat $val
			if (-not $normalized) {
				_Mkar-Fail "Formato não suportado: '$val'"
				return
			}
			$format = $normalized
			$index++
		} elseif ($token -eq "-o" -or $token -eq "--output") {
			if ($index + 1 -ge $rawArgs.Count) {
				_Mkar-Fail "A opção '$token' requer um caminho de saída."
				return
			}
			$outputArg = [string]$rawArgs[$index + 1]
			$index += 2
		} elseif ($token.StartsWith("--output=")) {
			$outputArg = $token.Substring(9)
			$index++
		} elseif ($token -eq "-x" -or $token -eq "--exclude") {
			if ($index + 1 -ge $rawArgs.Count) {
				_Mkar-Fail "A opção '$token' requer um padrão."
				return
			}
			$excludePatterns.Add([string]$rawArgs[$index + 1])
			$index += 2
		} elseif ($token.StartsWith("--exclude=")) {
			$excludePatterns.Add($token.Substring(10))
			$index++
		} elseif ($token -eq "-i" -or $token -eq "--include") {
			if ($index + 1 -ge $rawArgs.Count) {
				_Mkar-Fail "A opção '$token' requer um padrão."
				return
			}
			$includePatterns.Add([string]$rawArgs[$index + 1])
			$index += 2
		} elseif ($token.StartsWith("--include=")) {
			$includePatterns.Add($token.Substring(10))
			$index++
		} elseif ($token -eq "-a" -or $token -eq "--all") {
			$includeAll = $true
			$index++
		} elseif ($token -eq "-n" -or $token -eq "--dry-run") {
			$dryRun = $true
			$index++
		} elseif ($token -eq "-q" -or $token -eq "--quiet") {
			$quiet = $true
			$index++
		} elseif ($token -eq "--") {
			$endOfOptions = $true
			$index++
		} elseif ($token.StartsWith("-")) {
			_Mkar-Fail "Opção desconhecida: '$token' (use -h para ajuda)"
			return
		} else {
			if ($targetArg) {
				_Mkar-Fail "Apenas um diretório alvo é suportado por execução."
				return
			}
			$targetArg = $token
			$index++
		}
	}

	$invokedPwd = (Get-Location).ProviderPath
	if ([string]::IsNullOrWhiteSpace($targetArg)) { $targetArg = "." }
	if (-not (Test-Path -LiteralPath $targetArg -PathType Container)) {
		_Mkar-Fail "Diretório alvo não encontrado: '$targetArg'"
		return
	}

	$targetAbs = (Resolve-Path -LiteralPath $targetArg).ProviderPath.TrimEnd('\', '/')
	$targetParent = [System.IO.Path]::GetDirectoryName($targetAbs)
	$targetBase = [System.IO.Path]::GetFileName($targetAbs)
	if ([string]::IsNullOrEmpty($targetParent) -or [string]::IsNullOrEmpty($targetBase)) {
		_Mkar-Fail "Recusado empacotar a raiz do volume '$targetAbs'."
		return
	}

	if (-not $format -and $outputArg) {
		$format = _Mkar-InferFormatFromPath $outputArg
	}
	if (-not $format) {
		$format = _Mkar-PromptFormat
		if (-not $format) { $global:LASTEXITCODE = 1; return }
	}

	$extension = _Mkar-FormatExtension $format
	if (-not $extension) {
		_Mkar-Fail "Formato não suportado: '$format'"
		return
	}

	if ([string]::IsNullOrWhiteSpace($outputArg)) {
		$outputPath = [System.IO.Path]::Combine($invokedPwd, "$targetBase$extension")
	} elseif ((Test-Path -LiteralPath $outputArg -PathType Container) -or $outputArg.EndsWith('\') -or $outputArg.EndsWith('/')) {
		$outputPath = [System.IO.Path]::Combine($outputArg.TrimEnd('\', '/'), "$targetBase$extension")
	} elseif (_Mkar-InferFormatFromPath $outputArg) {
		$outputPath = $outputArg
	} else {
		$outputPath = "$outputArg$extension"
	}

	if (-not [System.IO.Path]::IsPathRooted($outputPath)) {
		$outputPath = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($invokedPwd, $outputPath))
	} else {
		$outputPath = [System.IO.Path]::GetFullPath($outputPath)
	}

	$outputDir = [System.IO.Path]::GetDirectoryName($outputPath)
	$outputName = [System.IO.Path]::GetFileName($outputPath)
	if (-not [System.IO.Directory]::Exists($outputDir)) {
		[System.IO.Directory]::CreateDirectory($outputDir) | Out-Null
	}

	$selfRelative = ""
	$targetPrefix = $targetAbs + [System.IO.Path]::DirectorySeparatorChar
	if ($outputPath.StartsWith($targetPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
		$selfRelative = $outputPath.Substring($targetPrefix.Length).Replace('\', '/')
	}

	[string[]]$entries = @(_Mkar-CollectFiles $targetAbs $targetBase $selfRelative $includeAll $excludePatterns.ToArray() $includePatterns.ToArray())
	if ($entries.Count -eq 0) {
		_ui_warn "Nenhum arquivo elegível encontrado em '$targetArg'."
		$global:LASTEXITCODE = 1
		return
	}

	if ($dryRun) {
		if (-not $quiet) { _ui_step "Simulação ($format): $($entries.Count) arquivo(s) -> $outputPath" }
		foreach ($entry in $entries) { Write-Output $entry }
		$global:LASTEXITCODE = 0
		return
	}

	if (-not $quiet) {
		_ui_step "Empacotando $($entries.Count) arquivo(s) de '$targetBase' em '$outputName' ($format)..."
	}

	$workDir = [System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), "mkar_" + [System.Guid]::NewGuid().ToString("N"))
	[System.IO.Directory]::CreateDirectory($workDir) | Out-Null
	try {
		$listFile = [System.IO.Path]::Combine($workDir, "files.list")
		$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
		[System.IO.File]::WriteAllLines($listFile, $entries, $utf8NoBom)

		$tmpArchive = [System.IO.Path]::Combine($workDir, "archive$extension")
		$packed = $false
		if ($format -eq "zip") {
			$packed = _Mkar-PackZip $targetParent $entries $listFile $tmpArchive
		} elseif ($format -eq "tar") {
			$packed = _Mkar-PackTar $targetParent $listFile $tmpArchive
		} else {
			$packed = _Mkar-PackTarCompressed $format $targetParent $listFile $workDir $tmpArchive
		}

		if (-not $packed -or -not (_Mkar-IsNonEmptyFile $tmpArchive)) {
			_Mkar-Fail "Falha ao gerar arquivo '$outputName' (nenhuma ferramenta compatível com '$format' disponível)."
			return
		}

		if ([System.IO.File]::Exists($outputPath)) {
			Remove-Item -LiteralPath $outputPath -Force
		}
		Move-Item -LiteralPath $tmpArchive -Destination $outputPath -Force
		if (-not $quiet) { _ui_ok "Arquivo criado com sucesso: $outputPath" }
		$global:LASTEXITCODE = 0
	} finally {
		if ([System.IO.Directory]::Exists($workDir)) {
			Remove-Item -LiteralPath $workDir -Recurse -Force -ErrorAction SilentlyContinue
		}
	}
}
