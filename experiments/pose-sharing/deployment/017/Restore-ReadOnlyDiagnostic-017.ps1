[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$CandidateRoot,[Parameter(Mandatory=$true)][string]$BackupRoot)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$bootstrap=Get-Content -LiteralPath (Join-Path $CandidateRoot 'source-review.json') -Raw | ConvertFrom-Json -AsHashtable
$modulePath=Join-Path $PSScriptRoot 'Deployment-Transaction.psm1'
if ($bootstrap.transaction_module_sha256 -notmatch '^[0-9a-f]{64}$' -or (Get-FileHash -LiteralPath $modulePath -Algorithm SHA256).Hash.ToLowerInvariant() -ne $bootstrap.transaction_module_sha256) { throw 'Unreviewed transaction module refused' }
Import-Module $modulePath -Force -DisableNameChecking
$candidate=Read-ValidatedCandidate $CandidateRoot $PSScriptRoot
$gameRoot='D:\SteamLibrary\steamapps\common\Operation Lovecraft Fallen Doll Playtest'
$targetRoot=Join-Path $gameRoot 'Paralogue\Binaries\Win64\ue4ss\Mods\fd_pose_trace'
$modsPath=Join-Path $gameRoot 'Paralogue\Binaries\Win64\ue4ss\Mods\mods.txt'
$guard={
    if (@(Get-Process -Name 'Paralogue-Win64-Shipping' -ErrorAction SilentlyContinue).Count) { throw 'Playtest is running; recovery requires it to exit' }
    foreach ($path in @($targetRoot,(Join-Path $targetRoot 'Scripts'),$modsPath,(Join-Path $targetRoot 'install-state.json'))) { Assert-SafePath $gameRoot $path }
    $owned=Read-StrictJson (Join-Path $targetRoot 'install-state.json')
    if ($owned.mod_name -ne 'fd_pose_trace' -or $owned.game_root -ne $gameRoot) { throw 'Exact owned Playtest diagnostic installation not found' }
}
& $guard
$state=Get-ValidatedRecoveryState $candidate $gameRoot $targetRoot $BackupRoot $modsPath
Restore-FileTransaction $state $guard
Write-Output ([ordered]@{restored=$true;version='0.1.6';backup=$BackupRoot;manifest_sha256=$candidate.manifest_sha256;shared_mods_txt_unchanged=$true;files=@($state.files | ForEach-Object { [ordered]@{target=$_.target;restored_sha256=$_.old} })} | ConvertTo-Json -Depth 8)
