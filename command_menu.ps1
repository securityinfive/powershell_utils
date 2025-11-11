# Simple PowerShell menu

# Optional: clear the screen each loop
Clear-Host

function Stop-ForKey {
    [void](Read-Host "Press Enter to continue")
}

$helplist = @'
List files (name, size, last write time) in the current folder. Use this for a quick inventory. Hidden files are not shown.
'@

$scanhelp = @'
This will run a SFC /scannow scan on your mahcine to look for errors. This will only report on any errors, if found, this will not 
initiate a repair on them. NOTE - You must be an admin or run this powershell script as admin to run this option. 
'@

$dismhelp = @'
Deployment Imaging Servicing and Management. A Microsoft tool for servicing Windows images and the component store.
Run this if the SFC scan returns errors it can't fix, then re-run SFC. If you have Windows Update failing or error codes like - 
0x800f081f or 0x800f0906.

DISM checks the component store integrity.
It identifies corrupt or missing component files and manifests.
It replaces bad bits with known good copies from WU, WSUS, or a source you specify.
It writes logs to: C:\Windows\Logs\DISM\dism.log and C:\Windows\Logs\CBS\CBS.log
This does NOT reset user settings, remove apps, repair 3rd party software.
'@

$batteryhelp = @'
This will generate a battery health report on your laptop. Obviously this is only for laptops. 
'@

$defenderhelp = @'
This will give you a status report on your local Windows Defender status, if you use another 3rd party security tool this will not be useful. 
'@

$memoryhelp = @'
This will give you a list of the currently running top 15 memory consuming apps. 
'@

$errorhelp = @'
This will give you a quick list of the latest system errors, if any. 
'@

$startuphelp = @'
This will give you a list of all your apps that run on startup. 
'@

$featureshelp = @'
This will give you a list of all enabled Windows featured currently enabled, you need to run as admin. 
'@

function Show-Menu {
    $title = "Demo Menu"
    $message = "Choose an option:"
    $choices = @(
        New-Object System.Management.Automation.Host.ChoiceDescription "&List files", $helplist
        New-Object System.Management.Automation.Host.ChoiceDescription "&SFC Scan", $scanhelp
        New-Object System.Management.Automation.Host.ChoiceDescription "DISM &Cleanup",$dismhelp
        New-Object System.Management.Automation.Host.ChoiceDescription "&Battery Report (Laptops only)",$batteryhelp
        New-Object System.Management.Automation.Host.ChoiceDescription "&Ping host","Ping a hostname or IP"
        New-Object System.Management.Automation.Host.ChoiceDescription "Windows &Defender Status","$defenderhelp"
        New-Object System.Management.Automation.Host.ChoiceDescription "Top Current &Memory Hogs","$memoryhelp"
        New-Object System.Management.Automation.Host.ChoiceDescription "Quick &Error Check","$errorhelp"
        New-Object System.Management.Automation.Host.ChoiceDescription "Startup &Programs List","$startuphelp"
        New-Object System.Management.Automation.Host.ChoiceDescription "Windows &Features Enabled","$featureshelp"
        New-Object System.Management.Automation.Host.ChoiceDescription "&Quit","Exit the menu"
    )
    # Default is first option (index 0). Change if you prefer a different default.
    $default = 0
    $host.UI.PromptForChoice($title, $message, $choices, $default)

}

$exit = $false
while (-not $exit) {
    switch (Show-Menu) {
        0 {
            Get-ChildItem | Format-Table Name, Length, LastWriteTime -AutoSize
            Stop-ForKey
        }
        1 {
            sfc /scannow
            Stop-ForKey
        }
        2 {
            DISM /Online /Cleanup-Image /RestoreHealth
            Stop-ForKey
        }
        3 {
            powercfg /batteryreport
            Stop-ForKey
        }
        4 {
            $target = Read-Host "Enter host to ping"
            if ([string]::IsNullOrWhiteSpace($target)) {
                Write-Host "No host entered."
            } else {
                Test-Connection -TargetName $target -Count 2 -ErrorAction SilentlyContinue |
                    Select-Object Address, IPv4Address, Latency, Status
            }
            Stop-ForKey
        }
        5 {
            Get-MpComputerStatus
            Stop-ForKey
        }
        6 {
            Get-Process | Sort-Object PM -desc | Select-Object -First 15 Name,PM,Id
            Stop-ForKey
        }
        7 {
            Get-WinEvent -LogName System -MaxEvents 200 | Where-Object LevelDisplayName -eq Error
            Stop-ForKey
        }
        8 {
            Get-CimInstance Win32_StartupCommand | Select-Object Name, Command
            Stop-ForKey
        }
        9 {
            Get-WindowsOptionalFeature -Online | Where-Object State -eq Enabled
            Stop-ForKey
        }
        
        10 {
            Write-Host "Exit"
            Stop-ForKey
            $exit = $true
        }
    }
    # Clear-Host
}
