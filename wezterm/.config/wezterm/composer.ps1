# Ctrl+Shift+I。始终回填到打开草稿时的窗格。
param(
    [Parameter(Mandatory)][ValidatePattern('^\d+$')][string]$PaneId,
    [Parameter(Mandatory)][string]$WezTerm
)
$ErrorActionPreference = 'Stop'
$utf8 = [Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = $utf8
$editor = if ([string]::IsNullOrWhiteSpace($env:EDITOR)) { 'nvim.exe' } else { $env:EDITOR.Trim() }
$opts = @()
# 优先匹配完整路径。支持 code --wait 等参数，不执行 EDITOR 中的表达式。
if (-not (Test-Path -LiteralPath $editor -PathType Leaf)) {
    $errorsFound = $null
    $tokens = [Management.Automation.PSParser]::Tokenize("& $editor", [ref]$errorsFound)
    if ($errorsFound.Count -or $tokens.Count -lt 2) { throw '无法解析 EDITOR' }
    $editor = $tokens[1].Content
    $opts = @($tokens | Select-Object -Skip 2 -ExpandProperty Content)
}
$cmd = Get-Command -Name $editor -CommandType Application,ExternalScript | Select-Object -First 1
if ($cmd.Name -match '^(n?vim)(\.exe)?$') {
    $opts += @('-n', '-i', 'NONE',
        '-c', 'inoremap <C-a> <Home>',
        '-c', 'inoremap <C-e> <End>',
        '-c', 'inoremap <C-k> <C-o>d$')
}

$target = ($env:COMPOSE_DESTINATION ?? "窗格 #$PaneId") -replace '\p{Cc}', ' '
$encoded = [Convert]::ToBase64String($utf8.GetBytes($target))
[Console]::Write("`e]2;compose → $target`a`e]1337;SetUserVar=compose_destination=$encoded`a")
$path = [IO.Path]::GetTempFileName()
try {
    & $cmd.Source @opts $path
    if ($LASTEXITCODE) { throw '编辑器未正常退出' }
    $text = [IO.File]::ReadAllText($path, $utf8).Replace("`r`n", "`n").TrimEnd([char[]]"`r`n")
    if ([string]::IsNullOrWhiteSpace($text)) { return }

    # 直接写 UTF-8 标准输入，避免 PowerShell 管道补换行。重试回车时不重复粘贴。
    $pasted = $false
    while ($true) {
        $start = [Diagnostics.ProcessStartInfo]::new($WezTerm)
        $start.UseShellExecute = $false
        $start.RedirectStandardInput = $true
        $start.StandardInputEncoding = $utf8
        foreach ($part in @('cli', '--no-auto-start', 'send-text', '--pane-id', $PaneId)) {
            $start.ArgumentList.Add($part)
        }
        if ($pasted) { $start.ArgumentList.Add('--no-paste') }
        $proc = $null
        try {
            $proc = [Diagnostics.Process]::Start($start)
            if ($pasted) { $proc.StandardInput.Write("`r") }
            else { $proc.StandardInput.Write($text) }
            $proc.StandardInput.Close()
            $proc.WaitForExit()
            if ($proc.ExitCode -eq 0) {
                if ($pasted -or $env:COMPOSE_AUTO_SUBMIT -ne '1') { return }
                $pasted = $true
                continue
            }
        } catch { Write-Warning $_.Exception.Message }
        finally { if ($proc) { $proc.Dispose() } }
        if ($pasted) { Write-Warning "已回填，发送回车失败。请核对 $target" }
        else { Write-Warning "回填失败。请核对 $target" }
        do {
            $choice = Read-Host '[r] 重试 [c] 复制草稿 [q] 放弃'
            if ($choice -eq 'q' -or $null -eq $choice) { return }
            if ($choice -eq 'c') { Set-Clipboard -Value $text }
        } until ($choice -eq 'r')
    }
} finally {
    [IO.File]::Delete($path)
}
