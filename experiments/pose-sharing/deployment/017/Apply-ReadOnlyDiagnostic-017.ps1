[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$CandidateRoot)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
# Bootstrap verifies the module bytes before importing its code. The module
# then performs strict JSON/path/full candidate and script hash validation.
$bootstrap=Get-Content -LiteralPath (Join-Path $CandidateRoot 'source-review.json') -Raw | ConvertFrom-Json -AsHashtable
$modulePath=Join-Path $PSScriptRoot 'Deployment-Transaction.psm1'
if ($bootstrap.transaction_module_sha256 -notmatch '^[0-9a-f]{64}$' -or (Get-FileHash -LiteralPath $modulePath -Algorithm SHA256).Hash.ToLowerInvariant() -ne $bootstrap.transaction_module_sha256) { throw 'Unreviewed transaction module refused' }
Import-Module $modulePath -Force -DisableNameChecking
$candidate=Read-ValidatedCandidate $CandidateRoot $PSScriptRoot
$gameRoot='D:\SteamLibrary\steamapps\common\Operation Lovecraft Fallen Doll Playtest'
$targetRoot=Join-Path $gameRoot 'Paralogue\Binaries\Win64\ue4ss\Mods\fd_pose_trace'
$modsPath=Join-Path $gameRoot 'Paralogue\Binaries\Win64\ue4ss\Mods\mods.txt'
$guard={
    if (@(Get-Process -Name 'Paralogue-Win64-Shipping' -ErrorAction SilentlyContinue).Count) { throw 'Playtest is running; installation/recovery requires it to exit' }
    foreach ($path in @($targetRoot,(Join-Path $targetRoot 'Scripts'),$modsPath,(Join-Path $targetRoot 'install-state.json'))) { Assert-SafePath $gameRoot $path }
    $owned=Read-StrictJson (Join-Path $targetRoot 'install-state.json')
    if ($owned.mod_name -ne 'fd_pose_trace' -or $owned.game_root -ne $gameRoot) { throw 'Exact owned Playtest diagnostic installation not found' }
}
& $guard
$id='diagnostic-017-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N')
$backupRoot=Join-Path (Join-Path $gameRoot 'FDPoseTrace-backups') $id
$state=$null
try {
    $state=New-FileTransaction $gameRoot $targetRoot $backupRoot $candidate.manifest_sha256 $candidate.files $modsPath
    Stage-FileTransaction $state $guard
    foreach ($item in $state.files) { Commit-TransactionFile $state $item $guard }
    & $guard
    if ((Get-FileDigest $modsPath) -ne $state.shared_sha256) { throw 'Shared mods.txt changed during installation' }
    $state.status='committed'; Write-TransactionJournal $state $backupRoot
    $report=[ordered]@{version='0.1.7';diagnostic_only=$true;installed=$true;recording_default='OFF';role_replacement_implemented=$false;manifest_sha256=$candidate.manifest_sha256;backup=$backupRoot;target=$targetRoot;shared_mods_txt_unchanged=$true;files=@($state.files | ForEach-Object { [ordered]@{target=$_.target;previous_sha256=$_.old;installed_sha256=$_.new} })}
    Write-Output ($report | ConvertTo-Json -Depth 8)
} catch {
    $failure=$_
    if ($state) {
        try { Restore-FileTransaction $state $guard }
        catch { throw ('Installation failed: '+$failure.Exception.Message+'; automatic rollback refused/incomplete: '+$_.Exception.Message+'; retained journal: '+(Join-Path $backupRoot 'transaction.json')) }
    }
    throw $failure
} finally {
    if ($state) { Clear-TransactionStages $state }
}
