[CmdletBinding()]
param(
	# Build IDs returned when the release builds were queued.
	[Parameter(Mandatory = $true)]
	[int[]]$BuildId,

	[Parameter(Mandatory = $true)]
	[string]$Organization,

	[Parameter(Mandatory = $true)]
	[string]$Project,

	# Poll interval. Defaults to 4 minutes.
	[int]$IntervalSeconds = 240,

	# Give up after this long. 0 means wait indefinitely.
	[int]$TimeoutMinutes = 0,

	# Personal access token. Falls back to an AAD token from the Azure CLI.
	[string]$Pat = $env:AZURE_DEVOPS_EXT_PAT
)

$ErrorActionPreference = "Stop"

$AdoResourceId = "499b84ac-1321-427f-aa17-267ca6975798"
$ApiVersion = "7.1"

function Get-AuthHeader {
	param([string]$Pat)

	if ($Pat) {
		$basic = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes(":$Pat"))
		return @{ Authorization = "Basic $basic" }
	}

	$token = az account get-access-token --resource $AdoResourceId --query accessToken -o tsv 2>$null
	if ($LASTEXITCODE -ne 0 -or -not $token) {
		throw "No credentials. Set AZURE_DEVOPS_EXT_PAT / -Pat, or sign in with 'az login'."
	}

	return @{ Authorization = "Bearer $($token.Trim())" }
}

function Get-Build {
	param([hashtable]$Headers, [int]$Id)

	$uri = "https://dev.azure.com/$Organization/$Project/_apis/build/builds/$Id" +
		   "?api-version=$ApiVersion"
	return Invoke-RestMethod -Method Get -Headers $Headers -Uri $uri
}

$headers = Get-AuthHeader -Pat $Pat
$deadline = if ($TimeoutMinutes -gt 0) { (Get-Date).AddMinutes($TimeoutMinutes) } else { [datetime]::MaxValue }

# Terminal results that mean the release build did not succeed.
$FailureResults = @("failed", "canceled")

$pending = [System.Collections.Generic.HashSet[int]]::new()
$BuildId | ForEach-Object { [void]$pending.Add($_) }

$failures = @()
$succeeded = @()

Write-Host "Watching $($pending.Count) build(s) every $IntervalSeconds seconds. Ctrl+C to stop."

while ($pending.Count -gt 0) {
	if ((Get-Date) -gt $deadline) {
		Write-Warning "Timed out after $TimeoutMinutes minute(s). Still running: $($pending -join ', ')"
		break
	}

	foreach ($id in @($pending)) {
		try {
			$build = Get-Build -Headers $headers -Id $id
		}
		catch {
			Write-Warning "Build ${id}: status check failed - $($_.Exception.Message)"
			continue
		}

		$branch = ($build.sourceBranch -replace '^refs/heads/', '')
		$status = $build.status
		$result = $build.result
		$link = $build._links.web.href

		$stamp = (Get-Date).ToString("HH:mm:ss")
		Write-Host "[$stamp] $branch (build $id): status=$status result=$result"

		if ($status -ne "completed") {
			continue
		}

		[void]$pending.Remove($id)

		if ($result -eq "succeeded") {
			$succeeded += [pscustomobject]@{ BuildId = $id; Branch = $branch; Result = $result; Url = $link }
			Write-Host "SUCCEEDED: $branch (build $id)" -ForegroundColor Green
			continue
		}

		$failures += [pscustomobject]@{ BuildId = $id; Branch = $branch; Result = $result; Url = $link }

		# Surface the failure immediately rather than waiting for the other builds.
		Write-Host ""
		Write-Host "BUILD FAILED" -ForegroundColor Red
		Write-Host "  Branch : $branch" -ForegroundColor Red
		Write-Host "  Build  : $id" -ForegroundColor Red
		Write-Host "  Result : $result" -ForegroundColor Red
		Write-Host "  Link   : $link" -ForegroundColor Red
		Write-Host ""
	}

	if ($pending.Count -eq 0) {
		break
	}

	Start-Sleep -Seconds $IntervalSeconds
}

Write-Host ""
Write-Host "=== Summary ==="
$succeeded | ForEach-Object { Write-Host "succeeded: $($_.Branch) (build $($_.BuildId))" }
$failures  | ForEach-Object { Write-Host "$($_.Result): $($_.Branch) (build $($_.BuildId)) $($_.Url)" }
$pending   | ForEach-Object { Write-Host "still running: build $_" }

if ($failures.Count -gt 0) {
	throw "$($failures.Count) release build(s) did not succeed: $(($failures.Branch) -join ', ')"
}

if ($pending.Count -gt 0) {
	throw "Timed out with $($pending.Count) build(s) still running."
}

Write-Host "All release builds succeeded."
