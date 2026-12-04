#Requires -Version 5.1
# Offline regression fixtures for the department's read-only evidence scripts.

$ErrorActionPreference = 'Stop'
$sealScript = Join-Path $PSScriptRoot '..\scripts\Get-CandidateSeal.ps1'
$caseScript = Join-Path $PSScriptRoot '..\scripts\Test-CaseEvidence.ps1'

function Assert {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw $Message }
}

function Get-FixtureSnapshot {
    param([string]$Root)
    $entries = Get-ChildItem -LiteralPath $Root -Force | Sort-Object Name | ForEach-Object {
        '{0}:{1}:{2}' -f $_.Name, $_.LastWriteTimeUtc.Ticks, (Get-FileHash -LiteralPath $_.FullName).Hash
    }
    return ($entries -join "`n")
}

function Invoke-FixtureReplay {
    param([string]$Root, [string]$Destination, [object[]]$Seal)

    # Test-local caller: distinguish verification rejection from a copy/delete error.
    try {
        & $sealScript -Root $Root -Changes $Seal -Verify | Out-Null
    }
    catch {
        return $_
    }
    foreach ($record in $Seal) {
        $target = Join-Path $Destination $record.path
        if ($record.change -ceq 'deleted') {
            Remove-Item -LiteralPath $target
        }
        else {
            Copy-Item -LiteralPath (Join-Path $Root $record.path) -Destination $target
        }
    }
}

function Assert-BlockedReplay {
    param([string]$Scenario, [string]$Root, [string]$Destination, [object[]]$Seal)
    $before = Get-FixtureSnapshot $Destination
    $rejection = Invoke-FixtureReplay $Root $Destination $Seal
    Assert ((Get-FixtureSnapshot $Destination) -ceq $before) "Replay changed destination despite $Scenario"
    Assert ($null -ne $rejection) "Verify did not throw for $Scenario"
}

function New-CaseResult {
    param([hashtable]$Case, [string]$Outcome)
    $result = $Case.Clone()
    $result.outcome = $Outcome
    return $result
}

function Assert-Decision {
    param([string]$Scenario, [object[]]$Required, [object[]]$Results, [string]$Expected, [switch]$Exact)
    $reports = @(& $caseScript -Required $Required -Results $Results -Exact:$Exact)
    Assert ($reports.Count -eq 1) "${Scenario}: expected one decision object, got $($reports.Count)"
    $actual = $reports[0].decision
    Assert ($Expected -ceq $actual) "${Scenario}: expected '$Expected', got '$actual'"
}

Assert (Test-Path -LiteralPath $sealScript -PathType Leaf) "Missing evidence script: $sealScript"
Assert (Test-Path -LiteralPath $caseScript -PathType Leaf) "Missing evidence script: $caseScript"

$fixture = Join-Path ([IO.Path]::GetTempPath()) "department-evidence-$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Path $fixture | Out-Null
try {
    $candidate = Join-Path $fixture 'candidate'
    $stage = Join-Path $fixture 'stage'
    $destination = Join-Path $fixture 'destination'
    New-Item -ItemType Directory -Path @($candidate, $stage, $destination) | Out-Null

    $binary = Join-Path $candidate 'payload.bin'
    $updated = Join-Path $candidate 'updated.txt'
    $deleted = Join-Path $candidate 'obsolete.txt'
    $payload = [byte[]]@(0x00, 0xFF, 0x0D, 0x0A, 0x80)
    [IO.File]::WriteAllBytes($binary, $payload)
    [IO.File]::WriteAllText($updated, 'audited replacement')
    [IO.File]::WriteAllText((Join-Path $destination 'updated.txt'), 'original')
    [IO.File]::WriteAllText((Join-Path $destination 'obsolete.txt'), 'delete only after verification')

    $changes = @(
        @{ path = 'updated.txt'; change = 'modified' }
        @{ path = 'payload.bin'; change = 'added' }
        @{ path = 'obsolete.txt'; change = 'deleted' }
    )
    $expectedHashes = @{
        'updated.txt' = (Get-FileHash -LiteralPath $updated).Hash
        'payload.bin' = (Get-FileHash -LiteralPath $binary).Hash
        'obsolete.txt' = $null
    }
    $seal = @(& $sealScript -Root $candidate -Changes $changes)
    Assert ($seal.Count -eq $changes.Count) 'Seal must return one record per change'
    foreach ($change in $changes) {
        $records = @($seal | Where-Object { $_.path -ceq $change.path })
        Assert ($records.Count -eq 1) "Missing or duplicate seal record for $($change.path)"
        $record = [pscustomobject]($records[0])
        Assert ($change.change -ceq $record.change) "Wrong change in seal for $($change.path)"
        $hash = $record.PSObject.Properties['sha256']
        Assert ($null -ne $hash -and $expectedHashes[$change.path] -ieq $hash.Value) "Wrong seal hash for $($change.path)"
    }
    & $sealScript -Root $candidate -Changes $seal -Verify -CurrentChanges $changes

    $extra = Join-Path $candidate 'late-source.txt'
    [IO.File]::WriteAllText($extra, 'not in the audit')
    $drift = $null
    try {
        & $sealScript -Root $candidate -Changes $seal -Verify -CurrentChanges ($changes + @{ path = 'late-source.txt'; change = 'added' })
    }
    catch { $drift = $_.Exception.Message }
    Assert ($drift -like '*late-source.txt*') 'A new source path outside the seal must invalidate the live candidate'
    Remove-Item -LiteralPath $extra

    # Drift after audit: same byte count and timestamp, then missing and recreated paths.
    $auditedTime = [IO.File]::GetLastWriteTimeUtc($binary)
    [IO.File]::WriteAllBytes($binary, [byte[]]@(0x00, 0xFF, 0x0D, 0x0A, 0x81))
    [IO.File]::SetLastWriteTimeUtc($binary, $auditedTime)
    Assert-BlockedReplay 'same-length binary drift' $candidate $destination $seal
    Remove-Item -LiteralPath $binary
    Assert-BlockedReplay 'missing sealed addition' $candidate $destination $seal
    [IO.File]::WriteAllBytes($binary, $payload)
    [IO.File]::WriteAllText($deleted, 'recreated after audit')
    Assert-BlockedReplay 'recreated deletion' $candidate $destination $seal
    Remove-Item -LiteralPath $deleted
    Assert-BlockedReplay 'invalid digest type' $candidate $destination @(@{ path = 'payload.bin'; change = 'added'; sha256 = $true })

    # Positive control: an independent stage matching the audited bytes can be replayed.
    Copy-Item -LiteralPath @($binary, $updated) -Destination $stage
    $rejection = Invoke-FixtureReplay $stage $destination $seal
    Assert ($null -eq $rejection) "Unchanged stage was rejected: $rejection"
    foreach ($change in $changes) {
        $target = Join-Path $destination $change.path
        if ($change.change -ceq 'deleted') {
            Assert (-not (Test-Path -LiteralPath $target)) "Verified replay did not delete $($change.path)"
        }
        else {
            $actualHash = (Get-FileHash -LiteralPath $target).Hash
            Assert ($actualHash -ceq $expectedHashes[$change.path]) "Verified replay changed bytes for $($change.path)"
        }
    }
}
finally {
    Remove-Item -LiteralPath $fixture -Recurse -Force
}

$net8 = @{ project = 'tests/App.Tests.csproj'; tfm = 'net8.0'; name = 'Tests.Parses(1)' }
$otherCase = $net8.Clone()
$otherCase.name = 'Tests.Unrelated'
$pass8 = New-CaseResult $net8 'passed'
$otherPass = New-CaseResult $otherCase 'passed'
$otherSkip = New-CaseResult $otherCase 'skipped'

foreach ($outcome in @('skipped', 'not_run')) {
    $unexecuted = New-CaseResult $net8 $outcome
    Assert-Decision "Required case $outcome despite unrelated pass" @($net8) @($otherPass, $unexecuted) 'audit_incomplete'
}
Assert-Decision 'Required case missing despite unrelated pass' @($net8) @($otherPass) 'audit_incomplete'
Assert-Decision 'Required passes despite unrelated skip' @($net8) @($otherSkip, $pass8) 'passed'
Assert-Decision 'Required assertion failed' @($net8) @($otherPass, (New-CaseResult $net8 'failed')) 'failed'
Assert-Decision 'Exact match rejects extra passing case' @($net8) @($pass8, $otherPass) 'audit_incomplete' -Exact
$mixed = & $caseScript -Required @($net8) -Results @((New-CaseResult $net8 'skipped'), (New-CaseResult $otherCase 'failed'))
Assert ($mixed.decision -eq 'audit_incomplete' -and $mixed.failing_cases.Count -eq 1 -and $mixed.failing_cases[0].name -ceq $otherCase.name) 'Retain executed failures without treating a skip as a defect'

$net9 = $net8.Clone()
$net9.tfm = 'net9.0'
$pass9 = New-CaseResult $net9 'passed'
$multiTarget = @($net8, $net9)
Assert-Decision 'Both TFMs pass' $multiTarget @($pass9, $pass8) 'passed' -Exact
Assert-Decision 'Integrated run dropped net9.0' $multiTarget @($pass8) 'audit_incomplete' -Exact
Assert-Decision 'Duplicate net8.0 cannot replace net9.0' $multiTarget @($pass8, $pass8.Clone()) 'audit_incomplete' -Exact

$sameAssembly = $net8.Clone()
$sameAssembly.project = 'other/App.Tests.csproj'
$bothProjects = @($net8, $sameAssembly)
Assert-Decision 'Same assembly basename in two projects' $bothProjects @($pass8, (New-CaseResult $sameAssembly 'passed')) 'passed' -Exact
Assert-Decision 'Same assembly basename cannot hide missing project' $bothProjects @($pass8) 'audit_incomplete' -Exact

foreach ($field in @('project', 'tfm', 'name')) {
    $variant = $net8.Clone()
    $variant[$field] = $net8[$field].ToUpperInvariant()
    Assert-Decision "Case-sensitive $field identity" @($net8) @((New-CaseResult $variant 'passed')) 'audit_incomplete'
}

Write-Host 'PASS: Department evidence fixtures'
