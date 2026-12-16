#!/usr/bin/env pwsh
#Requires -Version 7.0

$ErrorActionPreference = "Stop"
$support = Join-Path $PSScriptRoot "../pr-attention-pulse"
$queue = Join-Path $PSScriptRoot "../../skills/pr-attention-queue"
$queueScript = Join-Path $queue "scripts/Get-PRAttentionQueue.ps1"
$template = (Get-Content (Join-Path $queue "tests/fixtures/discussion-pull-requests.json") -Raw |
    ConvertFrom-Json -Depth 100) | Where-Object number -eq 124 | ConvertTo-Json -Depth 30 -Compress
$areas = [ordered]@{ blazor = "area-blazor"; signalr = "area-signalr"; kestrel = "feature-kestrel" }
$attempt = "2026-09-03T18:00:00.0000000Z"

function Assert-True($Condition, $Message)
{
    if (-not $Condition) { throw $Message }
}

function Assert-Report($Report, $Body, $Snapshot, $Json)
{
    $output = [pscustomobject]@{
        errors = @()
        items = @([pscustomobject]@{ type = "update_issue"; issue_number = 69328; operation = "replace"; body = $Body })
    }
    Assert-PRAttentionPulseOutput -AgentOutput $output -Pulse $Report -SnapshotContext $Snapshot `
        -Json $Json -ExpectedBody $Body -ExpectedIssueNumber 69328
}

$directory = Join-Path ([IO.Path]::GetTempPath()) "pulse-quick-wins-$([guid]::NewGuid())"
New-Item -ItemType Directory -Path $directory | Out-Null
try
{
    $number = 0
    $fixtures = @(
        foreach ($area in $areas.Keys)
        {
            foreach ($size in @(8, 1, 2, 4))
            {
                $number++
                $pr = $template | ConvertFrom-Json -AsHashtable -Depth 100
                $pr.number = $number
                $pr.title = "Report $area case $number"
                $pr.url = "https://github.com/dotnet/aspnetcore/pull/$number"
                $pr.headRefName = "pulse-quick-wins-$number"
                $pr.labels = @(@{ name = $areas[$area] })
                $pr.files = @(
                    @{ path = "src/Product/File.cs"; additions = $size; deletions = 0 }
                    @{ path = "src/Product/tests/File.cs"; additions = 1; deletions = 2 }
                )
                $pr.changedFiles = $pr.files.Count
                $pr
            }
        }
    )
    $fixture = Join-Path $directory "fixture.json"
    ConvertTo-Json -InputObject $fixtures -Depth 30 | Set-Content -LiteralPath $fixture
    $areaIds = @($areas.Keys) + @("repository-wide")
    $areaPaths = @{}
    foreach ($area in $areaIds)
    {
        $raw = Join-Path $directory "$area-raw.json"
        $areaPaths[$area] = $areaPath = Join-Path $directory "$area.json"
        $scope = if ($area -ceq "repository-wide") { @{ AllRepo = $true } } else { @{ Preset = $area } }
        & $queueScript @scope -InputPath $fixture -OutputFormat Json -Now $attempt -DisablePersonalInbox |
            Set-Content -LiteralPath $raw
        & (Join-Path $support "Sanitize-PRAttentionPulse.ps1") -InputPath $raw -OutputPath $areaPath -Scope $area -AttemptTimestamp $attempt
        Assert-True (-not (Test-Path -LiteralPath $raw)) "Raw queue data survived sanitization."
    }

    $combine = @{
        BlazorInputPath = $areaPaths.blazor; SignalRInputPath = $areaPaths.signalr
        KestrelInputPath = $areaPaths.kestrel; RepositoryWideInputPath = $areaPaths["repository-wide"]
        OutputPath = Join-Path $directory "pulse-input.json"
    }
    foreach ($path in $areaPaths.Values) { Copy-Item -LiteralPath $path -Destination "$path.copy" }
    & (Join-Path $support "Combine-PRAttentionPulse.ps1") @combine
    Assert-True (@($areaPaths.Values | Where-Object { Test-Path -LiteralPath $_ }).Count -eq 0) "Intermediate area files survived combination."
    $bodyPath = Join-Path $directory "pulse-body.md"
    $contextPath = Join-Path $directory "context.json"
    & (Join-Path $support "Render-PRAttentionPulse.ps1") -InputPath $combine.OutputPath -OutputPath $bodyPath `
        -SnapshotContextPath $contextPath -Repository dotnet/aspnetcore -ServerUrl https://github.com -RunId 49544954180 -RunAttempt 1
    Import-Module -Force (Join-Path $support "PRAttentionPulseContract.psm1")
    $snapshotInput = Read-PulseSnapshotInput -InputPath $combine.OutputPath
    $snapshot = Read-PulseSnapshotContext -Path $contextPath
    $pulse = $snapshotInput.Pulse
    Assert-True ($pulse.schemaVersion -ceq "3.0.0" -and $pulse.status -ceq "complete") "Four complete areas must generate a complete v3 envelope."
    Assert-True (($pulse.areas.id -join ",") -ceq ($areaIds -join ",")) "Area order changed."
    $expected = @("2,3,4", "6,7,8", "10,11,12", "2,6,10")
    for ($index = 0; $index -lt $areaIds.Count; $index++)
    {
        $quickWins = $pulse.areas[$index].views.quickWins
        Assert-True (($quickWins.number -join ",") -ceq $expected[$index]) "Quick Wins cap or ordering changed for $($areaIds[$index])."
        foreach ($candidate in $quickWins)
        {
            Assert-True ($candidate.changedFiles -eq 2 -and $candidate.testLinesChanged -eq 3 -and
                $candidate.nonTestLinesChanged -gt 0 -and -not $candidate.PSObject.Properties["files"]) "Only sanitized size data should be published."
        }
    }

    $body = [IO.File]::ReadAllText($bodyPath)
    Assert-True ([regex]::Matches($body, "(?m)^## Quick Wins / Low-Hanging Fruit$").Count -eq 4) "The report must render all four Quick Wins sections."
    Assert-True ($body.Contains("<summary>Snapshot JSON (exact sanitized bytes)</summary>")) "The small four-area snapshot should be embedded."
    Assert-Report $pulse $body $snapshot $snapshotInput.Json

    $pulse | Add-Member -NotePropertyName "futureData" -NotePropertyValue ("x" * 64000)
    $json = $pulse | ConvertTo-Json -Depth 100 -Compress
    $checksum = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($json))).ToLowerInvariant()
    $snapshot = New-PulseSnapshotContext -Repository dotnet/aspnetcore -ServerUrl https://github.com `
        -RunId 49544954180 -RunAttempt 1 -GeneratedAt $attempt -InputSha256 $checksum
    $body = ConvertTo-PRAttentionPulseBody -Pulse $pulse -SnapshotContext $snapshot -Json $json
    Assert-True ($body.Length -le 64000 -and $body.Contains("is not embedded here") -and
        $body.Contains("pulse-publication-evidence") -and -not $body.Contains($pulse.futureData)) "Oversized JSON must fall back intact to the artifact."
    Assert-Report $pulse $body $snapshot $json

    foreach ($path in $areaPaths.Values) { Move-Item -LiteralPath "$path.copy" -Destination $path }
    $raw = Join-Path $directory "kestrel-failed.json"
    & (Join-Path $support "Sanitize-PRAttentionPulse.ps1") -InputPath $raw -OutputPath $areaPaths.kestrel `
        -Scope kestrel -AttemptTimestamp $attempt -CollectionExitCode 1
    & (Join-Path $support "Combine-PRAttentionPulse.ps1") @combine
    $partial = Get-Content -LiteralPath $combine.OutputPath -Raw | ConvertFrom-Json -Depth 100
    Assert-True ($partial.status -ceq "partial" -and $partial.areas[2].status -ceq "unavailable" -and
        -not $partial.areas[2].PSObject.Properties["views"] -and $partial.areas[3].views.quickWins.Count -eq 3) "One unavailable product area must not hide other reports or fabricate an empty view."

    Write-Output "Four-area Pulse Quick Wins tests passed."
}
finally
{
    Get-ChildItem -LiteralPath $directory -File | Remove-Item -Force
    Remove-Item -LiteralPath $directory
}
