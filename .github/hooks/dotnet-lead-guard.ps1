$ErrorActionPreference = 'Stop'

[Console]::InputEncoding = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$allowedWorkerNames = @(
    'senior-csharp-architect',
    'senior-csharp-developer',
    'senior-csharp-integrator',
    'senior-csharp-sdet'
)

$agentTools = @{
    'task'          = $true
    'agent'         = $true
    'runsubagent'   = $true
}

$directEditTools = @{
    'edit'        = $true
    'apply_patch' = $true
    'create'      = $true
    'editfiles'   = $true
}

$shellTools = @{
    'powershell'  = $true
    'bash'        = $true
    'sh'          = $true
    'cmd'         = $true
    'local_shell' = $true
}

$forbiddenGitPattern = '(?i)(?:^|[;\r\n|&({])\s*(?:[&.]\s*)?[''"]?git(?:\.exe)?[''"]?\s+(?:(?:--no-pager|-[Cc]\s+(?:''[^'']*''|"[^"]*"|\S+))\s+)*(?:add|commit|push|pull|fetch|merge|rebase|reset|checkout|switch|restore|clean|stash|cherry-pick|revert|tag|worktree|am|apply)\b'
$nonRedirectMutationPattern = '(?i)\b(?:WriteAllText|WriteAllBytes|WriteAllLines|AppendAllText|AppendAllLines|Set-Content|Add-Content|Out-File|Tee-Object|New-Item|Remove-Item|Move-Item|Copy-Item|Clear-Content|CreateDirectory|writeFileSync|writeFile|appendFileSync|mkdirSync|mkdir|rm|mv|cp|tee)\b'
$redirectClausePattern = '(?:^|(?<=[^<>]))(?:\d+|\*)?>{1,2}(?![>&])\s*(?:''(?<sq>[^'']+)''|"(?<dq>[^"]+)"|(?<bare>[^\s;|&<>()]+))'
$forbiddenSourceExtPattern = '(?i)\.(?:cs|csx|razor|cshtml|csproj|sln|props|targets|bicep|bicepparam|ps1|psm1|psd1)(?:[''"\s;,)]|$)'

function Write-DenyDecision {
    param([Parameter(Mandatory = $true)][string]$Reason)
    $out = @{
        permissionDecision       = 'deny'
        permissionDecisionReason = $Reason
    } | ConvertTo-Json -Compress
    [Console]::Out.Write($out)
}

function Get-Sha1Hex {
    param([Parameter(Mandatory = $true)][string]$Text)
    $sha1 = [System.Security.Cryptography.SHA1]::Create()
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($Text)
        return (($sha1.ComputeHash($bytes) | ForEach-Object { $_.ToString('x2') }) -join '')
    }
    finally {
        $sha1.Dispose()
    }
}

function Get-FileUriCandidates {
    param([Parameter(Mandatory = $true)][string]$FilePath)
    $slash = $FilePath.Replace('\', '/')
    if ($slash -match '^([A-Za-z]):/(.*)$') {
        $drvLower = $Matches[1].ToLowerInvariant()
        $drvUpper = $Matches[1].ToUpperInvariant()
        $rest = $Matches[2]
        return @(
            "file:///$drvLower%3A/$rest",
            "file:///$drvUpper%3A/$rest",
            "file:///$drvLower`:/$rest",
            "file:///$drvUpper`:/$rest"
        )
    }
    if ($slash.StartsWith('/')) {
        return @("file://$slash")
    }
    return @()
}

function Get-AllowedWorkerTargets {
    param([string]$EventCwd)
    $map = @{}
    foreach ($w in $allowedWorkerNames) {
        $map[$w] = $true
    }

    $candidateAgentDirs = [System.Collections.Generic.List[string]]::new()
    $seedRoots = @()
    if (-not [string]::IsNullOrWhiteSpace($EventCwd)) {
        $seedRoots += $EventCwd
    }
    $seedRoots += (Get-Location).Path
    $repoFromHook = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    if (-not [string]::IsNullOrWhiteSpace($repoFromHook)) {
        $seedRoots += $repoFromHook
    }

    foreach ($seed in $seedRoots) {
        $curr = $seed
        for ($depth = 0; $depth -lt 6 -and -not [string]::IsNullOrWhiteSpace($curr); $depth++) {
            $agentsDir = Join-Path $curr '.github\agents'
            if (-not $candidateAgentDirs.Contains($agentsDir)) {
                $candidateAgentDirs.Add($agentsDir)
            }
            $parent = Split-Path -Parent $curr
            if ([string]::IsNullOrWhiteSpace($parent) -or $parent -eq $curr) {
                break
            }
            $curr = $parent
        }
    }

    $userDirs = @(
        if (-not [string]::IsNullOrWhiteSpace($env:USERPROFILE)) {
            Join-Path $env:USERPROFILE '.copilot\agents'
        }
        if (-not [string]::IsNullOrWhiteSpace($env:APPDATA)) {
            Join-Path $env:APPDATA 'Code\User\prompts'
            Join-Path $env:APPDATA 'Code - Insiders\User\prompts'
        }
    )
    foreach ($userDir in $userDirs) {
        if (-not $candidateAgentDirs.Contains($userDir)) {
            $candidateAgentDirs.Add($userDir)
        }
    }

    foreach ($dir in $candidateAgentDirs) {
        foreach ($w in $allowedWorkerNames) {
            $agentFile = Join-Path $dir "$w.agent.md"
            foreach ($uri in (Get-FileUriCandidates -FilePath $agentFile)) {
                $hash = Get-Sha1Hex -Text $uri
                $map["vscode-agent-$hash"] = $true
            }
        }
    }

    return $map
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

function Remove-HereStringBodies {
    param([string]$CommandText)
    $stripped = [regex]::Replace($CommandText, "(?s)@'.*?'@", "''")
    $stripped = [regex]::Replace($stripped, '(?s)@".*?"@', '""')
    $stripped = [regex]::Replace(
        $stripped,
        '(?s)<<-?\s*([''"]?)([A-Za-z_][A-Za-z0-9_]*)\1[^\r\n]*\r?\n.*?\r?\n\s*\2(?=\r?\n|$)',
        "''"
    )
    return $stripped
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
    Write-DenyDecision -Reason 'Malformed preToolUse hook input JSON.'
    exit 0
}

$toolName = if ($null -ne $hookEvent.toolName) { [string]$hookEvent.toolName } elseif ($null -ne $hookEvent.tool_name) { [string]$hookEvent.tool_name } else { '' }
$toolKey = $toolName.ToLowerInvariant()

if ($directEditTools.ContainsKey($toolKey)) {
    Write-DenyDecision -Reason 'dotnet-lead is a pure sub-orchestrator: delegate file modifications to senior-csharp-architect, senior-csharp-developer, senior-csharp-integrator, or senior-csharp-sdet.'
    exit 0
}

$argsObj = if ($null -ne $hookEvent.toolArgs) { $hookEvent.toolArgs } elseif ($null -ne $hookEvent.tool_input) { $hookEvent.tool_input } else { $null }
if ($argsObj -is [string]) {
    try {
        $argsObj = $argsObj | ConvertFrom-Json
    }
    catch {
        Write-DenyDecision -Reason 'Malformed tool arguments JSON.'
        exit 0
    }
}

if ($agentTools.ContainsKey($toolKey)) {
    $rawTarget = ''
    if ($null -ne $argsObj) {
        if ($null -ne $argsObj.agent_type) {
            $rawTarget = [string]$argsObj.agent_type
        }
        elseif ($null -ne $argsObj.agentType) {
            $rawTarget = [string]$argsObj.agentType
        }
        elseif ($null -ne $argsObj.agentName) {
            $rawTarget = [string]$argsObj.agentName
        }
        elseif ($null -ne $argsObj.subagent_type) {
            $rawTarget = [string]$argsObj.subagent_type
        }
    }

    $eventCwd = if ($null -ne $hookEvent.cwd) { [string]$hookEvent.cwd } else { '' }
    $allowedDepartmentWorkers = Get-AllowedWorkerTargets -EventCwd $eventCwd
    $targetKey = ConvertTo-AgentKey -Value $rawTarget
    if (-not $allowedDepartmentWorkers.ContainsKey($targetKey)) {
        Write-DenyDecision -Reason "dotnet-lead can only delegate to C# department workers (senior-csharp-architect, senior-csharp-developer, senior-csharp-integrator, senior-csharp-sdet). Denied target: '$rawTarget'."
        exit 0
    }

    [Console]::Out.Write('{}')
    exit 0
}

if ($shellTools.ContainsKey($toolKey)) {
    $command = if ($null -ne $argsObj -and $null -ne $argsObj.command) { [string]$argsObj.command } else { '' }
    if ([string]::IsNullOrWhiteSpace($command)) {
        [Console]::Out.Write('{}')
        exit 0
    }

    $codeWithoutBodies = Remove-HereStringBodies -CommandText $command

    if ($codeWithoutBodies -match $forbiddenGitPattern) {
        Write-DenyDecision -Reason 'dotnet-lead is an orchestrator: mutating git commands (commit, push, worktree, reset, checkout) are prohibited; delegate worktree ops to senior-csharp-integrator.'
        exit 0
    }

    $hasSourceVarAssignment = $codeWithoutBodies -match "(?im)\$[A-Za-z_][A-Za-z0-9_:]*\s*=\s*[^\r\n;]*$forbiddenSourceExtPattern"

    $redirectMatches = [regex]::Matches($codeWithoutBodies, $redirectClausePattern)
    foreach ($rm in $redirectMatches) {
        $redirTarget = if ($rm.Groups['sq'].Success) {
            $rm.Groups['sq'].Value
        }
        elseif ($rm.Groups['dq'].Success) {
            $rm.Groups['dq'].Value
        }
        else {
            $rm.Groups['bare'].Value
        }

        if ($redirTarget -match $forbiddenSourceExtPattern) {
            Write-DenyDecision -Reason "dotnet-lead cannot redirect output into source/project files ('$redirTarget'); delegate code/test edits to C# department workers."
            exit 0
        }

        if ($redirTarget -match '^\$(?!null$)[A-Za-z_][A-Za-z0-9_]*$' -and $hasSourceVarAssignment) {
            Write-DenyDecision -Reason 'dotnet-lead cannot redirect output into a variable referencing a source/project file.'
            exit 0
        }
    }

    $withoutSafeRedirects = [regex]::Replace($codeWithoutBodies, $redirectClausePattern, ' ')
    $withoutSafeLogPipes = [regex]::Replace(
        $withoutSafeRedirects,
        '(?i)\|\s*(?:Tee-Object|Out-File|tee)(?:\.exe)?\b(?<sink>[^|;\r\n]*)',
        {
            param($m)
            $sinkArgs = $m.Groups['sink'].Value
            if ($sinkArgs -match $forbiddenSourceExtPattern -or ($sinkArgs -match '\$[A-Za-z_]' -and $hasSourceVarAssignment)) {
                return $m.Value
            }
            return ' '
        }
    )

    $isMutating = ($withoutSafeLogPipes -match $nonRedirectMutationPattern) -or ($withoutSafeLogPipes -match '(?is)\b(?:node|python3?|pwsh|powershell)\b.*\b(?:fs\.|writeFile|WriteAll|open\s*\()')
    if ($isMutating -and ($withoutSafeLogPipes -match $forbiddenSourceExtPattern -or $command -match $forbiddenSourceExtPattern)) {
        Write-DenyDecision -Reason 'dotnet-lead cannot create or modify source/project files via shell; delegate code/test edits to C# department workers.'
        exit 0
    }
}

[Console]::Out.Write('{}')
