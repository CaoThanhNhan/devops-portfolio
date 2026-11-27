<#
  Install windows_exporter as a Windows service and open its port to the monitoring server only.
  Run in an elevated PowerShell. For an offline server, copy the MSI next to this script first.

  .\Install-WindowsExporter.ps1 -PrometheusIp 10.0.0.10
#>
param(
  [Parameter(Mandatory = $true)][string]$PrometheusIp,
  [string]$Version = "0.30.4",
  [int]$Port = 9182,
  [string]$Collectors = "cpu,logical_disk,memory,net,os,service,system,time"
)

$ErrorActionPreference = "Stop"
$msi = "windows_exporter-$Version-amd64.msi"
$local = Join-Path $PSScriptRoot $msi

if (-not (Test-Path $local)) {
  $url = "https://github.com/prometheus-community/windows_exporter/releases/download/v$Version/$msi"
  Write-Host "Downloading $url"
  Invoke-WebRequest -Uri $url -OutFile $local
}

$arguments = @("/i", "`"$local`"", "ENABLED_COLLECTORS=$Collectors", "LISTEN_PORT=$Port", "/qn", "/norestart")
$p = Start-Process msiexec.exe -ArgumentList $arguments -Wait -PassThru
if ($p.ExitCode -ne 0) { throw "msiexec failed with exit code $($p.ExitCode)" }

$rule = "windows_exporter ($Port) from Prometheus"
if (-not (Get-NetFirewallRule -DisplayName $rule -ErrorAction SilentlyContinue)) {
  New-NetFirewallRule -DisplayName $rule -Direction Inbound -Protocol TCP -LocalPort $Port -RemoteAddress $PrometheusIp -Action Allow | Out-Null
}

Start-Sleep -Seconds 2
$svc = Get-Service windows_exporter
$ok = (Invoke-WebRequest -UseBasicParsing "http://localhost:$Port/metrics").StatusCode -eq 200
Write-Host "Service: $($svc.Status). Metrics endpoint ok: $ok"
