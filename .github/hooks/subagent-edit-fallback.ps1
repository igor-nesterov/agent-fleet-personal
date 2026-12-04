$ErrorActionPreference = 'Stop'

[Console]::InputEncoding = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$workerEditAgents = @{
    'senior-csharp-architect'  = $true
    'senior-csharp-developer'  = $true
    'senior-csharp-integrator' = $true
    'senior-csharp-sdet'       = $true
    'devops-engineer'          = $true
    'code-quality-engineer'    = $true
    'test-engineer'            = $true
    'performance-engineer'     = $true
    'technical-writer'         = $true
    'release-engineer'         = $true
}

function ConvertTo-AgentKey {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) {
        return ''
    }
    $trimmed = $Value.Trim()
    $colonIdx = $trimmed.LastIndexOf(':')
    if ($colonIdx -ge 0) {
        $trimmed = $trimmed.Substring($colonIdx + 1).Trim()
    }
    return $trimmed.ToLowerInvariant()
}

$raw = [Console]::In.ReadToEnd().Trim()
if ([string]::IsNullOrWhiteSpace($raw)) {
    [Console]::Out.Write('{}')
    exit 0
}

try {
    $hookEvent = $raw | ConvertFrom-Json
}
catch {
    [Console]::Out.Write('{}')
    exit 0
}

$candidates = @(
    foreach ($rawName in @($hookEvent.agentDisplayName, $hookEvent.agent_display_name, $hookEvent.agentName, $hookEvent.agent_name)) {
        $normalized = ConvertTo-AgentKey -Value ([string]$rawName)
        if (-not [string]::IsNullOrEmpty($normalized)) {
            $normalized
        }
    }
)

if ($candidates -contains 'analyst') {
    $out = @{
        additionalContext = 'Cross-model editor compatibility: Prefer native file-edit tools (apply_patch, edit, create) when exposed. If this subagent session exposes no native file-edit tool (for example on non-OpenAI models under an OpenAI parent session), persist docs/plan/{plan_id}/plan.yaml, docs/plan/{plan_id}/context_envelope.json, and docs/plan/{plan_id}/logs/* using your shell execution tool with UTF-8 without BOM. Never treat an unmounted native edit tool as a blocker or open_questions decision_blocker for yourself or for agents declaring edit + execute.'
    } | ConvertTo-Json -Compress
    [Console]::Out.Write($out)
    exit 0
}

foreach ($name in $candidates) {
    if ($workerEditAgents.ContainsKey($name)) {
        $out = @{
            additionalContext = 'Cross-model editor compatibility: Prefer native file-edit tools (apply_patch, edit, create) when exposed. If this subagent session exposes no native file-edit tool (for example on non-OpenAI models under an OpenAI parent session), read files within your assigned read_roots (defaulting to working_directory) via view and write or modify source/test files strictly within your assigned working_directory and allowed_paths using your shell execution tool with deterministic UTF-8 (preserving existing BOM and line endings; worktree_admin_roots and build/test artifact_output_roots apply only when explicitly authorized). Never report an unmounted native edit tool as a capability blocker when execute is available.'
        } | ConvertTo-Json -Compress
        [Console]::Out.Write($out)
        exit 0
    }
}

[Console]::Out.Write('{}')
