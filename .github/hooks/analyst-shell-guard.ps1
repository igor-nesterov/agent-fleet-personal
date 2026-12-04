$ErrorActionPreference = 'Stop'

[Console]::InputEncoding = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$shellTools = @{
    'powershell'  = $true
    'bash'        = $true
    'sh'          = $true
    'cmd'         = $true
    'local_shell' = $true
}

$forbiddenRunnersPattern = '(?i)(?:^|[;\r\n|&({])\s*(?:[&.]\s*)?[''"]?(?:dotnet|msbuild|vstest(?:\.console)?|npm|npx|pnpm|yarn|cargo|pytest)(?:\.exe)?[''"]?(?=\s|$|[;\r\n|&)}])'
$forbiddenGitPattern = '(?i)(?:^|[;\r\n|&({])\s*(?:[&.]\s*)?[''"]?git(?:\.exe)?[''"]?\s+(?:(?:--no-pager|-[Cc]\s+(?:''[^'']*''|"[^"]*"|\S+))\s+)*(?:add|commit|push|pull|fetch|merge|rebase|reset|checkout|switch|restore|clean|stash|cherry-pick|revert|tag|worktree|am|apply)\b'
$mutationOpsPattern = '(?i)\b(?:WriteAllText|WriteAllBytes|WriteAllLines|AppendAllText|AppendAllLines|Set-Content|Add-Content|Out-File|New-Item|Remove-Item|Move-Item|Copy-Item|Clear-Content|CreateDirectory|writeFileSync|writeFile|appendFileSync|mkdirSync|mkdir|rm|mv|cp|tee)\b|(?:^|[^<>])>{1,2}(?![>&])'
$allowedPlanScopePattern = '(?i)(?:^|[/\\''"])(?:docs/plan|\.copilot/session-state)(?:/|$|[''"])'
$forbiddenSourceExtPattern = '(?i)\.(?:cs|csx|razor|cshtml|csproj|sln|props|targets|bicep|bicepparam|ps1|psm1|psd1)(?:[''"\s;,)]|$)'

function Write-DenyDecision {
    param([Parameter(Mandatory = $true)][string]$Reason)
    $out = @{
        permissionDecision       = 'deny'
        permissionDecisionReason = $Reason
    } | ConvertTo-Json -Compress
    [Console]::Out.Write($out)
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
if (-not $shellTools.ContainsKey($toolName.ToLowerInvariant())) {
    [Console]::Out.Write('{}')
    exit 0
}

$argsObj = if ($null -ne $hookEvent.toolArgs) { $hookEvent.toolArgs } elseif ($null -ne $hookEvent.tool_input) { $hookEvent.tool_input } else { $null }
if ($argsObj -is [string]) {
    try {
        $argsObj = $argsObj | ConvertFrom-Json
    }
    catch {
        Write-DenyDecision -Reason 'Malformed shell tool arguments.'
        exit 0
    }
}

$command = if ($null -ne $argsObj -and $null -ne $argsObj.command) { [string]$argsObj.command } else { '' }
if ([string]::IsNullOrWhiteSpace($command)) {
    [Console]::Out.Write('{}')
    exit 0
}

$codeWithoutBodies = Remove-HereStringBodies -CommandText $command

if ($codeWithoutBodies -match $forbiddenRunnersPattern) {
    Write-DenyDecision -Reason 'analyst is planning-only: build, test, and package commands are prohibited.'
    exit 0
}

if ($codeWithoutBodies -match $forbiddenGitPattern) {
    Write-DenyDecision -Reason 'analyst is planning-only: mutating git commands are prohibited.'
    exit 0
}

$normalized = $codeWithoutBodies.Replace('\', '/')
$isMutating = ($codeWithoutBodies -match $mutationOpsPattern) -or ($codeWithoutBodies -match '(?is)\b(?:node|python3?|pwsh|powershell)\b.*\b(?:fs\.|writeFile|WriteAll|open\s*\()')

if ($isMutating) {
    if ($normalized -notmatch $allowedPlanScopePattern) {
        Write-DenyDecision -Reason 'analyst shell writes are restricted to docs/plan/{plan_id}/ and .copilot/session-state/ planning artifacts.'
        exit 0
    }

    if ($normalized -match '(?:^|[/\\''"])\.\.(?:/|$|[''"])') {
        Write-DenyDecision -Reason 'analyst shell writes cannot use parent-directory (..) path traversal.'
        exit 0
    }

    if ($normalized -match $forbiddenSourceExtPattern) {
        Write-DenyDecision -Reason 'analyst cannot create or modify source, project, or deployment files.'
        exit 0
    }

    $quotedMatches = [regex]::Matches($normalized, '[''"][^''"]*/[^''"]*\.[A-Za-z0-9]+[''"]')
    foreach ($match in $quotedMatches) {
        $rawPath = $match.Value
        $inner = $rawPath.Substring(1, $rawPath.Length - 2).Trim()
        if ($inner -ne '/dev/null' -and -not $inner.StartsWith('$') -and $inner -notmatch $allowedPlanScopePattern) {
            Write-DenyDecision -Reason "analyst shell writes cannot target files outside planning directories: $inner"
            exit 0
        }
    }
}

[Console]::Out.Write('{}')
