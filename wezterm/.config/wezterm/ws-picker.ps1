# 用 PowerShell 读取 Windows 控制台按键，沿用 workspace.lua 的标题通道。
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$current = $args[0]
$all = @(foreach ($item in ($args | Select-Object -Skip 1)) {
    if ($item -match '^(.+):(\d+):(\d+)$') {
        $label = $Matches[1]
        if ([int]$Matches[2] -gt 1) { $label += " $($Matches[2])t" }
        if ([int]$Matches[3] -gt 1) { $label += " $($Matches[3])p" }
        [pscustomobject]@{Name=$Matches[1]; Label=$label}
    }
})
$movement = @{ P='UpArrow'; N='DownArrow'; A='Home'; E='End'; B='LeftArrow'; F='RightArrow' }
$typed = ''
$index = 0
$pos = 0
$op = ''
try {
    [Console]::Write("`e[?25l")
    while (-not $op) {
        $items = @($all | Where-Object { $_.Name.StartsWith($typed, [StringComparison]::Ordinal) })
        $index = [Math]::Max(0, [Math]::Min($index, $items.Count - 1))
        $limit = [Math]::Max(1, [Console]::WindowHeight - 4)
        $first = [Math]::Max(0, $index - $limit + 1)
        $lines = @("Workspace  Enter 跳转/创建  Tab 补全  Esc 取消", "> $($typed.Insert($pos, '_'))")
        for ($i = $first; $i -lt [Math]::Min($items.Count, $first + $limit); $i++) {
            $cursor = if ($i -eq $index) { '>' } else { ' ' }
            $star = if ($items[$i].Name -ceq $current) { '*' } else { ' ' }
            $lines += "$cursor $star $($items[$i].Label)"
        }
        [Console]::Write("`e[H`e[2J" + ($lines -join "`r`n"))
        $key = [Console]::ReadKey($true)
        $action = $key.Key.ToString()
        if ($key.Modifiers -band [ConsoleModifiers]::Control) {
            if ($movement.ContainsKey($action)) { $action = $movement[$action] }
        }
        switch ($action) {
            'Escape' { return }
            'UpArrow' { $index-- }
            'DownArrow' { $index++ }
            'LeftArrow' { if ($pos -gt 0) { $pos-- } }
            'RightArrow' { if ($pos -lt $typed.Length) { $pos++ } }
            'Home' { $pos = 0 }
            'End' { $pos = $typed.Length }
            'Backspace' { if ($pos -gt 0) { $pos--; $typed = $typed.Remove($pos, 1); $index = 0 } }
            'Delete' { if ($pos -lt $typed.Length) { $typed = $typed.Remove($pos, 1); $index = 0 } }
            'Tab' {
                if ($items.Count) {
                    $common = $items[0].Name
                    foreach ($item in $items) {
                        while (-not $item.Name.StartsWith($common, [StringComparison]::Ordinal)) {
                            $common = $common.Substring(0, $common.Length - 1)
                        }
                    }
                    $typed = $common
                    $pos = $typed.Length
                }
            }
            'Enter' {
                if ($items.Count) {
                    $name = if ($typed -and $items.Name -ccontains $typed) { $typed } else { $items[$index].Name }
                    $op = 'goto'
                } elseif ($typed.Trim()) {
                    $name = $typed
                    $op = 'new'
                }
            }
            default {
                if ($typed.Length -lt 32 -and -not [char]::IsControl($key.KeyChar)) {
                    $typed = $typed.Insert($pos, $key.KeyChar.ToString())
                    $pos++
                    $index = 0
                }
            }
        }
    }
    if ($name -and $name -notmatch '\p{Cc}') {
        [Console]::Write("`e]2;ws-pick:${op}:$name`a")
        # 留出时间让 workspace.lua 从窗格标题读取结果。
        Start-Sleep -Milliseconds 1200
    }
} finally { [Console]::Write("`e[?25h") }
