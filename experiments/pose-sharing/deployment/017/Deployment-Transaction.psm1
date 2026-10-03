Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
function Get-FileDigest([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Expected a regular file' }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Assert-SafePath([string]$Boundary, [string]$Path) {
    $base = [IO.Path]::GetFullPath($Boundary).TrimEnd('\')
    $full = [IO.Path]::GetFullPath($Path)
    if ($full -ne $base -and -not $full.StartsWith($base + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Path escapes its owned boundary' }
    $at = $full
    while ($at) {
        if ((Test-Path -LiteralPath $at) -and ((Get-Item -LiteralPath $at -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Reparse path refused' }
        $next = [IO.Path]::GetDirectoryName($at)
        if ($next -eq $at) { break }
        $at = $next
    }
}
function Get-SafeRelative([string]$Relative) {
    if (-not $Relative -or $Relative -notmatch '^[A-Za-z0-9_.-]+(?:[\/][A-Za-z0-9_.-]+)*$') { throw 'Unsafe relative path' }
    $parts = $Relative -split '[\/]'
    if (@($parts | Where-Object { $_ -in @('.', '..') }).Count) { throw 'Dot path segments refused' }
    return ($parts -join '/')
}
function Read-StrictJson([string]$Path) {
    if ((Get-Item -LiteralPath $Path).Length -gt 2MB) { throw 'JSON exceeds limit' }
    $raw = [IO.File]::ReadAllText($Path)
    $doc = [Text.Json.JsonDocument]::Parse($raw)
    function Check-JsonNode($Node, [int]$Depth) {
        if ($Depth -gt 32) { throw 'JSON depth limit' }
        if ($Node.ValueKind -eq [Text.Json.JsonValueKind]::Object) {
            $names = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
            foreach ($p in $Node.EnumerateObject()) {
                if (-not $names.Add($p.Name)) { throw 'Duplicate/case-ambiguous JSON key' }
                Check-JsonNode $p.Value ($Depth + 1)
            }
        } elseif ($Node.ValueKind -eq [Text.Json.JsonValueKind]::Array) {
            foreach ($v in $Node.EnumerateArray()) { Check-JsonNode $v ($Depth + 1) }
        }
    }
    try { Check-JsonNode $doc.RootElement 0 } finally { $doc.Dispose() }
    return ($raw | ConvertFrom-Json -AsHashtable)
}
function Assert-HashValue($Hash) {
    if ($Hash -isnot [string] -or $Hash -notmatch '^[0-9a-f]{64}$') { throw 'Expected lowercase SHA256' }
}
function Read-ValidatedCandidate([string]$CandidateRoot, [string]$DeploymentRoot) {
    $candidate=[IO.Path]::GetFullPath($CandidateRoot)
    Assert-SafePath $candidate $candidate
    $manifestPath=Join-Path $candidate 'deployment-manifest.json'
    $reviewPath=Join-Path $candidate 'source-review.json'
    foreach ($p in @($manifestPath,$reviewPath)) { Assert-SafePath $candidate $p }
    $m=Read-StrictJson $manifestPath; $r=Read-StrictJson $reviewPath
    if ($m.schema -ne 'fd-readonly-diagnostic-deployment/v1' -or $m.version -ne '0.1.7' -or $m.edition -ne 'Playtest' -or $m.diagnostic_only -isnot [bool] -or -not $m.diagnostic_only -or $m.role_replacement_implemented -isnot [bool] -or $m.role_replacement_implemented -or $m.recording_default -ne 'OFF') { throw 'Unexpected read-only 017 manifest' }
    if ($r.approved -isnot [bool] -or -not $r.approved -or $r.unresolved_blockers -isnot [array] -or $r.unresolved_blockers.Count -ne 0 -or $r.hashes_reviewed -isnot [Collections.IDictionary]) { throw 'Candidate review has not passed' }
    $scriptHashes=@{ 'Apply-ReadOnlyDiagnostic-017.ps1'=$r.installer_sha256; 'Restore-ReadOnlyDiagnostic-017.ps1'=$r.restore_sha256; 'Deployment-Transaction.psm1'=$r.transaction_module_sha256 }
    foreach ($name in $scriptHashes.Keys) {
        Assert-HashValue $scriptHashes[$name]
        $p=Join-Path $DeploymentRoot $name; Assert-SafePath $DeploymentRoot $p
        if ((Get-FileDigest $p) -ne $scriptHashes[$name]) { throw 'Reviewed deployment script changed' }
    }
    $reviewed=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($key in $r.hashes_reviewed.Keys) {
        $rel=Get-SafeRelative $key; Assert-HashValue $r.hashes_reviewed[$key]
        if ($reviewed.ContainsKey($rel)) { throw 'Aliased reviewed paths refused' }
        $p=Join-Path $candidate $rel; Assert-SafePath $candidate $p
        if ((Get-FileDigest $p) -ne $r.hashes_reviewed[$key]) { throw ('Reviewed candidate changed: '+$rel) }
        $reviewed.Add($rel,$r.hashes_reviewed[$key])
    }
    $manifestHash=Get-FileDigest $manifestPath
    if (-not $reviewed.ContainsKey('deployment-manifest.json') -or $reviewed['deployment-manifest.json'] -ne $manifestHash) { throw 'Manifest is not pinned by review' }
    # 017 replaces only the reviewed 016 diagnostic DLL. No Lua is changed.
    $expectedPrevious=@{
        'Scripts/fd_pose_trace.dll'='13090858a2cbb572fc3d20fe1f90aa86343b42ac51da6e1646634d0d2ca68011'
    }
    if ($m.files -isnot [array] -or $m.files.Count -ne 1) { throw 'Expected exactly one 017 native payload file' }
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase);$files=@();$native=0
    foreach ($f in $m.files) {
        $src=Get-SafeRelative $f.source;$dst=Get-SafeRelative $f.target
        if ($dst -cnotmatch '^Scripts/[A-Za-z0-9_.-]+\.(lua|dll)$' -or $src -cne ('payload/'+$dst) -or -not $seen.Add($dst) -or @($expectedPrevious.Keys) -cnotcontains $dst) { throw 'Payload path/target refused' }
        if ($f -isnot [Collections.IDictionary] -or -not $f.Contains('previous_sha256')) { throw 'Explicit previous_sha256 is required' }
        if ($f.previous_sha256 -cne $expectedPrevious[$dst]) { throw ('Unexpected reviewed 016 native baseline: '+$dst) }
        Assert-HashValue $f.sha256
        if ($f.previous_sha256 -ne $null) { Assert-HashValue $f.previous_sha256 }
        if ($dst.EndsWith('.dll',[StringComparison]::OrdinalIgnoreCase)) {
            if ($dst -cne 'Scripts/fd_pose_trace.dll') { throw 'Native baseline is not reviewed 0.1.6' }
            $native++
        }
        if (-not $reviewed.ContainsKey($src) -or $reviewed[$src] -ne $f.sha256) { throw 'Payload not pinned by review' }
        $source=Join-Path $candidate $src; Assert-SafePath $candidate $source
        if ((Get-FileDigest $source) -ne $f.sha256) { throw 'Payload hash mismatch' }
        $files += [ordered]@{ source=$src;target=$dst;sha256=$f.sha256;previous_sha256=$f.previous_sha256;source_path=$source;source_boundary=$candidate }
    }
    if ($native -ne 1) { throw 'Manifest must declare the one reviewed native replacement' }
    return [ordered]@{root=$candidate;manifest=$m;manifest_sha256=$manifestHash;files=$files}
}
function Get-ValidatedRecoveryState($Candidate,[string]$Boundary,[string]$TargetRoot,[string]$BackupRoot,[string]$SharedPath) {
    Assert-SafePath $Boundary $BackupRoot
    $id=Split-Path -Leaf $BackupRoot
    $expected=Join-Path (Join-Path $Boundary 'FDPoseTrace-backups') $id
    if ([IO.Path]::GetFullPath($BackupRoot) -ne [IO.Path]::GetFullPath($expected) -or $id -notmatch '^diagnostic-017-[0-9]{8}-[0-9]{6}-[0-9a-f]{32}$') { throw 'Unknown backup root' }
    $journalPath=Join-Path $BackupRoot 'transaction.json';Assert-SafePath $Boundary $journalPath
    $j=Read-StrictJson $journalPath
    if ($j.schema -ne 'fd-diagnostic-file-transaction/v1' -or $j.transaction_id -ne $id -or $j.version -ne '0.1.7' -or $j.manifest_sha256 -ne $Candidate.manifest_sha256 -or $j.boundary -ne [IO.Path]::GetFullPath($Boundary) -or $j.target_root -ne [IO.Path]::GetFullPath($TargetRoot) -or $j.backup_root -ne [IO.Path]::GetFullPath($BackupRoot) -or $j.shared_path -ne $SharedPath -or $j.files -isnot [array] -or $j.files.Count -ne $Candidate.files.Count) { throw 'Backup transaction identity differs from reviewed manifest' }
    Assert-HashValue $j.shared_sha256
    $items=@()
    for ($n=0;$n -lt $Candidate.files.Count;$n++) {
        $f=$Candidate.files[$n];$i=$j.files[$n];$leaf=Split-Path -Leaf $f.target
        if ($i.source -ne $f.source -or $i.target -ne $f.target -or $i.old -ne $f.previous_sha256 -or $i.new -ne $f.sha256 -or $i.stage_owned -isnot [bool]) { throw 'Journal payload differs from reviewed manifest' }
        # Ignore any serialized absolute destination/backup/stage pointers.
        $items += [ordered]@{source=$f.source;target=$f.target;old=$f.previous_sha256;new=$f.sha256;source_path=$f.source_path;source_boundary=$Candidate.root;target_path=(Join-Path $TargetRoot $f.target);stage_path=(Join-Path $TargetRoot ('Scripts\.'+$id+'-'+$leaf+'.pending'));backup_path=(Join-Path $BackupRoot ('old-'+$leaf));stage_owned=$i.stage_owned;status=$i.status}
    }
    return [ordered]@{schema=$j.schema;transaction_id=$id;version='0.1.7';boundary=[IO.Path]::GetFullPath($Boundary);target_root=[IO.Path]::GetFullPath($TargetRoot);backup_root=[IO.Path]::GetFullPath($BackupRoot);manifest_sha256=$Candidate.manifest_sha256;shared_path=$SharedPath;shared_sha256=$j.shared_sha256;status=$j.status;files=$items}
}
function Write-TransactionJournal($State, [string]$BackupRoot) {
    Assert-SafePath $State.boundary $BackupRoot
    $journal = Join-Path $BackupRoot 'transaction.json'
    $temporary = Join-Path $BackupRoot ('.journal-' + [guid]::NewGuid().ToString('N') + '.pending')
    Assert-SafePath $State.boundary $temporary
    [IO.File]::WriteAllText($temporary, ($State | ConvertTo-Json -Depth 12), [Text.UTF8Encoding]::new($false))
    if (Test-Path -LiteralPath $journal) {
        [IO.File]::Replace($temporary, $journal, (Join-Path $BackupRoot ('journal-history-' + [guid]::NewGuid().ToString('N') + '.json')))
    } else { [IO.File]::Move($temporary, $journal) }
}
function Assert-TargetState($State, $Item, [string]$Expected) {
    Assert-SafePath $State.boundary $Item.target_path
    if ($Expected) {
        if (-not (Test-Path -LiteralPath $Item.target_path) -or (Get-FileDigest $Item.target_path) -ne $Expected) { throw ('Target does not match reviewed state: ' + $Item.target) }
    } elseif (Test-Path -LiteralPath $Item.target_path) { throw ('New target already exists: ' + $Item.target) }
}
function New-FileTransaction([string]$Boundary, [string]$TargetRoot, [string]$BackupRoot, [string]$ManifestDigest, $Files, [string]$SharedPath) {
    foreach ($p in @($TargetRoot,$BackupRoot,$SharedPath)) { Assert-SafePath $Boundary $p }
    if (Test-Path -LiteralPath $BackupRoot) { throw 'Unique backup directory already exists' }
    $id = Split-Path -Leaf $BackupRoot
    if ($id -notmatch '^diagnostic-017-[0-9]{8}-[0-9]{6}-[0-9a-f]{32}$') { throw 'Unknown transaction directory name' }
    $items = @()
    foreach ($f in $Files) {
        $leaf = Split-Path -Leaf $f.target
        $items += [ordered]@{ source=$f.source; target=$f.target; old=$f.previous_sha256; new=$f.sha256; source_path=$f.source_path; source_boundary=$f.source_boundary; target_path=(Join-Path $TargetRoot $f.target); stage_path=(Join-Path $TargetRoot ('Scripts\.'+$id+'-'+$leaf+'.pending')); backup_path=(Join-Path $BackupRoot ('old-'+$leaf)); stage_owned=$false; status='pending' }
    }
    $state = [ordered]@{ schema='fd-diagnostic-file-transaction/v1'; transaction_id=$id; version='0.1.7'; boundary=[IO.Path]::GetFullPath($Boundary); target_root=[IO.Path]::GetFullPath($TargetRoot); backup_root=[IO.Path]::GetFullPath($BackupRoot); manifest_sha256=$ManifestDigest; shared_path=$SharedPath; shared_sha256=(Get-FileDigest $SharedPath); status='preparing'; files=$items }
    foreach ($i in $items) { Assert-TargetState $state $i $i.old }
    New-Item -ItemType Directory -Path $BackupRoot | Out-Null
    Write-TransactionJournal $state $BackupRoot
    return $state
}
function Stage-FileTransaction($State, [scriptblock]$Guard) {
    foreach ($i in $State.files) {
        & $Guard
        foreach ($p in @($i.target_path,$i.stage_path,$i.backup_path)) { Assert-SafePath $State.boundary $p }
        Assert-TargetState $State $i $i.old
        if (Test-Path -LiteralPath $i.stage_path) { throw 'Stage collision' }
        Assert-SafePath $i.source_boundary $i.source_path
        if ((Get-FileDigest $i.source_path) -ne $i.new) { throw 'Candidate source changed before staging' }
        if ($i.old) {
            [IO.File]::Copy($i.target_path, $i.backup_path, $false)
            if ((Get-FileDigest $i.backup_path) -ne $i.old) { throw 'Backup verification failed' }
        }
        $stream=[IO.FileStream]::new($i.stage_path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        $inputStream=$null
        try {
            $i.stage_owned=$true;Write-TransactionJournal $State $State.backup_root
            $inputStream=[IO.File]::OpenRead($i.source_path)
            $inputStream.CopyTo($stream);$stream.Flush($true)
        } finally { if($inputStream) { $inputStream.Dispose() };$stream.Dispose() }
        if ((Get-FileDigest $i.stage_path) -ne $i.new) { throw 'Stage verification failed' }
        $i.status='staged'; Write-TransactionJournal $State $State.backup_root
    }
    $State.status='staged'; Write-TransactionJournal $State $State.backup_root
}
function Commit-TransactionFile($State, $Item, [scriptblock]$Guard) {
    & $Guard
    foreach ($p in @($Item.target_path,$Item.stage_path,$Item.backup_path)) { Assert-SafePath $State.boundary $p }
    Assert-TargetState $State $Item $Item.old
    if ((Get-FileDigest $Item.stage_path) -ne $Item.new) { throw 'Stage changed before commit' }
    if ($Item.old -and (Get-FileDigest $Item.backup_path) -ne $Item.old) { throw 'Backup changed before commit' }
    # Intent is durable before the atomic replacement. Recovery uses actual
    # hashes, so a process interruption before the next journal write is safe.
    $State.status='committing'; $Item.status='commit_intent'; Write-TransactionJournal $State $State.backup_root
    if ($Item.old) { [IO.File]::Replace($Item.stage_path,$Item.target_path,(Join-Path $State.backup_root ('replaced-'+(Split-Path -Leaf $Item.target)))) }
    else { [IO.File]::Move($Item.stage_path,$Item.target_path) }
    $Item.status='installed'; Write-TransactionJournal $State $State.backup_root
    Assert-TargetState $State $Item $Item.new
}
function Clear-TransactionStages($State) {
    foreach ($i in $State.files) {
        Assert-SafePath $State.boundary $i.stage_path
        if ($i.stage_owned -and (Test-Path -LiteralPath $i.stage_path)) {
            # Only transaction-owned stage names inside the exact Scripts root.
            if ((Split-Path -Leaf $i.stage_path) -ne ('.'+$State.transaction_id+'-'+(Split-Path -Leaf $i.target)+'.pending')) { throw 'Unknown stage name' }
            Remove-Item -LiteralPath $i.stage_path
        }
    }
}
function Restore-FileTransaction($State, [scriptblock]$Guard) {
    & $Guard
    Assert-SafePath $State.boundary $State.shared_path
    $sharedAtRestore=Get-FileDigest $State.shared_path
    # Validate the entire recovery set before touching any payload. Unknown
    # current bytes are never overwritten or deleted.
    $needed=@()
    foreach ($i in $State.files) {
        foreach ($p in @($i.target_path,$i.backup_path)) { Assert-SafePath $State.boundary $p }
        $present=Test-Path -LiteralPath $i.target_path
        $current=if($present) { Get-FileDigest $i.target_path } else { $null }
        if ($current -eq $i.old) { continue }
        if (-not $present -and -not $i.old) { continue }
        if ($current -ne $i.new) { throw ('Unknown recovery target refused: '+$i.target) }
        if ($i.old -and (Get-FileDigest $i.backup_path) -ne $i.old) { throw 'Recovery backup mismatch' }
        $needed += $i
    }
    foreach ($i in $needed) {
        & $Guard
        Assert-TargetState $State $i $i.new
        if ($i.old) {
            $temporary=Join-Path $State.target_root ('Scripts\.'+$State.transaction_id+'-restore-'+(Split-Path -Leaf $i.target)+'.pending')
            Assert-SafePath $State.boundary $temporary
            if (Test-Path -LiteralPath $temporary) { throw 'Recovery stage already exists' }
            try {
                [IO.File]::Copy($i.backup_path,$temporary,$false)
                if ((Get-FileDigest $temporary) -ne $i.old) { throw 'Recovery stage mismatch' }
                Assert-SafePath $State.boundary $i.target_path
                [IO.File]::Replace($temporary,$i.target_path,(Join-Path $State.backup_root ('rollback-replaced-'+[guid]::NewGuid().ToString('N')+'-'+(Split-Path -Leaf $i.target))))
            } finally {
                Assert-SafePath $State.boundary $temporary
                if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary }
            }
            Assert-TargetState $State $i $i.old
        } else { Remove-Item -LiteralPath $i.target_path; Assert-TargetState $State $i $null }
        $i.status='restored'; Write-TransactionJournal $State $State.backup_root
    }
    Clear-TransactionStages $State
    if ((Get-FileDigest $State.shared_path) -ne $sharedAtRestore) { throw 'Shared mods.txt changed during recovery' }
    $State['restore_shared_sha256']=$sharedAtRestore
    $State.status='restored'; Write-TransactionJournal $State $State.backup_root
}
Export-ModuleMember -Function Get-FileDigest,Assert-SafePath,Get-SafeRelative,Read-StrictJson,Assert-HashValue,Read-ValidatedCandidate,Get-ValidatedRecoveryState,Write-TransactionJournal,New-FileTransaction,Stage-FileTransaction,Commit-TransactionFile,Clear-TransactionStages,Restore-FileTransaction
