$ErrorActionPreference = "Stop"

$workspace = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot ".."))
$moduleRoot = Join-Path $workspace "fd_tcode_probe\Scripts\fd_tcode"
$configPath = Join-Path $moduleRoot "config.lua"
$appPath = Join-Path $moduleRoot "app.lua"
$detectorPath = Join-Path $moduleRoot "core\hanime_detector.lua"
$hotReloadPath = Join-Path $moduleRoot "core\hot_reload.lua"
$catalogPath = Join-Path $moduleRoot "core\skeleton_catalog.lua"
$registryPath = Join-Path $moduleRoot "core\hanime_component_registry.lua"
$runtimePath = Join-Path $moduleRoot "core\hanime_runtime.lua"
$localActionGatePath = Join-Path $moduleRoot "core\local_player_action_gate.lua"
$streamPath = Join-Path $moduleRoot "core\skeleton_stream.lua"
$targetFramePath = Join-Path $moduleRoot "data\target_frame_catalog.lua"
$nonhumanBindingPath = Join-Path $moduleRoot "data\nonhuman_component_binding_data.lua"

$config = Get-Content -Raw -LiteralPath $configPath
$app = Get-Content -Raw -LiteralPath $appPath
$detector = Get-Content -Raw -LiteralPath $detectorPath
$hotReload = Get-Content -Raw -LiteralPath $hotReloadPath
$catalog = Get-Content -Raw -LiteralPath $catalogPath
$registry = Get-Content -Raw -LiteralPath $registryPath
$runtime = Get-Content -Raw -LiteralPath $runtimePath
$localActionGate = Get-Content -Raw -LiteralPath $localActionGatePath
$stream = Get-Content -Raw -LiteralPath $streamPath
$targetFrames = Get-Content -Raw -LiteralPath $targetFramePath
$nonhumanBinding = Get-Content -Raw -LiteralPath $nonhumanBindingPath

function Assert-Matches([string]$Text, [string]$Pattern, [string]$Message) {
    if ($Text -notmatch $Pattern) {
        throw $Message
    }
}

function Assert-NotMatches([string]$Text, [string]$Pattern, [string]$Message) {
    if ($Text -match $Pattern) {
        throw $Message
    }
}

Assert-NotMatches $config 'hanime_active_periodic_review_enabled' `
    "Periodic active gate review must not be configurable"
Assert-NotMatches $detector 'active_cached_polls|hanime_active_full_poll_stride|hanime_active_periodic_review_enabled' `
    "Periodic active gate review state returned to hanime_detector.lua"
Assert-Matches $localActionGate '/Script/Paralogue\.RoomManagerBase:OnLocalPlayerActionChanged' `
    "Verified local-player action hook is missing"
Assert-Matches $localActionGate 'handler\(select\(3, \.\.\.\)\)' `
    "Local action hook must forward only the new-action enum"
Assert-NotMatches $localActionGate 'select\((1|2|4), \.\.\.\)|GetLocalPlayerId|HPerformer|Roles|IsLocallyControlled|IsLocalController|Find(All|First)Of' `
    "Local action gate must not inspect identity, ownership, role, or manager objects"
Assert-Matches $localActionGate 'new_action == ACTION_IN_H or new_action == ACTION_IN_DUMMY_H[\s\S]*?set_active\(true' `
    "Local InH/InDummyH transitions must open the action gate"
Assert-Matches $localActionGate 'new_action == ACTION_NONE[\s\S]*?set_active\(false' `
    "Local None transition must close the action gate"
Assert-Matches $detector 'function HAnimeDetector\.sample\(\)[\s\S]*?local_action_active ~= true[\s\S]*?local_player_not_in_h[\s\S]*?ExperimentBinding\.sample' `
    "Closed local-player gate must stop before ExperimentBinding.sample"
Assert-Matches $detector 'function HAnimeDetector\.set_local_action_active\(active\)[\s\S]*?if active then[\s\S]*?transition_review_requested = true[\s\S]*?else[\s\S]*?HAnimeDetector\.clear_cache\(\)' `
    "Local action entry must review queued BeginPlay components and exit must clear old bindings"
Assert-Matches $catalog 'A_CharacterGala_' `
    "UE 5.7 Galatea Actor marker is missing"
Assert-Matches $nonhumanBinding '\["Ghoul"\]\s*=\s*\{[^}]*componentName="Mesh_Ghoul"' `
    "UE 5.7 Ghoul must bind Mesh_Ghoul and reject DickCap"
Assert-NotMatches ([regex]::Match($nonhumanBinding, '\["Ghoul"\]\s*=\s*\{[^}]*\}').Value) 'DickCap' `
    "UE 5.7 Ghoul DickCap helper must never become a body candidate"
Assert-Matches $nonhumanBinding '\["TchoTcho"\]\s*=\s*\{[^}]*componentNames=\{"Mesh_TchoTcho",\s*"Mesh_TchoTcho_opacity"\}' `
    "UE 5.7 TchoTcho must support ordinary and hidden-model body components"
Assert-Matches $nonhumanBinding '\["TchoTcho"\]\s*=\s*\{[\s\S]*?animBlueprintClasses=\{"AMBP_TchoTcho_C"\}' `
    "UE 5.7 TchoTcho must identify the body component currently carrying its AnimBP"
Assert-NotMatches ([regex]::Match($nonhumanBinding, '\["TchoTcho"\]\s*=\s*\{[^}]*\}').Value) 'DickCap' `
    "UE 5.7 TchoTcho DickCap helper must never become a body candidate"
Assert-Matches $registry 'function Registry\.binding_items\(\)[\s\S]*?has_exact_montage_event[\s\S]*?preferred_anim_class[\s\S]*?actor_generation' `
    "Display-mode body selection must prefer Montage, current AnimBP, then newest actor generation"
Assert-Matches $registry 'function Registry\.drop_role[\s\S]*?Registry\.pending = kept_pending' `
    "single-role actor replacement must purge stale pending preview components"
Assert-Matches $catalog 'find_owned_component_by_path[\s\S]*?StaticFindObject' `
    "UE 5.7 primary nonhuman meshes need a targeted path lookup before any global scan"
Assert-Matches $catalog 'local function actor_matches_entry[\s\S]*?entry\.nonhuman_direct == true[\s\S]*?monster_directory' `
    "direct BeginPlay lookup must recognize nonhuman actors by their exact static directory"
Assert-Matches $catalog 'function Catalog\.primary_components_from_actor[\s\S]*?actor_matches_entry\(actor_name, entry\)' `
    "nonhuman BeginPlay must use the same exact actor matcher as humanoid entries"

Assert-Matches $detector '(?s)function HAnimeDetector\.clear_cache\(\).*?transition_review_requested = false' `
    "Cache clear must discard stale transition requests"
foreach ($api in @(
    'request_component_discovery',
    'queue_component',
    'queue_actor_components',
    'observe_montage_play',
    'observe_montage_stop'
)) {
    $nextFunction = '(?=\r?\nfunction HAnimeDetector\.|\r?\nreturn HAnimeDetector)'
    $functionPattern = '(?s)function HAnimeDetector\.' + [regex]::Escape($api) + '\(.*?' + $nextFunction
    $functionMatch = [regex]::Match($detector, $functionPattern)
    if (-not $functionMatch.Success) {
        throw "Could not isolate HAnimeDetector.$api()"
    }
    Assert-Matches $functionMatch.Value 'transition_review_requested = true' `
        "HAnimeDetector.$api() must request one transition review"
}

Assert-Matches $runtime 'RegisterBeginPlayPostHook' `
    "Character BeginPlay transition signal is missing"
Assert-Matches $runtime 'Runtime\.detector\.queue_actor_components\(actor\)' `
    "Character BeginPlay must queue every directly owned primary component"
Assert-Matches $runtime '(?s)local queued = Runtime\.detector\.queue_actor_components\(actor\).*?local fallback_discovery = tonumber\(queued or 0\) <= 0.*?if fallback_discovery then\s*Runtime\.detector\.request_component_discovery' `
    "Character BeginPlay must use class discovery only when direct primary-component acquisition fails"
Assert-Matches $detector '(?s)function HAnimeDetector\.request_component_discovery\(class_names\).*?actor_scoped_request.*?direct_actor_queue_succeeded == true.*?return false' `
    "Detector hot reload must reject redundant actor-scoped discovery after a successful direct queue"
Assert-Matches $detector '(?s)function HAnimeDetector\.queue_actor_components\(actor\).*?direct_actor_queue_succeeded = #items > 0' `
    "Direct Actor acquisition must report whether its primary component was queued"
Assert-Matches $runtime 'Runtime\.detector\.clear_cache\(\)' `
    "World changes must invalidate active participant bindings"
Assert-Matches $runtime 'function Runtime\.local_action_changed\(active\)[\s\S]*?set_local_action_active[\s\S]*?SkeletonStream\.notify_hanime_event\(\)' `
    "Local action transitions must update the detector and wake the next stream tick"
Assert-NotMatches $runtime 'local_player_action_probe|observe_character' `
    "Runtime must not retain the removed ownership probe"
Assert-Matches $app 'RegisterKeyBind\(Key\.F10, stable_reload_callback\)' `
    "F10 must use the stable application-level reload dispatcher"
Assert-Matches $app 'HotReload\.reload_modules\(MAIN_RELOAD_MODULES\)' `
    "F10 must reload the ordered main runtime module list"
Assert-Matches $app '(?s)"fd_tcode\.data\.target_frame_catalog",.*?"fd_tcode\.core\.hanime_motion_contract"' `
    "F10 must reload target contact frames before rebuilding the motion contract"
Assert-Matches $hotReload '(?s)package\.loaded\[item\.name\] = nil.*?copy_table\(item\.identity, replacement\)' `
    "Hot reload must preserve module table identity for existing closures"
Assert-Matches $hotReload '(?s)if not ok or type\(replacement\) ~= "table" then.*?restore\(checkpoint\)' `
    "Hot reload must restore the previous module state when a replacement fails"
Assert-NotMatches ($app + "`n" + $hotReload + "`n" + $runtime + "`n" + $detector) 'RestartMod\(' `
    "UE 5.7 main runtime hot reload must not restart the complete Mod"
Assert-Matches $targetFrames 'schema_version\s*=\s*2' `
    "Target contact-frame protocol must identify the plane-intersection schema"
Assert-Matches $targetFrames 'local function entrance[\s\S]*?plane\([^\r\n]*"plane_intersection"\)[\s\S]*?frame\.mode\s*=\s*"plane_intersection"' `
    "Penetration entrances must explicitly opt into plane-intersection translations"
Assert-Matches $stream '"translationMode":"%s"[\s\S]*?frame\.translationMode' `
    "Skeleton packets must forward the adapter-declared target translation mode"
Assert-Matches $stream '(?s)local function reset_action_cache_if_changed\(identity\).*?previous_hanime_id ~= next_hanime_id.*?GenericHAnimeProbe\.clear_cache\(\).*?SkeletonStream\.active_hanime_id = next_hanime_id' `
    "A confirmed direct HAnime switch must reset action-scoped probe caches"
$actionReset = [regex]::Match($stream, '(?s)local function reset_action_cache_if_changed\(identity\).*?(?=local function sample_once)').Value
Assert-NotMatches $actionReset 'HAnimeDetector\.clear_cache|ComponentRegistry\.clear' `
    "A direct action switch must preserve verified participant component bindings"

Write-Output "HAnime gate contract verified: local action only; all-contact binding; BeginPlay queue preserved"
