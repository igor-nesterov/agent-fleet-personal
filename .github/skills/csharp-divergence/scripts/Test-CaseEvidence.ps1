# Compare runner observations with an independently supplied list. Use -Exact on frozen acceptance cases only.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Required,
    [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Results,
    [switch]$Exact
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'

function Get-CaseKey($case) {
    foreach ($field in 'project', 'tfm', 'name') {
        if ($case.$field -isnot [string] -or [string]::IsNullOrWhiteSpace($case.$field)) {
            throw "Test evidence lacks a string '$field'."
        }
    }
    $project = $case.project.Replace('\', '/')
    if ($project -match '(^/|:|(^|/)\.\.?(/|$)|//)') {
        throw "Expected a repository-relative test project: $project"
    }
    # Tuple encoding keeps punctuation in parameterized and user-defined test names unambiguous.
    ConvertTo-Json -InputObject @($project, $case.tfm, $case.name) -Compress
}

$expected = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$observed = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$gaps = [System.Collections.Generic.List[string]]::new()
foreach ($case in $Required) {
    $key = Get-CaseKey $case
    if (-not $expected.Add($key) -and $Exact) { $gaps.Add("Ambiguous expected case: $key") }
}

$failures = [System.Collections.Generic.List[object]]::new()
$executed = 0
foreach ($case in $Results) {
    $key = Get-CaseKey $case
    if ($case.outcome -isnot [string]) { throw "Expected one runner outcome for $key" }
    $mandatory = $expected.Contains($key)
    if (-not $observed.Add($key) -and ($mandatory -or $Exact)) { $gaps.Add("Ambiguous duplicate: $key") }
    if ($Exact -and -not $mandatory) { $gaps.Add("Unexpected: $key") }
    switch ($case.outcome) {
        'passed'  { $executed++ }
        'failed'  { $executed++; $failures.Add($case) }
        'skipped' { if ($mandatory) { $gaps.Add("Skipped: $key") } }
        'not_run' { if ($mandatory) { $gaps.Add("Not run: $key") } }
        default   { throw "Unsupported outcome '$($case.outcome)' for $key" }
    }
}
foreach ($key in $expected) {
    if (-not $observed.Contains($key)) { $gaps.Add("Missing: $key") }
}
if ($executed -eq 0) { $gaps.Add('No executed cases.') }

$decision = if ($gaps.Count) { 'audit_incomplete' } elseif ($failures.Count) { 'failed' } else { 'passed' }
[pscustomobject]@{ decision = $decision; gaps = $gaps.ToArray(); failing_cases = $failures.ToArray() }
