# Capture the raw bytes/absence of an explicit candidate change list; -Verify never updates the seal.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Root,
    [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Changes,
    [switch]$Verify,
    [AllowEmptyCollection()][object[]]$CurrentChanges
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'
$base = Get-Item -LiteralPath $Root -Force
if ($base -isnot [System.IO.DirectoryInfo] -or ($base.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
    throw "Expected a filesystem directory, not a link: $Root"
}

$comparer = if ([System.IO.Path]::DirectorySeparatorChar -eq '\') { [StringComparer]::OrdinalIgnoreCase } else { [StringComparer]::Ordinal }
$expectedKinds = [System.Collections.Generic.Dictionary[string,string]]::new($comparer)
$seal = foreach ($entry in $Changes) {
    if ($entry.path -isnot [string] -or [string]::IsNullOrWhiteSpace($entry.path) -or $entry.change -isnot [string]) {
        throw 'Each candidate change needs a relative path and change kind.'
    }
    $relative = $entry.path.Replace('\', '/')
    $parts = $relative.Split('/')
    if ($parts -contains '' -or $parts -contains '.' -or $parts -contains '..' -or $parts -contains '.git' -or $relative.Contains(':')) {
        throw "Expected a repository-relative file path: $relative"
    }
    if ($expectedKinds.ContainsKey($relative) -or $entry.change -cnotin @('added', 'modified', 'deleted')) {
        throw "Duplicate path or invalid change kind in seal: $relative"
    }
    $expectedKinds.Add($relative, $entry.change)

    $path = $base.FullName
    $item = $base
    foreach ($part in $parts) {
        if (-not $item.PSIsContainer) { throw "Non-directory ancestor in seal: $relative" }
        $path = Join-Path -Path $path -ChildPath $part
        try {
            $item = Get-Item -LiteralPath $path -Force
        }
        catch [System.Management.Automation.ItemNotFoundException] {
            $item = $null
            break
        }
        if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
            throw "Cannot seal a path through a link: $relative"
        }
    }

    $digest = $null
    if ($entry.change -ceq 'deleted') {
        if ($null -ne $item) { throw "Expected deletion is present: $relative" }
    }
    else {
        if ($item -isnot [System.IO.FileInfo]) { throw "Expected regular file is absent: $relative" }
        $digest = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
    }
    if ($Verify) {
        $expected = $entry.sha256
        if ($null -eq $digest) {
            if ($null -ne $expected) { throw "Expected a deletion tombstone: $relative" }
        }
        elseif ($expected -isnot [string] -or -not [string]::Equals($expected, $digest, [StringComparison]::OrdinalIgnoreCase)) {
            throw "Candidate content differs from the audited seal: $relative"
        }
    }
    [pscustomobject]@{ path = $relative; change = $entry.change; sha256 = $digest }
}
# A live candidate supplies an independently enumerated diff; a private staging area contains only selected files.
if ($PSBoundParameters.ContainsKey('CurrentChanges')) {
    if (-not $Verify) { throw '-CurrentChanges requires -Verify.' }
    foreach ($entry in $CurrentChanges) {
        $relative = $entry.path.Replace('\', '/')
        if (-not $expectedKinds.ContainsKey($relative) -or $expectedKinds[$relative] -cne $entry.change) {
            throw "Unexpected path or change kind in current candidate: $relative"
        }
        $null = $expectedKinds.Remove($relative)
    }
    if ($expectedKinds.Count) { throw "Current inventory omits sealed paths: $($expectedKinds.Keys -join ', ')" }
}
if (-not $Verify) { $seal }
