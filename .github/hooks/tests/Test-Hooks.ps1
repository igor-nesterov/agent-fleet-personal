$ErrorActionPreference = 'Stop'

$HooksDir = Split-Path -Path $PSScriptRoot -Parent
$FallbackScript = Join-Path -Path $HooksDir -ChildPath 'subagent-edit-fallback.ps1'
$GuardScript = Join-Path -Path $HooksDir -ChildPath 'analyst-shell-guard.ps1'
$DotnetLeadGuardScript = Join-Path -Path $HooksDir -ChildPath 'dotnet-lead-guard.ps1'
$FallbackConfig = Join-Path -Path $HooksDir -ChildPath 'subagent-edit-fallback.json'
$defaultHostExe = if ($PSVersionTable.Platform -eq 'Unix') { 'pwsh' } else { 'powershell' }

function Invoke-HookScript {
    param(
        [Parameter(Mandatory = $true)][string]$ScriptPath,
        [Parameter(Mandatory = $true)][object]$Payload,
        [string]$HostExe = $defaultHostExe
    )
    $json = $Payload | ConvertTo-Json -Depth 6 -Compress
    $invokeArgs = @('-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', $ScriptPath)
    $out = $json | & $HostExe @invokeArgs
    if ($LASTEXITCODE -ne 0) {
        throw "Hook script '$ScriptPath' under '$HostExe' exited with code $LASTEXITCODE."
    }
    return ($out -join "`n") | ConvertFrom-Json
}

# 1. Validate hook config JSON structure
$cfg = Get-Content -LiteralPath $FallbackConfig -Raw | ConvertFrom-Json
if ($cfg.version -ne 1 -or -not $cfg.hooks.subagentStart -or $cfg.hooks.subagentStart.Count -ne 1) {
    throw 'Invalid subagent-edit-fallback.json structure.'
}

# 2. subagentStart injects context for analyst (direct and hashed agentName)
$resAnalyst = Invoke-HookScript -ScriptPath $FallbackScript -Payload @{
    sessionId = 's1'
    timestamp = 1700000000000
    cwd = 'D:\repos\agents-fleet'
    agentName = 'vscode-agent-1234567890abcdef'
    agentDisplayName = 'analyst'
}
if (-not $resAnalyst.additionalContext -or $resAnalyst.additionalContext -notmatch 'docs/plan/\{plan_id\}/plan\.yaml') {
    throw 'Expected planner fallback context for analyst.'
}

# 3. subagentStart injects context for senior-csharp-sdet and senior-csharp-developer, but NOT dotnet-lead
$resSdet = Invoke-HookScript -ScriptPath $FallbackScript -Payload @{
    sessionId = 's1'
    timestamp = 1700000000000
    cwd = 'D:\repos\agents-fleet'
    agentName = 'senior-csharp-sdet'
}
if (-not $resSdet.additionalContext -or $resSdet.additionalContext -notmatch 'allowed_paths') {
    throw 'Expected worker fallback context for senior-csharp-sdet.'
}

$resDeveloper = Invoke-HookScript -ScriptPath $FallbackScript -Payload @{
    sessionId = 's1'
    timestamp = 1700000000000
    cwd = 'D:\repos\agents-fleet'
    agentName = 'senior-csharp-developer'
}
if (-not $resDeveloper.additionalContext -or $resDeveloper.additionalContext -notmatch 'allowed_paths') {
    throw 'Expected worker fallback context for senior-csharp-developer.'
}

$resDotnetLead = Invoke-HookScript -ScriptPath $FallbackScript -Payload @{
    sessionId = 's1'
    timestamp = 1700000000000
    cwd = 'D:\repos\agents-fleet'
    agentName = 'dotnet-lead'
}
if ($null -ne $resDotnetLead.additionalContext) {
    throw 'Expected no edit fallback context for pure orchestrator dotnet-lead.'
}

# 4. subagentStart emits empty object for read-only agents
$resReadOnly = Invoke-HookScript -ScriptPath $FallbackScript -Payload @{
    sessionId = 's1'
    timestamp = 1700000000000
    cwd = 'D:\repos\agents-fleet'
    agentName = 'application-security-engineer'
}
if ($null -ne $resReadOnly.additionalContext) {
    throw 'Expected no additionalContext for read-only agent.'
}

# 5. analyst-shell-guard allows non-shell tools immediately
$resView = Invoke-HookScript -ScriptPath $GuardScript -Payload @{
    toolName = 'view'
    toolArgs = @{ path = 'D:\repos\Foo\src\Program.cs' }
}
if ($null -ne $resView.permissionDecision) {
    throw 'Expected view tool to pass without permissionDecision.'
}

# 6. analyst-shell-guard allows writing plan.yaml even when plan body mentions dotnet build / git worktree / .cs
$planWriteCmd = @(
    "`$dir = 'D:\repos\dotnet-service\docs\plan\20261122-logging'"
    'New-Item -ItemType Directory -Force -Path $dir | Out-Null'
    '$content = @'''
    'plan_id: 20261122-logging'
    'tasks:'
    '  - id: build-and-test'
    '    context_files:'
    '      - path: src/Program.cs'
    '    commands:'
    '      - dotnet build src/App.csproj'
    '      - git worktree add ../wt'
    '''@'
    '[System.IO.File]::WriteAllText("$dir\plan.yaml", $content, [System.Text.UTF8Encoding]::new($false))'
) -join "`n"
$resPlanOk = Invoke-HookScript -ScriptPath $GuardScript -Payload @{
    toolName = 'powershell'
    toolArgs = @{ command = $planWriteCmd }
}
if ($null -ne $resPlanOk.permissionDecision) {
    throw "Expected valid plan.yaml write to be allowed, got: $($resPlanOk.permissionDecisionReason)"
}

# 7. analyst-shell-guard allows writing to .copilot/session-state/
$sessionWriteCmd = "[System.IO.File]::WriteAllText('C:\Users\dev\.copilot\session-state\abc\files\context_envelope.json', '{}')"
$resSessionOk = Invoke-HookScript -ScriptPath $GuardScript -Payload @{
    tool_name = 'Bash'
    tool_input = @{ command = $sessionWriteCmd }
}
if ($null -ne $resSessionOk.permissionDecision) {
    throw "Expected session-state write to be allowed, got: $($resSessionOk.permissionDecisionReason)"
}

# 8. analyst-shell-guard denies dotnet build
$resDotnet = Invoke-HookScript -ScriptPath $GuardScript -Payload @{
    toolName = 'powershell'
    toolArgs = @{ command = 'dotnet build src/App.csproj' }
}
if ($resDotnet.permissionDecision -ne 'deny') {
    throw 'Expected dotnet build to be denied for analyst.'
}

# 9. analyst-shell-guard denies mutating git commands
$resGit = Invoke-HookScript -ScriptPath $GuardScript -Payload @{
    toolName = 'powershell'
    toolArgs = @{ command = 'git commit -m "wip"' }
}
if ($resGit.permissionDecision -ne 'deny') {
    throw 'Expected git commit to be denied for analyst.'
}

# 10. analyst-shell-guard denies writing outside docs/plan and session-state
$resSrcWrite = Invoke-HookScript -ScriptPath $GuardScript -Payload @{
    toolName = 'powershell'
    toolArgs = @{ command = "[System.IO.File]::WriteAllText('D:\repos\App\src\Program.cs', '// edit')" }
}
if ($resSrcWrite.permissionDecision -ne 'deny') {
    throw 'Expected source file write to be denied for analyst.'
}

# 11. analyst-shell-guard denies parent-directory traversal out of docs/plan
$resTraversal = Invoke-HookScript -ScriptPath $GuardScript -Payload @{
    toolName = 'powershell'
    toolArgs = @{ command = "[System.IO.File]::WriteAllText('D:\repos\App\docs\plan\..\..\README.md', 'bad')" }
}
if ($resTraversal.permissionDecision -ne 'deny') {
    throw 'Expected path traversal write to be denied for analyst.'
}

# 12. analyst-shell-guard denies mixed command targeting both docs/plan and an unrelated file
$resMixed = Invoke-HookScript -ScriptPath $GuardScript -Payload @{
    toolName = 'powershell'
    toolArgs = @{ command = "New-Item -ItemType Directory -Force 'D:\repos\App\docs\plan\p1'; Set-Content 'D:\repos\App\README.md' 'bad'" }
}
if ($resMixed.permissionDecision -ne 'deny') {
    throw 'Expected mixed write targeting README.md to be denied for analyst.'
}

# 13. dotnet-lead-guard allows canonical and runtime vscode-agent-* worker aliases, and denies non-department agents
$fleetRepoRoot = Split-Path -Path (Split-Path -Path $HooksDir -Parent) -Parent
$sha1 = [System.Security.Cryptography.SHA1]::Create()
$sdetSlash = (Join-Path -Path $fleetRepoRoot -ChildPath '.github\agents\senior-csharp-sdet.agent.md').Replace('\', '/')
$sdetUri = if ($sdetSlash -match '^([A-Za-z]):/(.*)$') { 'file:///' + $Matches[1].ToLowerInvariant() + '%3A/' + $Matches[2] } else { "file://$sdetSlash" }
$sdetHash = (($sha1.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($sdetUri)) | ForEach-Object { $_.ToString('x2') }) -join '')
$devopsSlash = (Join-Path -Path $fleetRepoRoot -ChildPath '.github\agents\devops-engineer.agent.md').Replace('\', '/')
$devopsUri = if ($devopsSlash -match '^([A-Za-z]):/(.*)$') { 'file:///' + $Matches[1].ToLowerInvariant() + '%3A/' + $Matches[2] } else { "file://$devopsSlash" }
$devopsHash = (($sha1.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($devopsUri)) | ForEach-Object { $_.ToString('x2') }) -join '')
$sha1.Dispose()

foreach ($allowedWorker in @('senior-csharp-architect', 'senior-csharp-developer', 'senior-csharp-integrator', 'senior-csharp-sdet', "vscode-agent-$sdetHash")) {
    $resAllowedTask = Invoke-HookScript -ScriptPath $DotnetLeadGuardScript -Payload @{
        cwd = $fleetRepoRoot
        toolName = 'task'
        toolArgs = @{ agent_type = $allowedWorker; name = 'w1'; description = 'slice'; prompt = 'implement' }
    }
    if ($null -ne $resAllowedTask.permissionDecision) {
        throw "Expected dotnet-lead-guard to allow $allowedWorker, got: $($resAllowedTask.permissionDecisionReason)"
    }
}

foreach ($blockedAgent in @('devops-engineer', 'general-purpose', 'explore', 'test-engineer', 'vscode-agent-deadbeef', "vscode-agent-$devopsHash")) {
    $resDeniedTask = Invoke-HookScript -ScriptPath $DotnetLeadGuardScript -Payload @{
        cwd = $fleetRepoRoot
        toolName = 'task'
        toolArgs = @{ agent_type = $blockedAgent; name = 'bad'; description = 'bypass'; prompt = 'bypass' }
    }
    if ($resDeniedTask.permissionDecision -ne 'deny') {
        throw "Expected dotnet-lead-guard to deny delegation to $blockedAgent."
    }
}

# 14. dotnet-lead-guard allows dotnet build/test verification (including log redirection/tee), but denies direct C# edits and mutating git
foreach ($allowedBuildCmd in @(
    'dotnet test src/MyService.Tests/MyService.Tests.csproj --nologo',
    'dotnet build src/MyService/MyService.csproj --nologo > build.log 2>&1',
    'dotnet test tests/MyService.Tests.csproj | Tee-Object -FilePath artifacts/test.log'
)) {
    $resLeadVerify = Invoke-HookScript -ScriptPath $DotnetLeadGuardScript -Payload @{
        toolName = 'powershell'
        toolArgs = @{ command = $allowedBuildCmd }
    }
    if ($null -ne $resLeadVerify.permissionDecision) {
        throw "Expected dotnet-lead-guard to allow '$allowedBuildCmd', got: $($resLeadVerify.permissionDecisionReason)"
    }
}

$resLeadRedirectCs = Invoke-HookScript -ScriptPath $DotnetLeadGuardScript -Payload @{
    toolName = 'powershell'
    toolArgs = @{ command = 'echo "class Foo {}" > src/Foo.cs' }
}
if ($resLeadRedirectCs.permissionDecision -ne 'deny') {
    throw 'Expected dotnet-lead-guard to deny redirecting output into .cs file.'
}

$resLeadDirectEdit = Invoke-HookScript -ScriptPath $DotnetLeadGuardScript -Payload @{
    toolName = 'apply_patch'
    toolArgs = @{ input = '*** Begin Patch' }
}
if ($resLeadDirectEdit.permissionDecision -ne 'deny') {
    throw 'Expected dotnet-lead-guard to deny direct apply_patch tool.'
}

$resLeadShellWriteCs = Invoke-HookScript -ScriptPath $DotnetLeadGuardScript -Payload @{
    toolName = 'powershell'
    toolArgs = @{ command = "[System.IO.File]::WriteAllText('D:\repos\App\src\Foo.cs', 'class Foo {}')" }
}
if ($resLeadShellWriteCs.permissionDecision -ne 'deny') {
    throw 'Expected dotnet-lead-guard to deny shell write to .cs file.'
}

$resLeadGitCommit = Invoke-HookScript -ScriptPath $DotnetLeadGuardScript -Payload @{
    toolName = 'powershell'
    toolArgs = @{ command = 'git commit -m "bad"' }
}
if ($resLeadGitCommit.permissionDecision -ne 'deny') {
    throw 'Expected dotnet-lead-guard to deny git commit.'
}

# 15. Smoke-test scripts under pwsh (PowerShell 7+) as well when available
if ($null -ne (Get-Command -Name 'pwsh' -ErrorAction SilentlyContinue)) {
    $resPwshFallback = Invoke-HookScript -ScriptPath $FallbackScript -HostExe 'pwsh' -Payload @{
        sessionId = 's1'
        timestamp = 1700000000000
        cwd = 'D:\repos\agents-fleet'
        agentName = 'senior-csharp-developer'
    }
    if (-not $resPwshFallback.additionalContext) {
        throw 'Expected pwsh fallback context for senior-csharp-developer.'
    }

    $resPwshGuard = Invoke-HookScript -ScriptPath $GuardScript -HostExe 'pwsh' -Payload @{
        tool_name = 'Bash'
        tool_input = @{ command = 'dotnet test' }
    }
    if ($resPwshGuard.permissionDecision -ne 'deny') {
        throw 'Expected pwsh guard to deny dotnet test.'
    }

    $resPwshLeadGuard = Invoke-HookScript -ScriptPath $DotnetLeadGuardScript -HostExe 'pwsh' -Payload @{
        tool_name = 'task'
        tool_input = @{ agent_type = 'devops-engineer' }
    }
    if ($resPwshLeadGuard.permissionDecision -ne 'deny') {
        throw 'Expected pwsh dotnet-lead-guard to deny non-C# delegation.'
    }
}

# 16. A worker in the workspace does not need any Windows user-profile directories.
$savedProfile = $env:USERPROFILE
$savedAppData = $env:APPDATA
try {
    $env:USERPROFILE = $null
    $env:APPDATA = $null
    foreach ($worker in @('senior-csharp-sdet', "vscode-agent-$sdetHash", 'devops-engineer')) {
        $decision = Invoke-HookScript -ScriptPath $DotnetLeadGuardScript -Payload @{
            cwd = $fleetRepoRoot
            toolName = 'task'
            toolArgs = @{ agent_type = $worker }
        }
        $expected = if ($worker -eq 'devops-engineer') { 'deny' } else { $null }
        if ($null -eq $decision -or $decision.permissionDecision -ne $expected) {
            throw "Incorrect worker decision without profile directories: $worker"
        }
    }
}
finally {
    $env:USERPROFILE = $savedProfile
    $env:APPDATA = $savedAppData
}

Write-Host 'All 16 PowerShell hook tests passed.'
