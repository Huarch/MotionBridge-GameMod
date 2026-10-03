[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
Import-Module (Join-Path $PSScriptRoot 'Deployment-Transaction.psm1') -Force -DisableNameChecking
$fixtureRoot=Join-Path $PSScriptRoot ('_fixtures\'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $fixtureRoot | Out-Null
$checks=[Collections.Generic.List[string]]::new()
function Check([bool]$Value,[string]$Name) { if(-not $Value) { throw ('Fixture failed: '+$Name) };$checks.Add($Name) }
function Reject([scriptblock]$Call,[string]$Name) { $refused=$false;try { & $Call | Out-Null } catch { $refused=$true };Check $refused $Name }
function Put([string]$Path,[string]$Value) { [IO.File]::WriteAllText($Path,$Value,[Text.UTF8Encoding]::new($false)) }
function Case([string]$Name) {
    $boundary=Join-Path $fixtureRoot $Name;$target=Join-Path $boundary 'Game\Mods\fd_pose_trace';$candidate=Join-Path $boundary 'Candidate'
    New-Item -ItemType Directory -Path (Join-Path $target 'Scripts'),(Join-Path $candidate 'payload\Scripts') | Out-Null
    $shared=Join-Path $boundary 'Game\Mods\mods.txt';Put $shared 'shared untouched'
    foreach($leaf in @('metadata_integration.lua','formal_binding.lua','setting_values.lua','value_json.lua','value_schema.lua','value_sha256.lua','binding_probe.lua')) { Put (Join-Path $target ('Scripts\'+$leaf)) ('original '+$leaf) }
    $src=Join-Path $candidate 'payload\Scripts\fd_pose_trace.dll';Put $src 'synthetic 017 bytes never loaded'
    $dst=Join-Path $target 'Scripts\fd_pose_trace.dll';Put $dst 'synthetic 016 bytes never loaded'
    $files=@([ordered]@{source='payload/Scripts/fd_pose_trace.dll';target='Scripts/fd_pose_trace.dll';sha256=(Get-FileDigest $src);previous_sha256=(Get-FileDigest $dst);source_path=$src;source_boundary=$candidate})
    $backup=Join-Path $boundary ('FDPoseTrace-backups\diagnostic-017-20261003-010101-'+[guid]::NewGuid().ToString('N'))
    $state=New-FileTransaction $boundary $target $backup ('a'*64) $files $shared
    return [ordered]@{boundary=$boundary;target=$target;shared=$shared;backup=$backup;state=$state;candidate=[ordered]@{root=$candidate;manifest_sha256=('a'*64);files=$files}}
}
function Preserved($c,[string]$Name) {
    foreach($leaf in @('metadata_integration.lua','formal_binding.lua','setting_values.lua','value_json.lua','value_schema.lua','value_sha256.lua','binding_probe.lua')) { Check ([IO.File]::ReadAllText((Join-Path $c.target ('Scripts\'+$leaf))) -eq ('original '+$leaf)) ($Name+' unchanged '+$leaf) }
    Check ([IO.File]::ReadAllText($c.shared) -eq 'shared untouched') ($Name+' shared unchanged')
}
$noop={}
$c=Case 'complete';Stage-FileTransaction $c.state $noop;Commit-TransactionFile $c.state $c.state.files[0] $noop
Check ((Get-FileDigest $c.state.files[0].target_path) -eq $c.state.files[0].new) 'single native commit'
Preserved $c 'commit'
$r=Get-ValidatedRecoveryState $c.candidate $c.boundary $c.target $c.backup $c.shared;Restore-FileTransaction $r $noop
Check ((Get-FileDigest $c.state.files[0].target_path) -eq $c.state.files[0].old) 'single native restore';Preserved $c 'restore'
$c=Case 'commit-guard';Stage-FileTransaction $c.state $noop
Reject { Commit-TransactionFile $c.state $c.state.files[0] { throw 'synthetic closed-game guard failure' } } 'commit guard failure before mutation'
Restore-FileTransaction $c.state $noop
Check ((Get-FileDigest $c.state.files[0].target_path) -eq $c.state.files[0].old) 'guard failure restores baseline'
Check (-not (Test-Path -LiteralPath $c.state.files[0].stage_path)) 'guard failure stage cleaned'
$c=Case 'interrupted';Stage-FileTransaction $c.state $noop;$i=$c.state.files[0];$i.status='commit_intent';$c.state.status='committing';Write-TransactionJournal $c.state $c.backup
[IO.File]::Replace($i.stage_path,$i.target_path,(Join-Path $c.backup 'interrupted-old.dll'))
$r=Get-ValidatedRecoveryState $c.candidate $c.boundary $c.target $c.backup $c.shared;Restore-FileTransaction $r $noop
Check ((Get-FileDigest $i.target_path) -eq $i.old) 'single native interrupted recovery'
$c=Case 'unknown';Stage-FileTransaction $c.state $noop;Commit-TransactionFile $c.state $c.state.files[0] $noop;Put $c.state.files[0].target_path 'external unknown edit'
Reject { Restore-FileTransaction $c.state $noop } 'unknown native edit blocks recovery'
Check ([IO.File]::ReadAllText($c.state.files[0].target_path) -eq 'external unknown edit') 'unknown native edit retained'

# Candidate validation uses invented payload/review only, never real frontend.
$candidateDir=Join-Path $fixtureRoot 'manifest-case';New-Item -ItemType Directory -Path (Join-Path $candidateDir 'payload\Scripts') | Out-Null
$src=Join-Path $candidateDir 'payload\Scripts\fd_pose_trace.dll';Put $src 'invented native bytes never loaded'
$file=[ordered]@{source='payload/Scripts/fd_pose_trace.dll';target='Scripts/fd_pose_trace.dll';sha256=(Get-FileDigest $src);previous_sha256='13090858a2cbb572fc3d20fe1f90aa86343b42ac51da6e1646634d0d2ca68011'}
$manifest=[ordered]@{schema='fd-readonly-diagnostic-deployment/v1';version='0.1.7';edition='Playtest';diagnostic_only=$true;role_replacement_implemented=$false;recording_default='OFF';files=@($file)}
$manifestPath=Join-Path $candidateDir 'deployment-manifest.json';$reviewPath=Join-Path $candidateDir 'source-review.json'
$review=[ordered]@{approved=$true;unresolved_blockers=@();hashes_reviewed=[ordered]@{'payload/Scripts/fd_pose_trace.dll'=$file.sha256};installer_sha256=(Get-FileDigest (Join-Path $PSScriptRoot 'Apply-ReadOnlyDiagnostic-017.ps1'));restore_sha256=(Get-FileDigest (Join-Path $PSScriptRoot 'Restore-ReadOnlyDiagnostic-017.ps1'));transaction_module_sha256=(Get-FileDigest (Join-Path $PSScriptRoot 'Deployment-Transaction.psm1'))}
function Pin { Put $manifestPath ($manifest|ConvertTo-Json -Depth 10);$review.hashes_reviewed['deployment-manifest.json']=Get-FileDigest $manifestPath;Put $reviewPath ($review|ConvertTo-Json -Depth 10) }
Pin;$v=Read-ValidatedCandidate $candidateDir $PSScriptRoot
Check ($v.files.Count -eq 1 -and $v.files[0].target -ceq 'Scripts/fd_pose_trace.dll') 'strict one DLL reviewed manifest accepted'
$manifest.files=@();Pin;Reject { Read-ValidatedCandidate $candidateDir $PSScriptRoot } 'zero payload rejected'
$manifest.files=@($file,$file);Pin;Reject { Read-ValidatedCandidate $candidateDir $PSScriptRoot } 'second payload rejected'
$manifest.files=@($file);$file.previous_sha256='f'*64;Pin;Reject { Read-ValidatedCandidate $candidateDir $PSScriptRoot } 'wrong installed 016 hash rejected'
$file.previous_sha256=$null;Pin;Reject { Read-ValidatedCandidate $candidateDir $PSScriptRoot } 'null installed baseline rejected'
$file.Remove('previous_sha256');Pin;Reject { Read-ValidatedCandidate $candidateDir $PSScriptRoot } 'missing baseline rejected'
$file.previous_sha256='13090858a2cbb572fc3d20fe1f90aa86343b42ac51da6e1646634d0d2ca68011'
$file.target='Scripts/metadata_integration.lua';$file.source='payload/Scripts/metadata_integration.lua';Pin;Reject { Read-ValidatedCandidate $candidateDir $PSScriptRoot } 'Lua payload cannot replace DLL'
$file.target='Scripts/FD_pose_trace.dll';$file.source='payload/Scripts/FD_pose_trace.dll';Pin;Reject { Read-ValidatedCandidate $candidateDir $PSScriptRoot } 'case alias DLL rejected'
$file.target='Scripts/fd_pose_trace.dll';$file.source='payload/Scripts/fd_pose_trace.dll';$manifest.version='0.1.6';Pin;Reject { Read-ValidatedCandidate $candidateDir $PSScriptRoot } 'old manifest version rejected'
$manifest.version='0.1.7';$review.approved=$false;Pin;Reject { Read-ValidatedCandidate $candidateDir $PSScriptRoot } 'unapproved source rejected'
$review.approved=$true;Pin;Put $src 'mutated bytes';Reject { Read-ValidatedCandidate $candidateDir $PSScriptRoot } 'changed native artifact rejected'
$hashes=[ordered]@{}
foreach($name in @('Apply-ReadOnlyDiagnostic-017.ps1','Restore-ReadOnlyDiagnostic-017.ps1','Deployment-Transaction.psm1','verify_deployment.ps1')) {
    $tokens=$null;$errors=$null;[Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot $name),[ref]$tokens,[ref]$errors)|Out-Null
    Check ($errors.Count -eq 0) ($name+' parses');$hashes[$name]=Get-FileDigest (Join-Path $PSScriptRoot $name)
}
$report=[ordered]@{scope='private workspace filesystem only';game_installers_executed=$false;game_process_access=$false;actual_install_changed=$false;checks_passed=$checks.Count;checks=$checks;fixture_root=$fixtureRoot;hashes=$hashes}
Put (Join-Path $PSScriptRoot 'deployment-verification.json') ($report|ConvertTo-Json -Depth 8)
$report|ConvertTo-Json -Depth 8
