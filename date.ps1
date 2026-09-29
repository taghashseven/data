function Get-MachineHistory {
    [CmdletBinding()]
    param()

    $machineInfo = [ordered]@{}

    # 1. Hardware Identifiers (Essential for vendor warranty/ship date lookups)
    try {
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction SilentlyContinue
        $bios = Get-CimInstance -ClassName Win32_BIOS -ErrorAction SilentlyContinue
        $machineInfo["System Manufacturer"] = $cs.Manufacturer
        $machineInfo["System Model"]        = $cs.Model
        $machineInfo["Serial Number"]       = $bios.SerialNumber
        $machineInfo["BIOS Release Date"]   = $bios.ReleaseDate
    } catch {}

    # 2. Disk Partition Creation Date (Date C:\ was formatted by Windows Installer)
    try {
        $cDrive = Get-Item -Path "C:\" -ErrorAction SilentlyContinue
        if ($cDrive) {
            $machineInfo["C:\ Partition Formatted Date"] = $cDrive.CreationTime
        }
    } catch {}

    # 3. System Folder Creation Date (Physical OS folder setup date)
    try {
        $winDir = Get-Item -Path "$env:SystemRoot" -ErrorAction SilentlyContinue
        if ($winDir) {
            $machineInfo["Windows Folder Created"] = $winDir.CreationTime
        }
    } catch {}

    # 4. Current OS & Installed Date
    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction SilentlyContinue
        $machineInfo["Current OS Version"]   = $os.Caption
        $machineInfo["Current OS Installed"] = $os.InstallDate
    } catch {}

    # 5. Registry Initial OS Install Date (Original Epoch Timestamp)
    try {
        $regInstall = (Get-ItemProperty -Path "HKLM:\SYSTEM\Setup" -Name "InstallDate" -ErrorAction SilentlyContinue).InstallDate
        if ($regInstall) {
            $machineInfo["Registry Initial OS Install"] = ([datetime]'1970-01-01T00:00:00Z').AddSeconds($regInstall).ToLocalTime()
        }
    } catch {}

    # 6. Windows Feature Update History (Tracks past build upgrades)
    try {
        $sourceOSKeys = Get-ChildItem -Path "HKLM:\SYSTEM\Setup" -ErrorAction SilentlyContinue | 
                        Where-Object { $_.PSChildName -like "Source OS*" }
        
        if ($sourceOSKeys) {
            $history = foreach ($key in $sourceOSKeys) {
                $props = Get-ItemProperty -Path $key.PSPath
                $rawDate = $props.InstallDate
                if ($rawDate) {
                    $date = ([datetime]'1970-01-01T00:00:00Z').AddSeconds($rawDate).ToLocalTime()
                    "$($props.ProductName) (Build $($props.CurrentBuild)) - $date"
                }
            }
            if ($history) {
                $machineInfo["OS Upgrade History"] = ($history -join " | ")
            }
        }
    } catch {}

    # 7. Oldest User Profile Created
    try {
        $oldestProfile = Get-Item -Path "C:\Users\*" -Exclude "Public", "Default*" -ErrorAction SilentlyContinue | 
                         Sort-Object CreationTime | 
                         Select-Object -First 1
        if ($oldestProfile) {
            $machineInfo["Oldest User Profile"] = "$($oldestProfile.Name) (Created: $($oldestProfile.CreationTime))"
        }
    } catch {}

    # 8. First Network Connection Record (Indicates when PC was first placed on a network)
    try {
        $netProfiles = Get-ChildItem -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\NetworkList\Profiles" -ErrorAction SilentlyContinue
        if ($netProfiles) {
            $oldestNet = $netProfiles | ForEach-Object {
                $bytes = (Get-ItemProperty -Path $_.PSPath).DateCreated
                if ($bytes) {
                    $year  = [BitConverter]::ToUInt16($bytes, 0)
                    $month = [BitConverter]::ToUInt16($bytes, 2)
                    $day   = [BitConverter]::ToUInt16($bytes, 6)
                    $hour  = [BitConverter]::ToUInt16($bytes, 8)
                    $min   = [BitConverter]::ToUInt16($bytes, 10)
                    
                    if ($year -gt 2000) {
                        [PSCustomObject]@{
                            ProfileName = (Get-ItemProperty -Path $_.PSPath).ProfileName
                            Created     = (Get-Date -Year $year -Month $month -Day $day -Hour $hour -Minute $min)
                        }
                    }
                }
            } | Sort-Object Created | Select-Object -First 1

            if ($oldestNet) {
                $machineInfo["First Network Profile Created"] = "$($oldestNet.ProfileName) ($($oldestNet.Created))"
            }
        }
    } catch {}

    # 9. Storage Drive Lifetime Power-On Hours
    try {
        $disks = Get-PhysicalDisk -ErrorAction SilentlyContinue | Get-StorageReliabilityCounter -ErrorAction SilentlyContinue
        $diskIndex = 1
        foreach ($disk in $disks) {
            if ($disk.PowerOnHours) {
                $hours = $disk.PowerOnHours
                $days = [math]::Round($hours / 24, 1)
                $machineInfo["Drive $diskIndex Runtime"] = "$hours Hours (~$days Days of powered-on time)"
            }
            $diskIndex++
        }
    } catch {
        $machineInfo["Drive Runtime"] = "Run script as Administrator to read SMART counters."
    }

    # 10. Oldest System Event Log Record
    try {
        $oldestEvent = Get-WinEvent -ListLog System -ErrorAction SilentlyContinue
        if ($oldestEvent -and $oldestEvent.OldestRecordNumber) {
            $firstLog = Get-WinEvent -LogName System -MaxEvents 1 -Oldest -ErrorAction SilentlyContinue
            if ($firstLog) {
                $machineInfo["Oldest System Log Entry"] = $firstLog.TimeCreated
            }
        }
    } catch {}

    return [PSCustomObject]$machineInfo
}

Get-MachineHistory | Format-List
