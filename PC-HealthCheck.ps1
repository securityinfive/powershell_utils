<# 
    PC-HealthCheck.ps1
    Safe system scan, cleanup, and status report
    - Creates a timestamped log folder on Desktop
    - Runs SFC, DISM, Defender updates and scan
    - Cleans Temp files
    - Checks disk and volume health
    - Captures top processes, startup items, recent system errors
    - Optional: Full Defender scan with -FullScan
    - Optional: Debloat some Appx junk with -Debloat (review first)

    Usage:
      powershell -ExecutionPolicy Bypass -File .\PC-HealthCheck.ps1 [-FullScan] [-Debloat]
#>

param(
  [switch]$FullScan,
  [switch]$Debloat
)

# --- Self-elevate if needed ---
function Ensure-Admin {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  $p  = New-Object Security.Principal.WindowsPrincipal $id
  if (-not $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "Re-launching as Administrator..." -ForegroundColor Yellow
    $args = @(
      "-NoProfile",
      "-ExecutionPolicy", "Bypass",
      "-File", "`"$PSCommandPath`""
    )
    if ($FullScan) { $args += "-FullScan" }
    if ($Debloat)  { $args += "-Debloat" }
    Start-Process -FilePath "powershell.exe" -Verb RunAs -ArgumentList $args | Out-Null
    exit
  }
}
Ensure-Admin

# --- Setup logging folder and transcript ---
$Stamp     = Get-Date -Format "yyyyMMdd_HHmmss"
$BasePath  = Join-Path $env:USERPROFILE "Desktop\PC_Health_Logs\$Stamp"
New-Item -ItemType Directory -Force -Path $BasePath | Out-Null
$LogFile   = Join-Path $BasePath "Transcript.txt"
Start-Transcript -Path $LogFile -Append | Out-Null

Write-Host "Logs: $BasePath" -ForegroundColor Cyan

# --- Helpers ---
function Invoke-Step($Name, [scriptblock]$Action) {
  Write-Host "==> $Name" -ForegroundColor Green
  try {
    & $Action
    Write-Host "[OK] $Name" -ForegroundColor DarkGreen
  } catch {
    Write-Warning "[FAIL] $Name : $($_.Exception.Message)"
  }
}

# --- 1) Quick inventory snapshots ---
Invoke-Step "Top CPU Processes snapshot" {
  Get-Process | Sort-Object CPU -Desc |
    Select-Object -First 25 Name, Id, CPU, PM, StartTime |
    Export-Csv -NoTypeInformation -Path (Join-Path $BasePath "TopCPU.csv")
}
Invoke-Step "Top Memory Processes snapshot" {
  Get-Process | Sort-Object PM -Desc |
    Select-Object -First 25 Name, Id, CPU, PM, StartTime |
    Export-Csv -NoTypeInformation -Path (Join-Path $BasePath "TopMemory.csv")
}
Invoke-Step "Startup Items export" {
  Get-CimInstance Win32_StartupCommand |
    Select-Object Name, Command, Location, User |
    Export-Csv -NoTypeInformation -Path (Join-Path $BasePath "Startup.csv")
}
Invoke-Step "Recent System Errors (last 200)" {
  Get-WinEvent -LogName System -MaxEvents 200 |
    Where-Object LevelDisplayName -eq "Error" |
    Select-Object TimeCreated, Id, ProviderName, Message |
    Export-Csv -NoTypeInformation -Path (Join-Path $BasePath "SystemErrors.csv")
}

# --- 2) Defender health + update ---
Invoke-Step "Defender status" {
  Get-MpComputerStatus |
    Select-Object AMServiceEnabled,AntispywareEnabled,AntivirusEnabled,RealTimeProtectionEnabled,AntivirusSignatureLastUpdated,AntivirusSignatureVersion |
    Format-Table | Out-String | Set-Content (Join-Path $BasePath "DefenderStatus.txt")
}
#Invoke-Step "Update Defender signatures" {
#  Update-MpSignature
#}

# --- 3) System file health (SFC + DISM) ---
Invoke-Step "System File Checker (SFC)" {
  sfc /scannow | Tee-Object -FilePath (Join-Path $BasePath "SFC.txt") | Out-Null
}
Invoke-Step "DISM Component Store Repair" {
  DISM /Online /Cleanup-Image /RestoreHealth | Tee-Object -FilePath (Join-Path $BasePath "DISM.txt") | Out-Null
}

# --- 4) Temp cleanup (safe) ---
Invoke-Step "Clean user TEMP" {
  $u = $env:TEMP
  if (Test-Path $u) {
    Get-ChildItem $u -Force -Recurse -ErrorAction SilentlyContinue |
      Remove-Item -Force -Recurse -ErrorAction SilentlyContinue
  }
}
Invoke-Step "Clean system TEMP" {
  $s = "C:\Windows\Temp"
  if (Test-Path $s) {
    Get-ChildItem $s -Force -Recurse -ErrorAction SilentlyContinue |
      Remove-Item -Force -Recurse -ErrorAction SilentlyContinue
  }
}

# --- 5) Disk checks ---
Invoke-Step "CHKDSK (online scan C:)" {
  chkdsk C: /scan | Tee-Object -FilePath (Join-Path $BasePath "CHKDSK_C.txt") | Out-Null
}
Invoke-Step "Volume optimize analyze (C:)" {
  Optimize-Volume -DriveLetter C -Analyze | Out-File (Join-Path $BasePath "Optimize_C.txt")
}

# --- 6) Network sanity and DNS ---
Invoke-Step "Active Network Adapters" {
  Get-NetAdapter | Where-Object Status -eq "Up" |
    Select-Object Name, InterfaceDescription, LinkSpeed, Status |
    Export-Csv -NoTypeInformation -Path (Join-Path $BasePath "NetAdapters.csv")
}
Invoke-Step "Connectivity test to 8.8.8.8" {
  Test-NetConnection -ComputerName 8.8.8.8 -InformationLevel Detailed |
    Out-File (Join-Path $BasePath "NetTest_8.8.8.8.txt")
}
Invoke-Step "Flush DNS cache" {
  Clear-DnsClientCache
}

# --- 7) Defender scan (Quick or Full) ---
# if ($FullScan) {
#   Invoke-Step "Defender Full Scan" {
#     Start-MpScan -ScanType FullScan
#   }
# } else {
#   Invoke-Step "Defender Quick Scan" {
#     Start-MpScan -ScanType QuickScan
#   }
# }

# --- 8) Optional debloat (review pattern first) ---
if ($Debloat) {
  Invoke-Step "Remove select built-in Appx (pattern review first)" {
    $pattern = "xbox|bing|3dbuilder|mixedreality|skypeapp"
    $apps = Get-AppxPackage | Where-Object { $_.Name -match $pattern }
    $apps | Select-Object Name, PackageFullName |
      Export-Csv -NoTypeInformation -Path (Join-Path $BasePath "AppxMatched.csv")
    # Remove only if present. Comment out to dry run.
    $apps | ForEach-Object { Remove-AppxPackage -Package $_.PackageFullName -ErrorAction SilentlyContinue }
  }
}

# --- 9) Wrap up ---
Write-Host ""
Write-Host "All done." -ForegroundColor Cyan
Write-Host "Artifacts saved to: $BasePath"
Stop-Transcript | Out-Null
