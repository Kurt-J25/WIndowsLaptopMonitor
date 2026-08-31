# -------------------------
# Load Telegram configuration
# -------------------------

$envFile = Join-Path $PSScriptRoot ".env"

if (Test-Path $envFile) {
    Get-Content $envFile | ForEach-Object {
        if ($_ -match '^\s*([^#][^=]*)=(.*)$') {
            $name = $matches[1].Trim()
            $value = $matches[2].Trim()

            Set-Variable -Name $name -Value $value -Scope Script
        }
    }
}
else {
    Write-Host "Warning: .env file not found."
}

Write-Host ""
Write-Host "Checking .env variables..."

if ([string]::IsNullOrWhiteSpace($TELEGRAM_BOT_TOKEN)) {
    Write-Host "BOT TOKEN: NOT LOADED"
}
else {
    Write-Host "BOT TOKEN: LOADED"
}

if ([string]::IsNullOrWhiteSpace($TELEGRAM_CHAT_ID)) {
    Write-Host "CHAT ID: NOT LOADED"
}
else {
    Write-Host "CHAT ID: LOADED"
}

# -------------------------
# Telegram test function
# -------------------------

function Send-TelegramMessage {
    param (
        [string]$Message
    )

    if ([string]::IsNullOrWhiteSpace($TELEGRAM_BOT_TOKEN)) {
        Write-Host "Telegram bot token is missing."
        return
    }

    if ([string]::IsNullOrWhiteSpace($TELEGRAM_CHAT_ID)) {
        Write-Host "Telegram chat ID is missing."
        return
    }

    $telegramUrl = "https://api.telegram.org/bot$TELEGRAM_BOT_TOKEN/sendMessage"

    try {
        Invoke-RestMethod `
            -Uri $telegramUrl `
            -Method Post `
            -Body @{
                chat_id = $TELEGRAM_CHAT_ID
                text    = $Message
            }

        Write-Host "Telegram message sent."
    }
    catch {
    Write-Host "Failed to send Telegram message."
    Write-Host $_.Exception.Message
}
}

# -------------------------
# Log configuration
# -------------------------

$logBaseDir = ".\logs"

$date = Get-Date -Format "yyyy-MM-dd"
$time = Get-Date -Format "HH-mm"

$logDir = Join-Path $logBaseDir $date
$logFile = Join-Path $logDir "laptop_$time.txt"
$alertFile = Join-Path $logBaseDir "alerts.log"

New-Item -ItemType Directory -Path $logDir -Force | Out-Null

# Alert thresholds

$cpuThreshold = 80
$memoryThreshold = 80
$diskThreshold = 90
$batteryThreshold = 20

# -------------------------
# Basic information
# -------------------------

Write-Host "Windows Laptop Monitor"
Write-Host "======================"

$hostname = $env:COMPUTERNAME
$username = $env:USERNAME
$currentDate = Get-Date


# -------------------------
# CPU
# -------------------------

$cpuUsage = [math]::Round(
    (Get-Counter '\Processor(_Total)\% Processor Time').CounterSamples.CookedValue
)

Write-Host "CPU Usage: $cpuUsage%"


# -------------------------
# Memory
# -------------------------

$os = Get-CimInstance Win32_OperatingSystem

$totalMemory = $os.TotalVisibleMemorySize
$freeMemory = $os.FreePhysicalMemory

$memoryUsage = [math]::Round(
    (($totalMemory - $freeMemory) / $totalMemory) * 100
)

Write-Host "Memory Usage: $memoryUsage%"


# -------------------------
# Disk
# -------------------------

$disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'"

$totalDisk = $disk.Size
$freeDisk = $disk.FreeSpace

$diskUsage = [math]::Round(
    (($totalDisk - $freeDisk) / $totalDisk) * 100
)

Write-Host "Disk Usage: $diskUsage%"

# Battery

$battery = Get-CimInstance Win32_Battery

if ($null -eq $battery) {
    $batteryPercentage = "N/A"
    $batteryStatus = "N/A"
}
else {
    $batteryPercentage = $battery.EstimatedChargeRemaining

    switch ($battery.BatteryStatus) {
        1 { $batteryStatus = "Discharging" }
        2 { $batteryStatus = "Charging" }
        3 { $batteryStatus = "Fully Charged" }
        4 { $batteryStatus = "Low" }
        5 { $batteryStatus = "Critical" }
        default { $batteryStatus = "Unknown" }
    }
}

Write-Host "Battery: $batteryPercentage%"
Write-Host "Battery Status: $batteryStatus"

# Warning list

$warnings = @()

# Check CPU

if ($cpuUsage -gt $cpuThreshold) {
    $warnings += "CPU usage is high: $cpuUsage%"
}

# Check Memory

if ($memoryUsage -gt $memoryThreshold) {
    $warnings += "Memory usage is high: $memoryUsage%"
}

# Check Disk

if ($diskUsage -gt $diskThreshold) {
    $warnings += "Disk usage is high: $diskUsage%"
}

# Check Battery

if ($batteryPercentage -ne "N/A") {
    if ([int]$batteryPercentage -lt $batteryThreshold) {
        $warnings += "Battery is low: $batteryPercentage%"
    }
}

# Display status and save alerts

if ($warnings.Count -eq 0) {
    Write-Host "Status: OK"
}
else {
    Write-Host "Status: WARNING"

    foreach ($warning in $warnings) {
        Write-Host "WARNING: $warning"

        $alertLine = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | $hostname | $warning"

        Add-Content -Path $alertFile -Value $alertLine
    }
}

# -------------------------
# Create report
# -------------------------

$report = @"
=== Windows Laptop Report ===

Date: $($currentDate.ToString("yyyy-MM-dd HH:mm:ss"))
Hostname: $hostname
Username: $username

CPU Usage: $cpuUsage%
Memory Usage: $memoryUsage%
Disk Usage: $diskUsage%

=== End of Report ===
"@


# -------------------------
# Save report
# -------------------------

$report | Set-Content -Path $logFile

Write-Host ""
Write-Host "Log saved to:"
Write-Host $logFile

# -------------------------
# Clean old logs
# -------------------------

$logRetentionDays = 5

Get-ChildItem -Path $logBaseDir -Directory |
    Where-Object {
        $_.LastWriteTime -lt (Get-Date).AddDays(-$logRetentionDays)
    } |
    Remove-Item -Recurse -Force

# -------------------------
# Send report to Telegram
# -------------------------

Send-TelegramMessage $report
