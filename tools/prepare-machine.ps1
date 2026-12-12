<#

.SYNOPSIS
This prepares a machine for running XDP.

.PARAMETER Platform
    The CPU platform to use.

.PARAMETER ForBuild
    Installs all the build-time dependencies.

.PARAMETER ForEbpfBuild
    Installs all the eBPF build-time dependencies.

.PARAMETER ForTest
    Installs all the run-time dependencies.

.PARAMETER ForFunctionalTest
    Installs all the run-time dependencies and configures machine for
    functional tests.

.PARAMETER ForSpinxskTest
    Installs all the run-time dependencies and configures machine for
    spinxsk tests.

.PARAMETER ForLogging
    Installs all the logging dependencies.

.PARAMETER NoReboot
    Does not reboot the machine.

.PARAMETER RequireNoReboot
    Returns an error if a reboot is needed.

.PARAMETER Force
    Forces the installation of the latest dependencies.

#>

param (
    [ValidateSet("x64", "arm64")]
    [Parameter(Mandatory=$false)]
    [string]$Platform = "x64",

    [Parameter(Mandatory = $false)]
    [switch]$ForBuild = $false,

    [Parameter(Mandatory = $false)]
    [switch]$ForEbpfBuild = $false,

    [Parameter(Mandatory = $false)]
    [switch]$ForTest = $false,

    [Parameter(Mandatory = $false)]
    [switch]$ForFunctionalTest = $false,

    [Parameter(Mandatory = $false)]
    [switch]$ForSpinxskTest = $false,

    [Parameter(Mandatory = $false)]
    [switch]$ForPerfTest = $false,

    [Parameter(Mandatory = $false)]
    [switch]$ForLogging = $false,

    [Parameter(Mandatory = $false)]
    [switch]$NoReboot = $false,

    [Parameter(Mandatory = $false)]
    [switch]$RequireNoReboot = $false,

    [Parameter(Mandatory = $false)]
    [switch]$Force = $false,

    [Parameter(Mandatory = $false)]
    [switch]$Cleanup = $false,

    # eBPF for Windows runtime version to download/install for test scenarios.
    # Defaults to the build-time version returned by Get-EbpfVersion.
    [Parameter(Mandatory = $false)]
    [string]$EbpfVersion = "",

    # When set, eBPF is already present on the machine; skip downloading and
    # installing the eBPF MSI.
    [Parameter(Mandatory = $false)]
    [switch]$EbpfPreinstalled = $false,

    # When set, replace the preinstalled eBPF stack with a private stack staged
    # from the eBPF MSI. Requires -EbpfPreinstalled.
    [Parameter(Mandatory = $false)]
    [switch]$UsePrivateEbpfStack = $false,

    # Remote execution: when set, deploy + run this script on the named test
    # machine over PowerShell remoting. See tools\remote.ps1 for setup.
    [Parameter(Mandatory = $false)]
    [string]$ComputerName = "",

    [Parameter(Mandatory = $false)]
    [System.Management.Automation.PSCredential]$Credential,

    [Parameter(Mandatory = $false)]
    [string]$RemoteRoot = "",

    [Parameter(Mandatory = $false)]
    [switch]$SkipDeploy
)

Set-StrictMode -Version 'Latest'
$ErrorActionPreference = 'Stop'

if ($UsePrivateEbpfStack -and !$EbpfPreinstalled) {
    Write-Error "-UsePrivateEbpfStack requires -EbpfPreinstalled."
}

$RootDir = Split-Path $PSScriptRoot -Parent
. $RootDir\tools\common.ps1

# Build-related setup is for the dev machine only; never forward those
# scenarios to a remote test machine. Test/runtime setup scenarios honor
# -ComputerName as usual.
if (-not $ForBuild -and -not $ForEbpfBuild) {
    $Forwarded = Invoke-XdpRemoteIfRequested -InvocationCommand $MyInvocation.MyCommand `
        -BoundParameters $PSBoundParameters -Platform $Platform -DeployArtifacts $false
    if ($Forwarded -is [array]) { $Forwarded = $Forwarded[-1] }
    if ($Forwarded) { return }
}

$ArtifactsDir = "$RootDir\artifacts"
$NugetDir = "$ArtifactsDir/nuget"

if (!$ForBuild -and !$ForEbpfBuild -and !$ForTest -and !$ForFunctionalTest -and !$ForSpinxskTest -and !$ForPerfTest -and !$ForLogging) {
    Write-Error 'Must one of -ForBuild, -ForTest, -ForFunctionalTest, -ForSpinxskTest, -ForPerfTest, or -ForLogging'
}

# Flag that indicates something required a reboot.
$Reboot = $false

if ($RequireNoReboot) {
    $script:NoReboot = $true
}

# Log the OS version.
Write-Verbose "Querying OS BuildLabEx"
Get-OsBuildVersionString | Write-Verbose

function Download-CoreNet-Deps {
    $CoreNetCiCommit = Get-CoreNetCiCommit

    # Download and extract https://github.com/microsoft/corenet-ci.
    if (!(Test-Path $ArtifactsDir)) { mkdir $ArtifactsDir }
    if ($Force -and (Test-Path "$ArtifactsDir/corenet-ci-$CoreNetCiCommit")) {
        Remove-Item -Recurse -Force "$ArtifactsDir/corenet-ci-$CoreNetCiCommit"
    }
    if (!(Test-Path "$ArtifactsDir/corenet-ci-$CoreNetCiCommit")) {
        Remove-Item -Recurse -Force "$ArtifactsDir/corenet-ci-*"
        Invoke-WebRequest-WithRetry -Uri "https://github.com/microsoft/corenet-ci/archive/$CoreNetCiCommit.zip" -OutFile "$ArtifactsDir\corenet-ci.zip"
        Expand-Archive -Path "$ArtifactsDir\corenet-ci.zip" -DestinationPath $ArtifactsDir -Force
        Remove-Item -Path "$ArtifactsDir\corenet-ci.zip"
    }
}

function Download-eBpf-Nuget {
    param (
        [Parameter()]
        [string]$Platform
    )
    # Download eBPF Nuget package.
    $EbpfVersion = Get-EbpfVersion
    $EbpfNugetVersion = "eBPF-for-Windows.$Platform.$EbpfVersion"
    $EbpfNuget = "$EbpfNugetVersion.nupkg"
    $EbpfNugetUrl = "https://github.com/microsoft/ebpf-for-windows/releases/download/Release-v$EbpfVersion/$EbpfNuget"
    $EbpfNugetRestoreDir = "$RootDir/packages/$EbpfNugetVersion"

    if ($Force -and (Test-Path $NugetDir)) {
        Remove-Item -Recurse -Force $NugetDir
    }
    if (!(Test-Path $NugetDir)) {
        mkdir $NugetDir | Write-Verbose
    }

    if (!(Test-Path $NugetDir/$EbpfNuget)) {
        # Remove any old builds of the package.
        if (Test-Path $EbpfNugetRestoreDir) {
            Remove-Item -Recurse -Force $EbpfNugetRestoreDir
        }
        Remove-Item -Force $NugetDir/$EbpfNugetVersion*

        Invoke-WebRequest-WithRetry -Uri $EbpfNugetUrl -OutFile $NugetDir/$EbpfNuget
    }
}

function Download-Ebpf-Msi {
    # Download and extract private eBPF installer MSI package.
    $Version = Get-EbpfRuntimeVersion $EbpfVersion
    $EbpfMsiFullPath = Get-EbpfMsiFullPath -Platform $Platform -Version $Version

    if (!(Test-Path $EbpfMsiFullPath)) {
        $EbpfMsiDir = Split-Path $EbpfMsiFullPath
        $EbpfMsiUrl = Get-EbpfMsiUrl -Platform $Platform -Version $Version

        if (!(Test-Path $EbpfMsiDir)) {
            mkdir $EbpfMsiDir | Write-Verbose
        }

        Invoke-WebRequest-WithRetry -Uri $EbpfMsiUrl -OutFile $EbpfMsiFullPath
    }
}

# Extracts the files a private eBPF stack needs from the eBPF MSI.
function Stage-Ebpf-PrivateStack {
    $Version = Get-EbpfRuntimeVersion $EbpfVersion
    $EbpfMsiFullPath = Get-EbpfMsiFullPath -Platform $Platform -Version $Version
    $StagingPath = Get-EbpfPrivateStackStagingPath -Platform $Platform -Version $Version
    $Files = Get-PrivateEbpfStackFiles

    if (!($Files | Where-Object { !(Test-Path "$StagingPath\$_") })) {
        Write-Verbose "Private eBPF stack already staged in $StagingPath"
        return
    }

    $ExtractDir = "$StagingPath.extract"
    if (Test-Path $ExtractDir) { Remove-Item -Recurse -Force $ExtractDir }
    New-Item -ItemType Directory -Force -Path $ExtractDir | Out-Null

    try {
        Write-Verbose "msiexec.exe /a $EbpfMsiFullPath /qn TARGETDIR=$ExtractDir"
        $Process = Start-Process -FilePath msiexec.exe -NoNewWindow -PassThru -Wait -ArgumentList `
            @("/a", "`"$EbpfMsiFullPath`"", "/qn", "TARGETDIR=`"$ExtractDir`"")
        if ($Process.ExitCode -ne 0) {
            Write-Error "eBPF MSI administrative extract failed: $($Process.ExitCode)"
        }

        New-Item -ItemType Directory -Force -Path $StagingPath | Out-Null
        $StagedFiles = @{}
        foreach ($File in $Files) {
            $Found = Get-ChildItem -Recurse -Path $ExtractDir -Filter $File -File -ErrorAction Ignore |
                Select-Object -First 1
            if ($null -eq $Found) {
                Write-Error "Could not find $File in the extracted eBPF MSI at $ExtractDir"
            }
            Copy-Item -Path $Found.FullName -Destination "$StagingPath\$File" -Force
            $StagedFiles[$File] = $Found
        }

        # EbpfSvc.exe's runtime dependencies live next to it in the MSI.
        Get-ChildItem -Path $StagedFiles["EbpfSvc.exe"].DirectoryName -File |
            Where-Object { $_.Extension -in @(".dll", ".pdb") } |
            Copy-Item -Destination $StagingPath -Force
    } finally {
        Remove-Item -Recurse -Force $ExtractDir -ErrorAction Ignore
    }
}

function Download-Fn-Runtime {
    $FnRuntimeUrl = Get-FnRuntimeUrl -Platform $Platform
    $FnRuntimeDir = Get-FnRuntimeDir
    $FnRuntimeZip = "$FnRuntimeDir/runtime.zip"

    if ($Force -and (Test-Path $FnRuntimeDir)) {
        Remove-Item -Recurse -Force $FnRuntimeDir
    }
    if (!(Test-Path $FnRuntimeDir)) {
        mkdir $FnRuntimeDir | Write-Verbose

        Write-Verbose "Downloading Fn runtime"
        Invoke-WebRequest-WithRetry -Uri $FnRuntimeUrl -OutFile $FnRuntimeZip
        Expand-Archive -Path $FnRuntimeZip -DestinationPath $FnRuntimeDir -Force
        Remove-Item -Path $FnRuntimeZip
    }
}

function Setup-TestSigning {
    # Check to see if test signing is enabled.
    $HasTestSigning = $false
    try { $HasTestSigning = ("$(bcdedit)" | Select-String -Pattern "testsigning\s+Yes").Matches.Success } catch { }

    # Enable test signing as necessary.
    if (!$HasTestSigning) {
        # Enable test signing.
        Write-Host "Enabling Test Signing. Reboot required!"
        bcdedit /set testsigning on | Write-Verbose
        if ($NoReboot) {
            Write-Warning "Enabling Test Signing requires reboot, but -NoReboot option specified."
        } else {
            $Script:Reboot = $true
        }
    }
}

function Setup-VcRuntime {
    if (!(Test-Path $ArtifactsDir)) { mkdir artifacts }
    Remove-Item -Force "$ArtifactsDir\vc_redist.$Platform.exe" -ErrorAction Ignore

    # Functional/stress tests statically link the STL; their prebuilt dependencies use VS2022.
    Invoke-WebRequest-WithRetry -Uri "https://aka.ms/vs/17/release/vc_redist.$Platform.exe" -OutFile "$ArtifactsDir\vc_redist.$Platform.exe"
    $PackageVersion = [version]::Parse((Get-Item -LiteralPath "$ArtifactsDir\vc_redist.$Platform.exe").VersionInfo.ProductVersion)
    $RuntimeKey = "HKLM:\SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\$Platform"
    if (Test-Path -LiteralPath $RuntimeKey) {
        $Runtime = Get-ItemProperty -LiteralPath $RuntimeKey
        if ($Runtime.Installed -eq 1) {
            $InstalledVersion = [version]::Parse($Runtime.Version.TrimStart("v"))
            # Force may reinstall the same version, but cannot downgrade a newer runtime.
            if ($InstalledVersion.Major -eq $PackageVersion.Major -and
                ($InstalledVersion -gt $PackageVersion -or ($InstalledVersion -eq $PackageVersion -and !$Force))) {
                Write-Verbose "VC++ runtime $InstalledVersion already satisfies $PackageVersion; skipping install"
                return
            }
        }
    }

    Write-Host "Installing VC++ runtime $PackageVersion"
    $LogsDir = "$ArtifactsDir\logs"
    if (!(Test-Path $LogsDir)) { New-Item -ItemType Directory -Path $LogsDir | Out-Null }
    $InstallerLog = "$LogsDir\vc_redist.$Platform.log"
    $Process = Start-Process -FilePath "$ArtifactsDir\vc_redist.$Platform.exe" -NoNewWindow -PassThru `
        -ArgumentList @("/install", "/quiet", "/norestart", "/log", "`"$InstallerLog`"")
    # Cache the process handle; otherwise Windows PowerShell may report a null ExitCode.
    $null = $Process.Handle
    $Process.WaitForExit()
    Write-Verbose "VC++ runtime installer exit code: $($Process.ExitCode); log: $InstallerLog"
    switch ($Process.ExitCode) {
        0 {}
        3010 {
            $script:Reboot = $true
            Write-Warning "VC++ runtime installation requires a reboot. See $InstallerLog"
        }
        1641 { Write-Error "VC++ runtime installer initiated a reboot despite /norestart (exit code 1641). See $InstallerLog" }
        default { Write-Error "VC++ runtime installation failed: $($Process.ExitCode). See $InstallerLog" }
    }
}

function Setup-VsTest {
    if (!(Get-VsTestPath) -or $Force) {
        Write-Host "Installing VsTest"

        if (!(Test-Path $ArtifactsDir)) { mkdir $ArtifactsDir }
        Remove-Item -Recurse -Force "$ArtifactsDir\Microsoft.TestPlatform" -ErrorAction Ignore

        # Download and extract.
        Invoke-WebRequest-WithRetry -Uri "https://www.nuget.org/api/v2/package/Microsoft.TestPlatform/17.11.1" -OutFile "$ArtifactsDir\Microsoft.TestPlatform.zip"
        Expand-Archive -Path "$ArtifactsDir\Microsoft.TestPlatform.zip" -DestinationPath "$ArtifactsDir\Microsoft.TestPlatform" -Force
        Remove-Item -Path "$ArtifactsDir\Microsoft.TestPlatform.zip"

        # Add to PATH.
        $RootDir = Split-Path $PSScriptRoot -Parent
        $Path = [Environment]::GetEnvironmentVariable("Path", "Machine")
        $Path += ";$(Get-VsTestPath)"
        [Environment]::SetEnvironmentVariable("Path", $Path, "Machine")
        $Env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine")
    }
}

function Enable-CrashDumps {
    $CrashControl = Get-ItemProperty -Path HKLM:\SYSTEM\CurrentControlSet\Control\CrashControl

    if ($CrashControl.CrashDumpEnabled -ne 1) {
        # Enable complete (kernel + user) system crash dumps
        Write-Verbose "reg.exe add HKLM\System\CurrentControlSet\Control\CrashControl /v CrashDumpEnabled /d 1 /t REG_DWORD /f"
        reg.exe add HKLM\System\CurrentControlSet\Control\CrashControl /v CrashDumpEnabled /d 1 /t REG_DWORD /f
        $script:Reboot = $true
    }

    if (!($CrashControl.PSobject.Properties.name -match "AlwaysKeepMemoryDump") -or $CrashControl.AlwaysKeepMemoryDump -ne 1) {
        # Always retain crash dumps
        Write-Verbose "reg.exe add HKLM\System\CurrentControlSet\Control\CrashControl /v AlwaysKeepMemoryDump /d 1 /t REG_DWORD /f"
        reg.exe add HKLM\System\CurrentControlSet\Control\CrashControl /v AlwaysKeepMemoryDump /d 1 /t REG_DWORD /f
        $script:Reboot = $true
    }
}

if ($Cleanup) {
    if ($ForTest) {
        # Tests do not fully clean up.
    }
} else {
    if ($ForBuild) {
        # There are currently no pre-build steps required.
    }

    if ($ForEbpfBuild) {
        if (!(Get-Command clang.exe)) {
            Write-Error "clang.exe is not detected"
        }
    }

    if ($ForFunctionalTest) {
        $ForTest = $true
        # Verifier configuration: standard flags on all XDP components, and NDIS.
        # The NDIS verifier is required, otherwise allocations NDIS makes on
        # behalf of XDP components (e.g. NBLs) will not be verified.
        Write-Verbose "verifier.exe /standard /driver xdp.sys fnmp.sys fnlwf.sys ndis.sys ebpfcore.sys"
        verifier.exe /standard /driver xdp.sys fnmp.sys fnlwf.sys ndis.sys ebpfcore.sys | Write-Verbose
        if (!$?) {
            $Reboot = $true
        }

        Enable-CrashDumps
        Download-Fn-Runtime
        Write-Verbose "$(Get-FnRuntimeDir)/tools/prepare-machine.ps1 -ForTest -NoReboot"
        $FnResult = & "$(Get-FnRuntimeDir)/tools/prepare-machine.ps1" -ForTest -NoReboot
        if ($null -ne $FnResult -and $FnResult -contains "RebootRequired" -and $FnResult["RebootRequired"]) {
            $Reboot = $true
        }
    }

    if ($ForSpinxskTest) {
        $ForTest = $true
        # Verifier configuration: standard flags with low resources simulation.
        # 599 - Failure probability (599/10000 = 5.99%)
        #       N.B. If left to the default value, roughly every 5 minutes verifier
        #       will fail all allocations within a 10 second interval. This behavior
        #       complicates the spinxsk socket setup statistics. Setting it to a
        #       non-default value disables this behavior.
        # ""  - Pool tag filter
        # ""  - Application filter
        # 1   - Delay (in minutes) after boot until simulation engages
        #       This is the lowest value configurable via verifier.exe.
        # WARNING: xdp.sys itself may fail to load due to low resources simulation.
        Write-Verbose "verifier.exe /standard /faults 599 `"`" `"`" 1  /driver xdp.sys ebpfcore.sys"
        verifier.exe /standard /faults 599 `"`" `"`" 1  /driver xdp.sys ebpfcore.sys | Write-Verbose
        if (!$?) {
            $Reboot = $true
        }

        # Disable TDX and NetBT. These legacy TDI drivers cause NDIS control
        # path hangs during driver install/uninstall stress.
        foreach ($svc in @("tdx", "netbt")) {
            $servicePath = "HKLM:\SYSTEM\CurrentControlSet\Services\$svc"
            if (!(Test-Path -LiteralPath $servicePath)) {
                Write-Verbose "$svc is not installed; skipping"
                continue
            }
            $serviceProperties = Get-ItemProperty -LiteralPath $servicePath
            if ($null -eq $serviceProperties.PSObject.Properties["Start"]) {
                Write-Verbose "$svc has no Start value; skipping"
                continue
            }
            $startValue = $serviceProperties.Start
            if ($startValue -ne 4) {
                Write-Verbose "Disabling $svc (current Start=$startValue)"
                reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\$svc" /v Start /d 4 /t REG_DWORD /f | Write-Verbose
                $Reboot = $true
            }
            $svcObj = Get-Service -Name $svc -ErrorAction SilentlyContinue
            if ($null -ne $svcObj -and $svcObj.Status -ne "Stopped") {
                Write-Verbose "$svc is still running; reboot required"
                $Reboot = $true
            }
        }

        Enable-CrashDumps
        Download-Fn-Runtime
        Write-Verbose "$(Get-FnRuntimeDir)/tools/prepare-machine.ps1 -ForTest -NoReboot"
        $FnResult = & "$(Get-FnRuntimeDir)/tools/prepare-machine.ps1" -ForTest -NoReboot
        if ($null -ne $FnResult -and $FnResult -contains "RebootRequired" -and $FnResult["RebootRequired"]) {
            $Reboot = $true
        }
    }

    if ($ForPerfTest) {
        $ForTest = $true

        Write-Verbose "verifier.exe /reset"
        verifier.exe /reset | Write-Verbose
        if (!$?) {
            $Reboot = $true
        }
    }

    if ($ForTest) {
        Setup-VcRuntime
        Setup-VsTest
        Download-CoreNet-Deps
        if (!$EbpfPreinstalled) {
            Download-Ebpf-Msi
        } elseif ($UsePrivateEbpfStack) {
            Download-Ebpf-Msi
            Stage-Ebpf-PrivateStack
            & "$RootDir\tools\setup.ps1" -Install ebpf -Platform $Platform `
                -EbpfVersion $EbpfVersion -UsePrivateEbpfStack
        } else {
            Start-EbpfServices
        }
        Setup-TestSigning
    }

    if ($ForLogging) {
        Download-CoreNet-Deps
    }
}

if ($Reboot) {
    if ($RequireNoReboot) {
        Write-Error "Reboot required but disallowed"
        Write-Info "If running in CI, it likely means the OS image used has a non-matching configuration."
    } elseif ($NoReboot) {
        Write-Verbose "Reboot required"
        return @{"RebootRequired" = $true}
    } else {
        Write-Host "Rebooting..."
        shutdown.exe /f /r /t 0
    }
} else {
    return $null
}
