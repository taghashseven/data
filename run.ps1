# version 2
# Windows Inventory Report Script

# =====================================================================
# COMPUTER INVENTORY REPORT
# =====================================================================

# Hostname
$Hostname = $env:COMPUTERNAME

# Users that have logged onto the machine
try {
    $UserList = Get-CimInstance Win32_UserProfile |
        Where-Object {
            $_.LocalPath -like "C:\Users\*" -and
            $_.LocalPath -notmatch "\\(Public|Default|Default User|defaultuser0|Administrator)$"
        } |
        ForEach-Object {
            Split-Path $_.LocalPath -Leaf
        } |
        Sort-Object -Unique

    $UserList = $UserList -join "; "
}
catch {
    $UserList = "N/A"
}

# IPv4 Addresses
$IPs = (
    Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object {
        $_.IPAddress -notlike "169.254*" -and
        $_.IPAddress -ne "127.0.0.1"
    } |
    Select-Object -ExpandProperty IPAddress
) -join "; "

# MAC Addresses
$MACs = (
    Get-NetAdapter -ErrorAction SilentlyContinue |
    Where-Object {$_.MacAddress} |
    ForEach-Object {
        "$($_.Name): $($_.MacAddress)"
    }
) -join "; "

# CPU
$CPU = (Get-CimInstance Win32_Processor | Select-Object -First 1).Name

# RAM
$RAM = [math]::Round(
    (Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB,
    0
)

# Disk Information
$DiskInfo = Get-CimInstance Win32_DiskDrive

$DiskDescription = (
    $DiskInfo |
    ForEach-Object {
        "$([math]::Round($_.Size/1GB,0))GB $($_.Model)"
    }
) -join "; "

# Description Line
$Description = "$CPU | ${RAM}GB RAM | $DiskDescription"

# Computer Serial Number
$SerialNumber = (Get-CimInstance Win32_BIOS).SerialNumber

# Manufacturer / Model
$System = Get-CimInstance Win32_ComputerSystem
$Manufacturer = $System.Manufacturer
$Model = $System.Model

# BitLocker
$BitLockerStatus = "Not Available"
$RecoveryKey = ""

try {
    $BLVolumes = Get-BitLockerVolume -ErrorAction Stop

    $BitLockerStatus = (
        $BLVolumes |
        ForEach-Object {
            "$($_.MountPoint): $($_.ProtectionStatus)"
        }
    ) -join "; "

    $RecoveryKeys = @()

    foreach ($Volume in $BLVolumes) {
        foreach ($Protector in $Volume.KeyProtector) {

            if ($Protector.KeyProtectorType -eq "RecoveryPassword") {
                $RecoveryKeys += $Protector.RecoveryPassword
            }
        }
    }

    $RecoveryKey = $RecoveryKeys -join "; "
}
catch {
    $BitLockerStatus = "Not Available"
}

# Sophos
$SophosVersion = "Not Installed"

try {
    $Sophos = Get-ItemProperty `
        HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*, `
        HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\* `
        -ErrorAction SilentlyContinue |
        Where-Object {$_.DisplayName -match "Sophos"} |
        Select-Object -First 1

    if ($Sophos) {
        $SophosVersion = $Sophos.DisplayVersion
    }
}
catch {}

# =====================================================================
# MONITOR INFORMATION
# =====================================================================

$MonitorObjects = @()

try {

    $Monitors = Get-CimInstance `
        -Namespace root\wmi `
        -ClassName WmiMonitorID `
        -ErrorAction SilentlyContinue

    foreach ($Monitor in $Monitors) {

        $Brand = (
            $Monitor.ManufacturerName |
            ForEach-Object {[char]$_}
        ) -join ''

        $MonitorModel = (
            $Monitor.UserFriendlyName |
            ForEach-Object {[char]$_}
        ) -join ''

        $MonitorSerial = (
            $Monitor.SerialNumberID |
            ForEach-Object {[char]$_}
        ) -join ''

        $Brand = $Brand.Trim([char]0)
        $MonitorModel = $MonitorModel.Trim([char]0)
        $MonitorSerial = $MonitorSerial.Trim([char]0)

        $MonitorObjects += [PSCustomObject]@{
            Brand  = $Brand
            Model  = $MonitorModel
            Serial = $MonitorSerial
        }
    }
}
catch {}

$MonitorCsv = (
    $MonitorObjects |
    ForEach-Object {
        "$($_.Brand) $($_.Model) ($($_.Serial))"
    }
) -join "; "

# =====================================================================
# NICE REPORT
# =====================================================================

Clear-Host

Write-Host ""
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host " COMPUTER INVENTORY REPORT" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host ""

Write-Host "Hostname          : $Hostname"
Write-Host "Users             : $UserList"
Write-Host "Manufacturer      : $Manufacturer"
Write-Host "Model             : $Model"
Write-Host "IP Address(es)    : $IPs"
Write-Host "MAC Address(es)   : $MACs"
Write-Host "Description       : $Description"
Write-Host "Computer Serial   : $SerialNumber"
Write-Host "BitLocker Status  : $BitLockerStatus"
Write-Host "Recovery Key      : $RecoveryKey"
Write-Host "Sophos Version    : $SophosVersion"

Write-Host ""
Write-Host "Connected Monitors"
Write-Host "------------------"

if ($MonitorObjects.Count -gt 0) {

    $Counter = 1

    foreach ($Monitor in $MonitorObjects) {

        Write-Host ""
        Write-Host "$Counter. $($Monitor.Brand) $($Monitor.Model)"
        Write-Host "   Serial : $($Monitor.Serial)"

        $Counter++
    }
}
else {
    Write-Host "No monitors detected."
}

# =====================================================================
# CSV OUTPUT FOR EXCEL
# =====================================================================

Write-Host ""
Write-Host "============================================================" -ForegroundColor Yellow
Write-Host " CSV OUTPUT (COPY BELOW INTO EXCEL)" -ForegroundColor Yellow
Write-Host "============================================================" -ForegroundColor Yellow
Write-Host ""

$Header = "Hostname,Users,Manufacturer,Model,IPAddress,MACAddress,Description,ComputerSerial,BitLockerStatus,RecoveryKey,SophosVersion,Monitors"

$Data = """$Hostname"",""$UserList"",""$Manufacturer"",""$Model"",""$IPs"",""$MACs"",""$Description"",""$SerialNumber"",""$BitLockerStatus"",""$RecoveryKey"",""$SophosVersion"",""$MonitorCsv"""

Write-Host $Header
Write-Host $Data

