# =====================================================================
#  DroidForge Engine
#  Turns pasted code into a real Android APK.
#  Works with Windows PowerShell 5.1 (built into Windows 10/11).
# =====================================================================

$ErrorActionPreference = 'Stop'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}

# ---- Folder layout ---------------------------------------------------
# $script:ForgeAppRoot  = the DroidForge folder (templates, Output)
# $script:ForgeHome     = %LOCALAPPDATA%\DroidForge (downloaded tools, work area)

$script:ForgeAppRoot = Split-Path -Parent $PSScriptRoot
if ($env:LOCALAPPDATA) {
    $script:ForgeHome = Join-Path $env:LOCALAPPDATA 'DroidForge'
} else {
    $script:ForgeHome = Join-Path $HOME '.droidforge'
}

$script:TemplateDir = Join-Path $script:ForgeAppRoot 'templates'
$script:OutputDir   = Join-Path $script:ForgeAppRoot 'Output'
$script:ToolsDir    = Join-Path $script:ForgeHome 'tools'
$script:WorkRoot    = Join-Path $script:ForgeHome 'work'

$script:JdkUrl      = 'https://api.adoptium.net/v3/binary/latest/17/ga/windows/x64/jdk/hotspot/normal/eclipse'
$script:GradleUrl   = 'https://services.gradle.org/distributions/gradle-8.7-bin.zip'
$script:CmdToolsUrl = 'https://dl.google.com/android/repository/commandlinetools-win-11076708_latest.zip'
$script:AndroidPlatform  = 'platforms;android-34'
$script:AndroidBuildTool = 'build-tools;34.0.0'

# A place the GUI can plug into to show log lines. If not set, we print.
$script:LogSink = $null
$script:UiPump  = $null

function Set-ForgeLogSink { param([scriptblock]$Sink) $script:LogSink = $Sink }
function Set-ForgeUiPump  { param([scriptblock]$Pump) $script:UiPump  = $Pump }

function Add-ForgeLog {
    param([string]$Message)
    $line = ('[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $Message)
    if ($script:LogSink) { & $script:LogSink $line } else { Write-Host $line }
}

function Invoke-UiPump { if ($script:UiPump) { & $script:UiPump } }

function New-ForgeDirs {
    foreach ($d in @($script:ForgeHome, $script:ToolsDir, $script:WorkRoot, $script:OutputDir)) {
        if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    }
}

# ---- Downloads -------------------------------------------------------

function Invoke-ForgeDownload {
    param([string]$Url, [string]$OutFile, [string]$Label)
    Add-ForgeLog ("Downloading " + $Label + " ... (this can take a few minutes)")
    Invoke-UiPump
    $wc = New-Object System.Net.WebClient
    $wc.Headers.Add('User-Agent', 'DroidForge/1.0')
    try {
        $wc.DownloadFile($Url, $OutFile)
    } finally {
        $wc.Dispose()
    }
    if (-not (Test-Path $OutFile) -or ((Get-Item $OutFile).Length -lt 1024)) {
        throw ("Download failed for " + $Label + ". Please check your internet connection and try again.")
    }
    $mb = [math]::Round((Get-Item $OutFile).Length / 1MB, 1)
    Add-ForgeLog ("Downloaded " + $Label + " (" + $mb + " MB)")
    Invoke-UiPump
}

function Expand-ForgeZip {
    param([string]$ZipPath, [string]$Destination)
    if (Test-Path $Destination) { Remove-Item $Destination -Recurse -Force }
    New-Item -ItemType Directory -Path $Destination -Force | Out-Null
    Expand-Archive -LiteralPath $ZipPath -DestinationPath $Destination -Force
}

# ---- Tool setup (runs once, results are kept) ------------------------

function Ensure-Jdk {
    $jdkRoot = Join-Path $script:ToolsDir 'jdk'
    $existing = $null
    if (Test-Path $jdkRoot) {
        $existing = Get-ChildItem $jdkRoot -Directory -ErrorAction SilentlyContinue |
            Where-Object { Test-Path (Join-Path $_.FullName 'bin\java.exe') } |
            Select-Object -First 1
    }
    if ($existing) { return $existing.FullName }

    Add-ForgeLog 'Step 1 of 3: getting Java (one-time setup)...'
    $zip = Join-Path $script:ForgeHome 'jdk.zip'
    Invoke-ForgeDownload -Url $script:JdkUrl -OutFile $zip -Label 'Java (JDK 17)'
    Add-ForgeLog 'Unpacking Java...'
    Invoke-UiPump
    Expand-ForgeZip -ZipPath $zip -Destination $jdkRoot
    Remove-Item $zip -Force -ErrorAction SilentlyContinue

    $found = Get-ChildItem $jdkRoot -Directory |
        Where-Object { Test-Path (Join-Path $_.FullName 'bin\java.exe') } |
        Select-Object -First 1
    if (-not $found) { throw 'Java was downloaded but could not be unpacked correctly.' }
    Add-ForgeLog 'Java is ready.'
    return $found.FullName
}

function Ensure-Gradle {
    $gradleRoot = Join-Path $script:ToolsDir 'gradle'
    $bat = $null
    if (Test-Path $gradleRoot) {
        $bat = Get-ChildItem $gradleRoot -Recurse -Filter 'gradle.bat' -ErrorAction SilentlyContinue |
            Select-Object -First 1
    }
    if ($bat) { return $bat.FullName }

    Add-ForgeLog 'Step 2 of 3: getting the Gradle build tool (one-time setup)...'
    $zip = Join-Path $script:ForgeHome 'gradle.zip'
    Invoke-ForgeDownload -Url $script:GradleUrl -OutFile $zip -Label 'Gradle 8.7'
    Add-ForgeLog 'Unpacking Gradle...'
    Invoke-UiPump
    Expand-ForgeZip -ZipPath $zip -Destination $gradleRoot
    Remove-Item $zip -Force -ErrorAction SilentlyContinue

    $bat = Get-ChildItem $gradleRoot -Recurse -Filter 'gradle.bat' | Select-Object -First 1
    if (-not $bat) { throw 'Gradle was downloaded but could not be unpacked correctly.' }
    Add-ForgeLog 'Gradle is ready.'
    return $bat.FullName
}

function Ensure-AndroidSdk {
    param([string]$JavaHome)

    $sdkDir = Join-Path $script:ForgeHome 'sdk'
    $sdkmanager = Join-Path $sdkDir 'cmdline-tools\latest\bin\sdkmanager.bat'
    $platformDir = Join-Path $sdkDir 'platforms\android-34'
    $buildToolsDir = Join-Path $sdkDir 'build-tools\34.0.0'

    if ((Test-Path $platformDir) -and (Test-Path $buildToolsDir)) { return $sdkDir }

    Add-ForgeLog 'Step 3 of 3: getting the official Android tools from Google (one-time setup)...'

    if (-not (Test-Path $sdkmanager)) {
        $zip = Join-Path $script:ForgeHome 'cmdtools.zip'
        Invoke-ForgeDownload -Url $script:CmdToolsUrl -OutFile $zip -Label 'Android command-line tools'
        $tmp = Join-Path $script:ForgeHome 'cmdtools_tmp'
        Expand-ForgeZip -ZipPath $zip -Destination $tmp
        Remove-Item $zip -Force -ErrorAction SilentlyContinue

        $latest = Join-Path $sdkDir 'cmdline-tools\latest'
        if (Test-Path $latest) { Remove-Item $latest -Recurse -Force }
        New-Item -ItemType Directory -Path (Split-Path $latest -Parent) -Force | Out-Null
        Move-Item -Path (Join-Path $tmp 'cmdline-tools') -Destination $latest
        Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
    if (-not (Test-Path $sdkmanager)) { throw 'Android command-line tools could not be set up.' }

    $env:JAVA_HOME = $JavaHome
    $env:Path = (Join-Path $JavaHome 'bin') + ';' + $env:Path

    Add-ForgeLog 'Accepting Android licenses...'
    Invoke-UiPump
    $yes = @('y') * 40
    $null = ($yes | & $sdkmanager --licenses ("--sdk_root=" + $sdkDir) 2>&1)

    Add-ForgeLog 'Installing Android platform and build tools (about 300 MB)...'
    Invoke-UiPump
    $args2 = @(("--sdk_root=" + $sdkDir), 'platform-tools', $script:AndroidPlatform, $script:AndroidBuildTool)
    & $sdkmanager @args2 2>&1 | ForEach-Object {
        $t = "$_"
        if ($t -and ($t -notmatch '^\[\s*=*')) { Add-ForgeLog $t; Invoke-UiPump }
    }

    if (-not ((Test-Path $platformDir) -and (Test-Path $buildToolsDir))) {
        throw 'Android tools did not finish installing. Please press Build again to retry.'
    }
    Add-ForgeLog 'Android tools are ready.'
    return $sdkDir
}

function Ensure-ForgeTools {
    New-ForgeDirs
    $java = Ensure-Jdk
    Invoke-UiPump
    $gradle = Ensure-Gradle
    Invoke-UiPump
    $sdk = Ensure-AndroidSdk -JavaHome $java
    Invoke-UiPump
    return @{ JavaHome = $java; GradleBat = $gradle; SdkDir = $sdk }
}

# ---- Name helpers ----------------------------------------------------

function Get-ForgeSlug {
    param([string]$Name)
    $slug = ($Name.ToLowerInvariant() -replace '[^a-z0-9]', '')
    if ($slug.Length -gt 20) { $slug = $slug.Substring(0, 20) }
    if (-not $slug -or $slug[0] -match '[0-9]') { $slug = 'app' + $slug }
    return $slug
}

function Get-XmlEscaped {
    param([string]$Text)
    $t = $Text -replace '&', '&amp;'
    $t = $t -replace '<', '&lt;'
    $t = $t -replace '>', '&gt;'
    $t = $t -replace '"', '&quot;'
    $t = $t -replace "'", '&apos;'
    return $t
}

function Get-SafeFileName {
    param([string]$Name)
    $bad = [IO.Path]::GetInvalidFileNameChars() -join ''
    $pattern = '[' + [Regex]::Escape($bad) + ']'
    $n = ($Name -replace $pattern, '_').Trim()
    if (-not $n) { $n = 'MyApp' }
    return $n
}

function Write-ForgeTextFile {
    param([string]$Path, [string]$Content)
    $dir = Split-Path $Path -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [IO.File]::WriteAllText($Path, $Content, $utf8NoBom)
}

function Update-ForgeTokens {
    param([string]$Path, [hashtable]$Tokens)
    $text = [IO.File]::ReadAllText($Path)
    foreach ($k in $Tokens.Keys) { $text = $text.Replace($k, [string]$Tokens[$k]) }
    Write-ForgeTextFile -Path $Path -Content $text
}

# ---- Icon ------------------------------------------------------------

function Set-ForgeIcon {
    param([string]$IconPath, [string]$ResDir)
    try {
        Add-Type -AssemblyName System.Drawing
        $src = [System.Drawing.Image]::FromFile($IconPath)
        $sizes = @{ 'mipmap-mdpi' = 48; 'mipmap-hdpi' = 72; 'mipmap-xhdpi' = 96; 'mipmap-xxhdpi' = 144; 'mipmap-xxxhdpi' = 192 }
        foreach ($folder in $sizes.Keys) {
            $px = $sizes[$folder]
            $bmp = New-Object System.Drawing.Bitmap($px, $px)
            $g = [System.Drawing.Graphics]::FromImage($bmp)
            $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $g.DrawImage($src, 0, 0, $px, $px)
            $g.Dispose()
            $dest = Join-Path $ResDir $folder
            if (-not (Test-Path $dest)) { New-Item -ItemType Directory -Path $dest -Force | Out-Null }
            $bmp.Save((Join-Path $dest 'ic_launcher.png'), [System.Drawing.Imaging.ImageFormat]::Png)
            $bmp.Dispose()
        }
        $src.Dispose()
        Add-ForgeLog 'Custom icon applied.'
    } catch {
        Add-ForgeLog ('Could not use the chosen icon (' + $_.Exception.Message + '). Using the default icon instead.')
    }
}

# ---- Project generation ----------------------------------------------

function Set-ForgePackageLine {
    # Removes any existing "package ..." line from user code and puts the right one on top.
    param([string]$Code, [string]$PackageId, [bool]$IsJava)
    $clean = [Regex]::Replace($Code, '(?m)^\s*package\s+[\w\.]+\s*;?\s*\r?\n?', '')
    if ($IsJava) {
        return ('package ' + $PackageId + ";`r`n`r`n" + $clean)
    } else {
        return ('package ' + $PackageId + "`r`n`r`n" + $clean)
    }
}

function New-ForgeProject {
    param(
        [ValidateSet('Web', 'Kotlin', 'Java')] [string]$Type,
        [string]$AppName,
        [string]$Code,
        [string]$LayoutXml = '',
        [string]$IconPath = '',
        [string[]]$ExtraCodeFiles = @(),
        [string[]]$ExtraLayoutFiles = @(),
        [hashtable[]]$ExtraAssets = @()
    )

    New-ForgeDirs
    $slug = Get-ForgeSlug -Name $AppName
    $package = 'com.droidforge.' + $slug
    $projDir = Join-Path $script:WorkRoot $slug

    Add-ForgeLog ('Creating the Android project for "' + $AppName + '"...')
    Invoke-UiPump

    # Fresh source files every build, but keep the build/ cache so repeat builds are fast.
    $srcMain = Join-Path $projDir 'app\src\main'
    if (Test-Path $srcMain) { Remove-Item $srcMain -Recurse -Force }

    # 1) Shared skeleton
    Copy-Item -Path (Join-Path $script:TemplateDir 'shared\*') -Destination $projDir -Recurse -Force

    $resDir = Join-Path $srcMain 'res'
    $pkgDir = Join-Path $srcMain ('java\' + ($package -replace '\.', '\'))
    New-Item -ItemType Directory -Path $pkgDir -Force | Out-Null

    # Shared res files were copied to project root by the line above? No:
    # shared template already contains app\src\main\res, so it landed in place.

    # 2) Type-specific files
    if ($Type -eq 'Web') {
        $t = Join-Path $script:TemplateDir 'web'
        Copy-Item (Join-Path $t 'app-build.gradle') (Join-Path $projDir 'app\build.gradle') -Force
        Copy-Item (Join-Path $t 'AndroidManifest.xml') (Join-Path $srcMain 'AndroidManifest.xml') -Force

        $activity = [IO.File]::ReadAllText((Join-Path $t 'MainActivity.java'))
        Write-ForgeTextFile -Path (Join-Path $pkgDir 'MainActivity.java') -Content $activity.Replace('__PACKAGE__', $package)

        $html = $Code
        if ($html -notmatch '(?i)<\s*html') {
            $html = "<!DOCTYPE html>`n<html>`n<head>`n<meta charset=""utf-8"">`n<meta name=""viewport"" content=""width=device-width, initial-scale=1"">`n<title>" + (Get-XmlEscaped $AppName) + "</title>`n</head>`n<body>`n" + $Code + "`n</body>`n</html>"
        }
        Write-ForgeTextFile -Path (Join-Path $srcMain 'assets\index.html') -Content $html
    }
    else {
        $t = Join-Path $script:TemplateDir 'native'
        Copy-Item (Join-Path $t 'app-build.gradle') (Join-Path $projDir 'app\build.gradle') -Force
        Copy-Item (Join-Path $t 'AndroidManifest.xml') (Join-Path $srcMain 'AndroidManifest.xml') -Force
        Copy-Item (Join-Path $t 'themes.xml') (Join-Path $resDir 'values\themes.xml') -Force

        $layout = $LayoutXml
        if (-not $layout -or -not $layout.Trim()) {
            $layout = [IO.File]::ReadAllText((Join-Path $t 'activity_main_default.xml'))
        }
        Write-ForgeTextFile -Path (Join-Path $resDir 'layout\activity_main.xml') -Content $layout

        $isJava = ($Type -eq 'Java')
        $code2 = Set-ForgePackageLine -Code $Code -PackageId $package -IsJava $isJava
        if ($isJava) {
            Write-ForgeTextFile -Path (Join-Path $pkgDir 'MainActivity.java') -Content $code2
        } else {
            Write-ForgeTextFile -Path (Join-Path $pkgDir 'MainActivity.kt') -Content $code2
        }
    }

    # 2b) Extra files that were dragged in
    foreach ($a in $ExtraAssets) {
        $destA = Join-Path (Join-Path $srcMain 'assets') ($a.Rel -replace '/', '\')
        $dA = Split-Path $destA -Parent
        if (-not (Test-Path $dA)) { New-Item -ItemType Directory -Path $dA -Force | Out-Null }
        Copy-Item $a.Src $destA -Force
    }
    foreach ($lf in $ExtraLayoutFiles) {
        $layoutDir = Join-Path $resDir 'layout'
        if (-not (Test-Path $layoutDir)) { New-Item -ItemType Directory -Path $layoutDir -Force | Out-Null }
        Copy-Item $lf (Join-Path $layoutDir ([IO.Path]::GetFileName($lf))) -Force
    }
    foreach ($cf in $ExtraCodeFiles) {
        $isJavaFile = ([IO.Path]::GetExtension($cf).ToLowerInvariant() -eq '.java')
        $body = [IO.File]::ReadAllText($cf)
        $body = Set-ForgePackageLine -Code $body -PackageId $package -IsJava $isJavaFile
        Write-ForgeTextFile -Path (Join-Path $pkgDir ([IO.Path]::GetFileName($cf))) -Content $body
    }

    # 3) Fill in names everywhere
    Update-ForgeTokens -Path (Join-Path $projDir 'settings.gradle') -Tokens @{ '__SLUG__' = $slug }
    Update-ForgeTokens -Path (Join-Path $projDir 'app\build.gradle') -Tokens @{ '__PACKAGE__' = $package }
    Update-ForgeTokens -Path (Join-Path $resDir 'values\strings.xml') -Tokens @{ '__APP_NAME__' = (Get-XmlEscaped $AppName) }

    # 4) Icon
    if ($IconPath -and (Test-Path $IconPath)) {
        Set-ForgeIcon -IconPath $IconPath -ResDir $resDir
    }

    return $projDir
}

# ---- Building --------------------------------------------------------

function Invoke-LoggedProcess {
    param([string]$Exe, [string]$Arguments, [string]$WorkDir, [int]$TimeoutMinutes = 90)

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $Exe
    $psi.Arguments = $Arguments
    $psi.WorkingDirectory = $WorkDir
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi

    $lines = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList))
    $outEvent = Register-ObjectEvent -InputObject $proc -EventName OutputDataReceived -MessageData $lines -Action {
        if ($EventArgs.Data) { [void]$Event.MessageData.Add($EventArgs.Data) }
    }
    $errEvent = Register-ObjectEvent -InputObject $proc -EventName ErrorDataReceived -MessageData $lines -Action {
        if ($EventArgs.Data) { [void]$Event.MessageData.Add($EventArgs.Data) }
    }

    try {
        [void]$proc.Start()
        $proc.BeginOutputReadLine()
        $proc.BeginErrorReadLine()

        $deadline = (Get-Date).AddMinutes($TimeoutMinutes)
        while (-not $proc.HasExited) {
            while ($lines.Count -gt 0) {
                $l = $lines[0]; $lines.RemoveAt(0)
                if ("$l".Trim()) { Add-ForgeLog "$l" }
            }
            Invoke-UiPump
            Start-Sleep -Milliseconds 120
            if ((Get-Date) -gt $deadline) {
                try { $proc.Kill() } catch {}
                throw 'The build took too long and was stopped. Please try again.'
            }
        }
        Start-Sleep -Milliseconds 300
        while ($lines.Count -gt 0) {
            $l = $lines[0]; $lines.RemoveAt(0)
            if ("$l".Trim()) { Add-ForgeLog "$l" }
        }
        return $proc.ExitCode
    } finally {
        Unregister-Event -SourceIdentifier $outEvent.Name -ErrorAction SilentlyContinue
        Unregister-Event -SourceIdentifier $errEvent.Name -ErrorAction SilentlyContinue
        $proc.Dispose()
    }
}

function Build-ForgeApp {
    param(
        [ValidateSet('Web', 'Kotlin', 'Java')] [string]$Type,
        [string]$AppName,
        [string]$Code,
        [string]$LayoutXml = '',
        [string]$IconPath = '',
        [string[]]$ExtraCodeFiles = @(),
        [string[]]$ExtraLayoutFiles = @(),
        [hashtable[]]$ExtraAssets = @()
    )

    if (-not $AppName -or -not $AppName.Trim()) { throw 'Please type an app name first.' }
    if (-not $Code -or -not $Code.Trim()) { throw 'Please paste some code first.' }
    $AppName = $AppName.Trim()

    $tools = Ensure-ForgeTools

    $projDir = New-ForgeProject -Type $Type -AppName $AppName -Code $Code -LayoutXml $LayoutXml -IconPath $IconPath -ExtraCodeFiles $ExtraCodeFiles -ExtraLayoutFiles $ExtraLayoutFiles -ExtraAssets $ExtraAssets

    # Tell the project where the Android tools are
    $sdkProp = ($tools.SdkDir -replace '\\', '/') -replace ':', '\:'
    Write-ForgeTextFile -Path (Join-Path $projDir 'local.properties') -Content ('sdk.dir=' + $sdkProp)

    $env:JAVA_HOME = $tools.JavaHome
    $env:ANDROID_HOME = $tools.SdkDir
    $env:GRADLE_USER_HOME = Join-Path $script:ForgeHome 'gradle-cache'
    $env:Path = (Join-Path $tools.JavaHome 'bin') + ';' + $env:Path

    Add-ForgeLog 'Building your APK now... (first ever build downloads extra parts and takes 5-15 minutes; after that it is much faster)'
    Invoke-UiPump

    $cmdArgs = '/c ""' + $tools.GradleBat + '" assembleDebug --console=plain"'
    $exit = Invoke-LoggedProcess -Exe 'cmd.exe' -Arguments $cmdArgs -WorkDir $projDir

    if ($exit -ne 0) {
        throw 'The build failed. Scroll up in the log to the line that says "error" to see why. Most often it is a typo in the pasted code.'
    }

    $apk = Join-Path $projDir 'app\build\outputs\apk\debug\app-debug.apk'
    if (-not (Test-Path $apk)) { throw 'The build finished but the APK file was not found.' }

    if (-not (Test-Path $script:OutputDir)) { New-Item -ItemType Directory -Path $script:OutputDir -Force | Out-Null }
    $final = Join-Path $script:OutputDir ((Get-SafeFileName $AppName) + '.apk')
    Copy-Item $apk $final -Force

    $mb = [math]::Round((Get-Item $final).Length / 1MB, 1)
    Add-ForgeLog ('SUCCESS! Your app is ready: ' + $final + ' (' + $mb + ' MB)')
    return $final
}

# ---- Drag and drop: recognize what was dropped ------------------------

function Expand-ForgeDroppedZip {
    param([string]$ZipPath)
    $base = [IO.Path]::GetFileNameWithoutExtension($ZipPath)
    $dest = Join-Path (Join-Path $script:ForgeHome 'dropped') ($base + '_' + (Get-Random -Maximum 99999))
    Add-ForgeLog ('Unpacking ' + [IO.Path]::GetFileName($ZipPath) + ' ...')
    Invoke-UiPump
    Expand-ForgeZip -ZipPath $ZipPath -Destination $dest
    return $dest
}

function Find-AndroidProjectRoot {
    param([string]$Dir)
    $all = Get-ChildItem -Path $Dir -Recurse -Depth 3 -File -ErrorAction SilentlyContinue
    $settings = $all | Where-Object { $_.Name -eq 'settings.gradle' -or $_.Name -eq 'settings.gradle.kts' } |
        Sort-Object { $_.FullName.Length } | Select-Object -First 1
    if ($settings) { return $settings.DirectoryName }
    $wrapper = $all | Where-Object { $_.Name -eq 'gradlew.bat' -or $_.Name -eq 'gradlew' } |
        Sort-Object { $_.FullName.Length } | Select-Object -First 1
    if ($wrapper) { return $wrapper.DirectoryName }
    return $null
}

function Find-ProjectRootUpwards {
    # Starting at a folder, walk up a few levels looking for settings.gradle(.kts) or gradlew.
    param([string]$StartDir, [int]$MaxUp = 4)
    $d = $StartDir
    for ($i = 0; $i -le $MaxUp; $i++) {
        if (-not $d) { break }
        foreach ($n in @('settings.gradle', 'settings.gradle.kts', 'gradlew.bat', 'gradlew')) {
            if (Test-Path (Join-Path $d $n)) { return $d }
        }
        $parent = Split-Path $d -Parent
        if ((-not $parent) -or ($parent -eq $d)) { break }
        $d = $parent
    }
    return $null
}

function Test-AndroidModuleDir {
    # An app module folder has build.gradle(.kts) plus src\main\AndroidManifest.xml
    param([string]$Dir)
    if (-not $Dir) { return $false }
    $hasBuild = (Test-Path (Join-Path $Dir 'build.gradle')) -or (Test-Path (Join-Path $Dir 'build.gradle.kts'))
    $hasManifest = Test-Path (Join-Path $Dir 'src\main\AndroidManifest.xml')
    return ($hasBuild -and $hasManifest)
}

function New-ForgeProjectResult {
    param([string]$Root)
    Add-ForgeLog ('Recognized: a full Android project at ' + $Root)
    return @{ Kind = 'Project'; Root = $Root; Name = (Split-Path $Root -Leaf); Notes = @() }
}

function New-ForgeModuleResult {
    param([string]$ModuleDir)
    Add-ForgeLog ('Recognized: an Android app module (its .gradle/.kts files are there, but no project around it) at ' + $ModuleDir)
    $nm = Split-Path $ModuleDir -Leaf
    if ($nm -eq 'app') { $nm = Split-Path (Split-Path $ModuleDir -Parent) -Leaf }
    return @{ Kind = 'Module'; ModuleDir = $ModuleDir; Name = $nm; Notes = @('I will wrap this module in a fresh project and build it. If it relies on project-level files (like gradle/libs.versions.toml), drop the WHOLE project folder instead.') }
}

function Resolve-ForgeDrop {
    # Looks at whatever was dropped and decides what kind of app it is.
    param([string[]]$Paths)

    New-ForgeDirs
    $dirs = @()
    $looseFiles = @()
    foreach ($p in $Paths) {
        if (-not (Test-Path $p)) { continue }
        if ((Get-Item $p).PSIsContainer) { $dirs += $p }
        elseif ($p.ToLowerInvariant().EndsWith('.zip')) { $dirs += (Expand-ForgeDroppedZip -ZipPath $p) }
        else { $looseFiles += $p }
    }
    if (($dirs.Count -eq 0) -and ($looseFiles.Count -eq 0)) {
        throw 'Nothing usable was dropped.'
    }

    # 1) Is it a full Android project (folder or zip)?
    foreach ($d in $dirs) {
        $root = Find-AndroidProjectRoot -Dir $d
        if ($root) { return (New-ForgeProjectResult -Root $root) }
    }

    # 1b) Gradle files dropped on their own (.gradle / .kts / .pro / gradle.properties / libs.versions.toml):
    #     find the project they belong to by looking at their folder and the folders above it.
    foreach ($f in $looseFiles) {
        $n = [IO.Path]::GetFileName($f).ToLowerInvariant()
        $ext = [IO.Path]::GetExtension($f).ToLowerInvariant()
        $isGradleFile = ($n -in @('settings.gradle', 'settings.gradle.kts', 'gradlew', 'gradlew.bat', 'gradle.properties', 'libs.versions.toml', 'local.properties')) -or ($ext -in @('.gradle', '.kts', '.pro'))
        if ($isGradleFile) {
            $here = Split-Path $f -Parent
            $root = Find-ProjectRootUpwards -StartDir $here
            if ($root) { return (New-ForgeProjectResult -Root $root) }
            if (Test-AndroidModuleDir -Dir $here) { return (New-ForgeModuleResult -ModuleDir $here) }
        }
    }

    # 1c) A folder that is part of a project (e.g. "app", ".idea", "src"), or a bare app module
    foreach ($d in $dirs) {
        $leaf = (Split-Path $d -Leaf).ToLowerInvariant()
        $gradleFilesHere = @(Get-ChildItem -Path $d -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in @('.gradle', '.kts', '.pro') })
        if (($leaf -in @('.idea', 'gradle', 'app', 'src', 'main', 'java', 'kotlin', 'res')) -or ($gradleFilesHere.Count -gt 0)) {
            $root = Find-ProjectRootUpwards -StartDir $d
            if ($root) { return (New-ForgeProjectResult -Root $root) }
        }
        if (Test-AndroidModuleDir -Dir $d) { return (New-ForgeModuleResult -ModuleDir $d) }
        $moduleInside = Get-ChildItem -Path $d -Recurse -Depth 3 -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -eq 'build.gradle' -or $_.Name -eq 'build.gradle.kts' } |
            Where-Object { Test-AndroidModuleDir -Dir $_.DirectoryName } |
            Sort-Object { $_.FullName.Length } | Select-Object -First 1
        if ($moduleInside) { return (New-ForgeModuleResult -ModuleDir $moduleInside.DirectoryName) }
    }

    # 2) Collect individual files (also from plain folders)
    $cand = @()
    foreach ($f in $looseFiles) {
        $cand += @{ Src = $f; Rel = [IO.Path]::GetFileName($f); Ext = [IO.Path]::GetExtension($f).ToLowerInvariant(); Name = [IO.Path]::GetFileName($f).ToLowerInvariant() }
    }
    foreach ($d in $dirs) {
        $inner = Get-ChildItem -Path $d -Recurse -Depth 6 -File -ErrorAction SilentlyContinue
        foreach ($it in $inner) {
            if ($it.FullName -match '\\(\.git|\.idea|\.gradle|build|node_modules)\\') { continue }
            $rel = $it.FullName.Substring($d.Length).TrimStart('\', '/')
            $cand += @{ Src = $it.FullName; Rel = $rel; Ext = $it.Extension.ToLowerInvariant(); Name = $it.Name.ToLowerInvariant() }
        }
    }
    if ($cand.Count -eq 0) { throw 'I could not find any usable files in what you dropped.' }

    $notes = @()
    foreach ($c in $cand) {
        if ($c.Name -eq 'google-services.json') {
            $notes += 'google-services.json needs Firebase, which quick-build mode does not set up. It was skipped.'
        } elseif ($c.Ext -in @('.gradle', '.kts', '.pro', '.iml')) {
            $notes += ($c.Rel + ' is a Gradle/project file, but I could not find the project it belongs to (no settings.gradle, settings.gradle.kts or gradlew nearby). Drop the whole project folder or its .zip to build with it.')
        } elseif ($c.Name -eq 'androidmanifest.xml') {
            $notes += 'Your AndroidManifest.xml was skipped - quick mode uses its own. If your app needs special permissions, drop the whole project folder.'
        }
    }

    $html  = @($cand | Where-Object { $_.Ext -in @('.html', '.htm') })
    $codes = @($cand | Where-Object { $_.Ext -in @('.kt', '.java') })

    # 2a) Website app?
    if ($html.Count -gt 0) {
        $index = $html | Where-Object { $_.Name -eq 'index.html' } | Select-Object -First 1
        if (-not $index) { $index = $html[0] }
        $baseDir = Split-Path $index.Src -Parent
        $assets = @()
        foreach ($c in $cand) {
            if ($c.Src -eq $index.Src) { continue }
            if ($c.Ext -in @('.kt', '.java', '.gradle', '.kts', '.pro', '.iml')) { continue }
            if ($c.Name -in @('google-services.json', 'androidmanifest.xml')) { continue }
            if ($c.Src.StartsWith($baseDir, [StringComparison]::OrdinalIgnoreCase)) {
                $rel2 = $c.Src.Substring($baseDir.Length).TrimStart('\', '/')
                $assets += @{ Src = $c.Src; Rel = $rel2 }
            } else {
                $assets += @{ Src = $c.Src; Rel = [IO.Path]::GetFileName($c.Src) }
            }
        }
        Add-ForgeLog ('Recognized: a website app (' + $index.Rel + ' plus ' + $assets.Count + ' supporting file(s)).')
        return @{ Kind = 'Web'; IndexFile = $index.Src; Assets = $assets; Notes = $notes }
    }

    # 2b) Kotlin / Java app?
    if ($codes.Count -gt 0) {
        $main = $null
        foreach ($c in $codes) {
            if ([IO.File]::ReadAllText($c.Src) -match 'class\s+MainActivity') { $main = $c; break }
        }
        if (-not $main) { $main = $codes[0] }
        $extraCode = @()
        foreach ($c in $codes) { if ($c.Src -ne $main.Src) { $extraCode += $c.Src } }

        $layouts = @()
        foreach ($c in $cand) {
            if ($c.Ext -eq '.xml' -and $c.Name -ne 'androidmanifest.xml') {
                $txt = [IO.File]::ReadAllText($c.Src)
                if ($txt -match 'android:layout_') { $layouts += $c }
            }
        }
        $mainLayout = $layouts | Where-Object { $_.Name -eq 'activity_main.xml' } | Select-Object -First 1
        if ((-not $mainLayout) -and ($layouts.Count -gt 0)) { $mainLayout = $layouts[0] }
        $extraLayouts = @()
        foreach ($l in $layouts) { if ((-not $mainLayout) -or ($l.Src -ne $mainLayout.Src)) { $extraLayouts += $l.Src } }

        $assets = @()
        foreach ($c in $cand) {
            if ($c.Ext -eq '.json' -and $c.Name -ne 'google-services.json') {
                $assets += @{ Src = $c.Src; Rel = [IO.Path]::GetFileName($c.Src) }
            }
        }

        $lang = 'Java'
        if ([IO.Path]::GetExtension($main.Src).ToLowerInvariant() -eq '.kt') { $lang = 'Kotlin' }

        $mainLayoutPath = ''
        if ($mainLayout) { $mainLayoutPath = $mainLayout.Src }

        Add-ForgeLog ('Recognized: a native ' + $lang + ' app. Main code: ' + $main.Rel + '. Extra code files: ' + $extraCode.Count + '. Layouts: ' + $layouts.Count + '. Data files: ' + $assets.Count + '.')
        return @{ Kind = 'Native'; Lang = $lang; MainCode = $main.Src; ExtraCode = $extraCode; MainLayout = $mainLayoutPath; ExtraLayouts = $extraLayouts; Assets = $assets; Notes = $notes }
    }

    foreach ($n in $notes) { Add-ForgeLog ('Note: ' + $n) }
    throw 'I did not recognize these files. Drop website files (HTML/CSS/JS), Kotlin or Java files, or a whole Android project folder / .zip of it.'
}

# ---- Building a full dropped Android project --------------------------

function Build-ForgeAndroidProject {
    param([string]$Root, [string]$DisplayName)

    $tools = Ensure-ForgeTools

    $sdkProp = ($tools.SdkDir -replace '\\', '/') -replace ':', '\:'
    Write-ForgeTextFile -Path (Join-Path $Root 'local.properties') -Content ('sdk.dir=' + $sdkProp)

    $env:JAVA_HOME = $tools.JavaHome
    $env:ANDROID_HOME = $tools.SdkDir
    $env:GRADLE_USER_HOME = Join-Path $script:ForgeHome 'gradle-cache'
    $env:Path = (Join-Path $tools.JavaHome 'bin') + ';' + $env:Path

    $exe = Join-Path $Root 'gradlew.bat'
    if (Test-Path $exe) {
        Add-ForgeLog "Using the project's own Gradle wrapper."
    } else {
        $exe = $tools.GradleBat
    }

    Add-ForgeLog 'Building the dropped Android project... (its first build may download extra parts it needs)'
    Invoke-UiPump

    $cmdArgs = '/c ""' + $exe + '" assembleDebug --console=plain"'
    $exit = Invoke-LoggedProcess -Exe 'cmd.exe' -Arguments $cmdArgs -WorkDir $Root

    if ($exit -ne 0) {
        throw 'The build failed. Scroll up in the log to the first line containing "error". (If it mentions a Java version, the project may need a different Java than the built-in one.)'
    }

    $apks = Get-ChildItem -Path $Root -Recurse -Filter '*.apk' -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -match '\\build\\outputs\\apk\\' } |
        Sort-Object LastWriteTime -Descending
    $pick = $apks | Where-Object { $_.Name -match 'debug' } | Select-Object -First 1
    if (-not $pick) { $pick = $apks | Select-Object -First 1 }
    if (-not $pick) { throw 'The build finished but no APK file was found in the project.' }

    if (-not (Test-Path $script:OutputDir)) { New-Item -ItemType Directory -Path $script:OutputDir -Force | Out-Null }
    $final = Join-Path $script:OutputDir ((Get-SafeFileName $DisplayName) + '.apk')
    Copy-Item $pick.FullName $final -Force

    $mb = [math]::Round((Get-Item $final).Length / 1MB, 1)
    Add-ForgeLog ('SUCCESS! Your app is ready: ' + $final + ' (' + $mb + ' MB)')
    return $final
}

# ---- Building a bare app module (build.gradle.kts + src, but no project around it) ----

function Build-ForgeAndroidModule {
    param([string]$ModuleDir, [string]$DisplayName)

    New-ForgeDirs
    $slug = Get-ForgeSlug -Name $DisplayName
    $wrap = Join-Path $script:WorkRoot ('wrap_' + $slug)
    $appDir = Join-Path $wrap 'app'
    if (-not (Test-Path $appDir)) { New-Item -ItemType Directory -Path $appDir -Force | Out-Null }

    Add-ForgeLog 'Wrapping the module in a fresh project (copying its files)...'
    Invoke-UiPump

    # robocopy is built into Windows; it copies the module while skipping old build output
    & robocopy.exe $ModuleDir $appDir /E /XD build .gradle .idea /NFL /NDL /NJH /NJS /NP 2>&1 | Out-Null
    if ($LASTEXITCODE -ge 8) { throw ('Could not copy the module files (robocopy error ' + $LASTEXITCODE + ').') }

    # The module keeps its own build.gradle(.kts). We only add the project-level files around it.
    foreach ($stale in @('settings.gradle', 'settings.gradle.kts', 'local.properties')) {
        $sp = Join-Path $appDir $stale
        if (Test-Path $sp) { Remove-Item $sp -Force -ErrorAction SilentlyContinue }
    }

    $settings = @"
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
    plugins {
        id 'com.android.application' version '8.5.2'
        id 'com.android.library' version '8.5.2'
        id 'org.jetbrains.kotlin.android' version '1.9.24'
    }
}
dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
    }
}
rootProject.name = '$slug'
include ':app'
"@
    Write-ForgeTextFile -Path (Join-Path $wrap 'settings.gradle') -Content $settings
    Copy-Item (Join-Path $script:TemplateDir 'shared\gradle.properties') (Join-Path $wrap 'gradle.properties') -Force

    return (Build-ForgeAndroidProject -Root $wrap -DisplayName $DisplayName)
}
