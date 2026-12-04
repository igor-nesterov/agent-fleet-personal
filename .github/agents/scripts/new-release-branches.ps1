[CmdletBinding()]
param(
	# Release environment names from the repository's release configuration.
	[Parameter(Mandatory = $true)]
	[ValidateNotNullOrEmpty()]
	[string[]]$Environments,

	# Commit-ish all release branches are created from. Defaults to the remote trunk tip.
	[string]$FromCommit,

	# Release date used in the branch names. Defaults to today (local time).
	[datetime]$ReleaseDate = (Get-Date),

	[string]$Remote = "origin",

	# Create the branches locally only.
	[switch]$NoPush,

	# Print the resolved plan without touching the repository.
	[switch]$WhatIfOnly
)

$ErrorActionPreference = "Stop"

function Invoke-Git {
	param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Arguments)

	$output = & git @Arguments 2>&1
	if ($LASTEXITCODE -ne 0) {
		throw "git $($Arguments -join ' ') failed: $output"
	}
	return ($output | Out-String).Trim()
}

function Get-ReleaseBranchName {
	param(
		[Parameter(Mandatory = $true)][string]$Environment,
		[Parameter(Mandatory = $true)][datetime]$Date
	)

	# release/<env-name>-dd-month-yyyy, e.g. release/test-07-january-2026
	$day = $Date.ToString("dd", [System.Globalization.CultureInfo]::InvariantCulture)
	$month = $Date.ToString("MMMM", [System.Globalization.CultureInfo]::InvariantCulture).ToLowerInvariant()
	$year = $Date.ToString("yyyy", [System.Globalization.CultureInfo]::InvariantCulture)

	return "release/$Environment-$day-$month-$year"
}

function Get-TrunkBranch {
	param([string]$Remote)

	$head = & git symbolic-ref --short "refs/remotes/$Remote/HEAD" 2>$null
	if ($LASTEXITCODE -eq 0 -and $head) {
		return ($head -replace "^$Remote/", "").Trim()
	}

	foreach ($candidate in @("develop", "main", "master")) {
		& git show-ref --verify --quiet "refs/remotes/$Remote/$candidate" 2>$null
		if ($LASTEXITCODE -eq 0) {
			return $candidate
		}
	}

	throw "Unable to detect the trunk branch on remote '$Remote'. Pass -FromCommit explicitly."
}

$branches = @(
	foreach ($environment in $Environments) {
		if ($environment -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$') {
			throw "Invalid release environment name '$environment'."
		}
		$branch = Get-ReleaseBranchName -Environment $environment -Date $ReleaseDate
		Invoke-Git check-ref-format --branch $branch | Out-Null
		$branch
	}
)
if (@($branches | Sort-Object -Unique).Count -ne $branches.Count) {
	throw "Release environment names must be distinct."
}

Invoke-Git rev-parse --git-dir | Out-Null

Write-Host "Fetching from '$Remote'..."
Invoke-Git fetch $Remote --prune | Out-Null

if (-not $FromCommit) {
	$trunk = Get-TrunkBranch -Remote $Remote
	$FromCommit = "$Remote/$trunk"
	Write-Host "No -FromCommit given; using trunk '$FromCommit'."
}

# Resolve once so every branch is guaranteed to point at the identical commit.
$sha = Invoke-Git rev-parse --verify "$FromCommit^{commit}"

Write-Host ""
Write-Host "Base commit : $sha"
Write-Host "Release date: $($ReleaseDate.ToString('yyyy-MM-dd'))"
Write-Host "Branches    :"
$branches | ForEach-Object { Write-Host "  $_" }
Write-Host ""

if ($WhatIfOnly) {
	Write-Host "-WhatIfOnly specified; no branches created."
	return
}

# Validate before mutating anything so the operation is all-or-nothing.
foreach ($branch in $branches) {
	& git show-ref --verify --quiet "refs/heads/$branch" 2>$null
	if ($LASTEXITCODE -eq 0) {
		$existing = Invoke-Git rev-parse "refs/heads/$branch"
		if ($existing -ne $sha) {
			throw "Local branch '$branch' already exists at $existing (expected $sha)."
		}
	}

	& git show-ref --verify --quiet "refs/remotes/$Remote/$branch" 2>$null
	if ($LASTEXITCODE -eq 0) {
		$existingRemote = Invoke-Git rev-parse "refs/remotes/$Remote/$branch"
		if ($existingRemote -ne $sha) {
			throw "Remote branch '$Remote/$branch' already exists at $existingRemote (expected $sha)."
		}
	}
}

foreach ($branch in $branches) {
	# branch -f is safe here: the pre-flight check proved any existing ref already equals $sha.
	Invoke-Git branch -f $branch $sha | Out-Null
	Write-Host "Created $branch -> $sha"
}

if ($NoPush) {
	Write-Host ""
	Write-Host "-NoPush specified; branches were not pushed."
	return
}

Write-Host ""
Write-Host "Pushing to '$Remote'..."
$refspecs = $branches | ForEach-Object { "refs/heads/${_}:refs/heads/${_}" }
Invoke-Git push $Remote @refspecs | Out-Null

$branches | ForEach-Object { Write-Host "Pushed $_" }
