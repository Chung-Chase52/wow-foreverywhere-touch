param(
    [string]$WtfDir = 'C:\Program Files (x86)\World of Warcraft\_forever_\WTF',
    [string]$RepoDir = (Split-Path -Parent $PSScriptRoot),
    [string]$Branch = 'polestar-sync',
    [switch]$Once,
    [int]$IntervalSeconds = 5
)

$ErrorActionPreference = 'Stop'
$MarginMs = 2000

function Get-LocalPolestar {
    param([string]$Root)
    $accountDir = Join-Path $Root 'Account'
    if (-not (Test-Path -LiteralPath $accountDir)) {
        return @{ UpdatedAt = 0L; Files = @{} }
    }
    $files = [ordered]@{}
    [long]$newest = 0
    Get-ChildItem -LiteralPath $accountDir -Filter 'Polestar.lua' -File -Recurse | Where-Object {
        $_.Directory.Name -eq 'SavedVariables'
    } | Sort-Object FullName | ForEach-Object {
        $rel = $_.FullName.Substring($Root.Length).TrimStart('\', '/').Replace('\', '/')
        if ($rel -notmatch '\.\.' -and $rel.StartsWith('Account/') -and $rel.EndsWith('/SavedVariables/Polestar.lua')) {
            $bytes = [IO.File]::ReadAllBytes($_.FullName)
            $files[$rel] = [Convert]::ToBase64String($bytes)
            $ms = [long]([DateTimeOffset]$_.LastWriteTimeUtc).ToUnixTimeMilliseconds()
            if ($ms -gt $newest) { $newest = $ms }
        }
    }
    return @{ UpdatedAt = $newest; Files = $files }
}

function Get-RemotePolestar {
    param([string]$Repo, [string]$BranchName)
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $null = git -C $Repo fetch origin $BranchName 2>&1
        if ($LASTEXITCODE -ne 0) { return $null }
        $parent = (git -C $Repo rev-parse "origin/$BranchName" 2>&1 | Out-String).Trim()
        if ($LASTEXITCODE -ne 0 -or -not $parent) { return $null }
        $raw = git -C $Repo show "origin/${BranchName}:polestar-sync.json" 2>&1
        if ($LASTEXITCODE -ne 0 -or -not $raw) { return @{ Parent = $parent; UpdatedAt = 0L; Source = ''; Files = @{} } }
    } finally {
        $ErrorActionPreference = $prev
    }
    $json = ($raw -join "`n") | ConvertFrom-Json
    $map = @{}
    if ($json.files) {
        foreach ($prop in $json.files.PSObject.Properties) {
            $map[$prop.Name] = [string]$prop.Value
        }
    }
    return @{
        Parent    = $parent
        UpdatedAt = [long]($json.updatedAt)
        Source    = [string]($json.source)
        Files     = $map
    }
}

function Push-Polestar {
    param([string]$Repo, [string]$BranchName, [hashtable]$Local, [string]$ParentSha)
    $payloadObj = [ordered]@{
        version   = 1
        updatedAt = [long]$Local.UpdatedAt
        source    = 'PC'
        files     = $Local.Files
    }
    $jsonText = $payloadObj | ConvertTo-Json -Depth 5
    $tmpFile = [IO.Path]::GetTempFileName()
    try {
        [IO.File]::WriteAllText($tmpFile, $jsonText, [Text.UTF8Encoding]::new($false))
        $blob = (git -C $Repo hash-object -w $tmpFile).Trim()
        if ($LASTEXITCODE -ne 0 -or -not $blob) { throw 'git hash-object failed' }
        $treeInput = "100644 blob $blob`tpolestar-sync.json`n"
        $tmpTree = [IO.Path]::GetTempFileName()
        try {
            [IO.File]::WriteAllText($tmpTree, $treeInput, [Text.UTF8Encoding]::new($false))
            $tree = (cmd /c "git -C `"$Repo`" mktree < `"$tmpTree`"").Trim()
        } finally {
            if (Test-Path -LiteralPath $tmpTree) { Remove-Item -LiteralPath $tmpTree -Force }
        }
        if ($LASTEXITCODE -ne 0 -or -not $tree) { throw 'git mktree failed' }
        if ($ParentSha) {
            $commit = (git -C $Repo commit-tree $tree -p $ParentSha -m "sync: Polestar progress from PC").Trim()
        } else {
            $commit = (git -C $Repo commit-tree $tree -m "sync: Polestar progress from PC").Trim()
        }
        if ($LASTEXITCODE -ne 0 -or -not $commit) { throw 'git commit-tree failed' }
        $prev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $pushOut = git -C $Repo push origin "${commit}:refs/heads/${BranchName}" 2>&1
            $pushCode = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $prev
        }
        if ($pushCode -ne 0) { throw "git push failed: $($pushOut -join ' ')" }
    } finally {
        if (Test-Path -LiteralPath $tmpFile) { Remove-Item -LiteralPath $tmpFile -Force }
    }
}

function Apply-RemotePolestar {
    param([string]$Root, [hashtable]$Remote)
    $count = 0
    $utcTime = [DateTimeOffset]::FromUnixTimeMilliseconds($Remote.UpdatedAt).UtcDateTime
    foreach ($rel in $Remote.Files.Keys) {
        if ($rel -match '\.\.' -or -not $rel.StartsWith('Account/') -or -not $rel.EndsWith('/SavedVariables/Polestar.lua')) { continue }
        $target = Join-Path $Root ($rel.Replace('/', '\'))
        $dir = Split-Path -Parent $target
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $bytes = [Convert]::FromBase64String($Remote.Files[$rel])
        [IO.File]::WriteAllBytes($target, $bytes)
        [IO.File]::SetLastWriteTimeUtc($target, $utcTime)
        $count++
    }
    return $count
}

function Invoke-SyncPass {
    $local = Get-LocalPolestar -Root $WtfDir
    $remote = Get-RemotePolestar -Repo $RepoDir -BranchName $Branch
    $remoteAt = if ($remote) { [long]$remote.UpdatedAt } else { 0L }
    $parentSha = if ($remote) { $remote.Parent } else { $null }
    $stamp = (Get-Date).ToString('HH:mm:ss')

    if ($remote -and $remoteAt -gt ($local.UpdatedAt + $MarginMs) -and $remote.Files.Count -gt 0) {
        $n = Apply-RemotePolestar -Root $WtfDir -Remote $remote
        Write-Output "[$stamp] 받기 완료 ($($remote.Source) -> PC, ${n}개 파일)"
    } elseif ($local.Files.Count -gt 0 -and $local.UpdatedAt -gt ($remoteAt + $MarginMs)) {
        Push-Polestar -Repo $RepoDir -BranchName $Branch -Local $local -ParentSha $parentSha
        Write-Output "[$stamp] 업로드 완료 (PC -> GitHub, $($local.Files.Count)개 파일)"
    } else {
        Write-Output "[$stamp] 이미 최신 상태입니다."
    }
}

Invoke-SyncPass
if ($Once) { exit 0 }

Write-Output "Polestar 자동 감시 시작 (로컬 ${IntervalSeconds}초 / 원격 60초 간격, 종료: Ctrl+C)"
[long]$lastSeen = (Get-LocalPolestar -Root $WtfDir).UpdatedAt
$lastRemoteCheck = Get-Date
while ($true) {
    Start-Sleep -Seconds $IntervalSeconds
    $cur = (Get-LocalPolestar -Root $WtfDir).UpdatedAt
    if ($cur -ne $lastSeen) {
        $lastSeen = $cur
        try { Invoke-SyncPass } catch { Write-Warning $_.Exception.Message }
        $lastRemoteCheck = Get-Date
    } elseif (((Get-Date) - $lastRemoteCheck).TotalSeconds -ge 60) {
        $lastRemoteCheck = Get-Date
        $wowRunning = Get-Process -Name 'Wow', 'WowClassic', 'WowB', 'Wow-64' -ErrorAction SilentlyContinue
        if (-not $wowRunning) {
            try {
                Invoke-SyncPass
                $lastSeen = (Get-LocalPolestar -Root $WtfDir).UpdatedAt
            } catch {
                Write-Warning $_.Exception.Message
            }
        }
    }
}
