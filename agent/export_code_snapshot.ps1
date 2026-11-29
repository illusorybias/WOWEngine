$RepoRoot = "C:\Users\gerdt\Github\WOWEngine"
$DriveDir = "G:\My Drive\IllusoryBias - WOWEngine Archive"
$DriveOut = Join-Path $DriveDir "WOWEngine_Live_Codebase.txt"

if (-not (Test-Path $DriveDir)) {
    Write-Error "Folder not found: $DriveDir. Update `$DriveDir in agent\export_code_snapshot.ps1 to match your Google Drive letter."
    exit 1
}

$Files = Get-ChildItem -Path $RepoRoot -Recurse -File |
    Where-Object {
        $_.FullName -notmatch '\\\.git\\' -and (
            $_.Extension -in @('.toc', '.lua', '.py', '.yml', '.yaml') -or
            $_.Name -in @('.pkgmeta', 'CHANGELOG.md')
        )
    } | Sort-Object FullName

$Out = New-Object System.Text.StringBuilder
[void]$Out.AppendLine("=== WOWEngine Code Snapshot ($(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')) ===")

foreach ($f in $Files) {
    $rel = $f.FullName.Substring($RepoRoot.Length + 1)
    [void]$Out.AppendLine("`n===== FILE: $rel =====")
    $raw = Get-Content -Path $f.FullName -Raw -Encoding UTF8
    if ($null -ne $raw) { [void]$Out.AppendLine($raw) }
}

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($DriveOut, $Out.ToString(), $utf8NoBom)
Write-Host "Synced $($Files.Count) files to $DriveOut" -ForegroundColor Green
