#!/usr/bin/env pwsh
#Requires -Version 7.0

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$BlazorInputPath,

    [string]$SignalRInputPath,

    [string]$KestrelInputPath,

    [Parameter(Mandatory)]
    [string]$RepositoryWideInputPath,

    [Parameter(Mandatory)]
    [string]$OutputPath,

    [ValidateRange(8192, 262144)]
    [int]$MaxOutputBytes = 131072
)

$ErrorActionPreference = "Stop"
Import-Module -Scope Local -Force (Join-Path $PSScriptRoot "PRAttentionPulseContract.psm1")

function Read-PulseArea
{
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Id,
        [switch]$RequireQuickWins
    )

    $area = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json -Depth 100
    $complete = [string]::Equals([string]$area.status, "complete", [StringComparison]::Ordinal)
    if (-not [string]::Equals([string]$area.schemaVersion, "1.0.0", [StringComparison]::Ordinal) -or
        -not [string]::Equals([string]$area.scope, $Id, [StringComparison]::Ordinal) -or
        [string]$area.status -notin @("complete", "unavailable") -or
        $area.candidateCountsAvailable -isnot [bool] -or
        $area.candidateCountsAvailable -ne $complete -or
        -not [string]::Equals([string]$area.source.repository, "dotnet/aspnetcore", [StringComparison]::Ordinal))
    {
        throw "The '$Id' Pulse area envelope is invalid."
    }

    $result = [ordered]@{
        id = $Id
        label = (Get-PulseAreaContract -Id $Id).Label
        openByDefault = $false
        status = [string]$area.status
        attemptedAt = [string]$area.attemptedAt
        candidateCountsAvailable = [bool]$area.candidateCountsAvailable
        source = $area.source
    }
    if ($complete)
    {
        $result["views"] = $area.views
        Assert-PulseQuickWins -Views $area.views -Required:$RequireQuickWins
    }
    else
    {
        $result["errorCategory"] = [string]$area.errorCategory
    }

    $result = [pscustomobject]$result
    Assert-PulseAreaScope -Area $result
    return Resolve-PulseMergeArea -Area $result
}

$outputDirectory = Split-Path -Parent $OutputPath
if (-not [string]::IsNullOrWhiteSpace($outputDirectory))
{
    New-Item -ItemType Directory -Force $outputDirectory | Out-Null
}

$pathsByArea = [ordered]@{ blazor = $BlazorInputPath }
$hasAdditionalAreas = $SignalRInputPath -and $KestrelInputPath
if ([bool]$SignalRInputPath -ne [bool]$KestrelInputPath)
{
    throw "Supply both additional Pulse area paths, or neither for a legacy two-area envelope."
}
if ($hasAdditionalAreas)
{
    $pathsByArea["signalr"] = $SignalRInputPath
    $pathsByArea["kestrel"] = $KestrelInputPath
}
$pathsByArea["repository-wide"] = $RepositoryWideInputPath

try
{
    $areas = @(
        foreach ($id in $pathsByArea.Keys)
        {
            Read-PulseArea -Path $pathsByArea[$id] -Id $id -RequireQuickWins:$hasAdditionalAreas
        }
    )
    $completeCount = @($areas | Where-Object { $_.status -ceq "complete" }).Count
    $status = if ($completeCount -eq $areas.Count)
    {
        "complete"
    }
    elseif ($completeCount -eq 0)
    {
        "unavailable"
    }
    else
    {
        "partial"
    }

    $result = [ordered]@{
        schemaVersion = if ($hasAdditionalAreas) { "3.0.0" } else { "2.0.0" }
        status = $status
        areas = $areas
    }
    $json = $result | ConvertTo-Json -Depth 30 -Compress -EscapeHandling EscapeNonAscii
    if ([Text.Encoding]::UTF8.GetByteCount($json) -gt $MaxOutputBytes)
    {
        throw "The combined sanitized Pulse envelope exceeds the configured size limit."
    }

    [IO.File]::WriteAllText($OutputPath, $json + "`n", [Text.UTF8Encoding]::new($false))
}
finally
{
    Remove-Item -LiteralPath @($pathsByArea.Values) -Force -ErrorAction SilentlyContinue
}
