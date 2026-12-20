# =====================================================================
#  DroidForge - paste code or drop files, get an Android app (APK)
#  Start this with "Start DroidForge.bat" (double-click it).
# =====================================================================

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

. (Join-Path $PSScriptRoot 'Engine.ps1')

# ---------------- Example code shown in the boxes ----------------

$ExampleWeb = @'
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>My First App</title>
<style>
  body { font-family: sans-serif; text-align: center; padding-top: 80px;
         background: linear-gradient(160deg, #0f2027, #2c5364); color: white; }
  h1 { font-size: 2em; }
  button { font-size: 1.3em; padding: 14px 28px; border: none; border-radius: 12px;
           background: #10b981; color: white; }
</style>
</head>
<body>
  <h1>Hello! This is my app.</h1>
  <p id="msg">Tap the button below.</p>
  <button onclick="tap()">Tap me</button>
  <script>
    var taps = 0;
    function tap() {
      taps = taps + 1;
      document.getElementById('msg').innerText = 'You tapped ' + taps + ' times!';
    }
  </script>
</body>
</html>
'@

$ExampleKotlin = @'
// Paste your MainActivity Kotlin code here.
// (The "package" line is handled for you automatically.)

import android.os.Bundle
import android.widget.Button
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity

class MainActivity : AppCompatActivity() {

    private var taps = 0

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        val text = findViewById<TextView>(R.id.textView)
        val button = findViewById<Button>(R.id.button)

        button.setOnClickListener {
            taps++
            text.text = "You tapped $taps times!"
        }
    }
}
'@

$ExampleJava = @'
// Paste your MainActivity Java code here.
// (The "package" line is handled for you automatically.)

import android.os.Bundle;
import android.widget.Button;
import android.widget.TextView;
import androidx.appcompat.app.AppCompatActivity;

public class MainActivity extends AppCompatActivity {

    private int taps = 0;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        setContentView(R.layout.activity_main);

        final TextView text = findViewById(R.id.textView);
        Button button = findViewById(R.id.button);

        button.setOnClickListener(v -> {
            taps++;
            text.setText("You tapped " + taps + " times!");
        });
    }
}
'@

$ExampleLayout = @'
<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:orientation="vertical"
    android:gravity="center"
    android:padding="24dp">

    <TextView
        android:id="@+id/textView"
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:text="Hello! Your app is working."
        android:textSize="22sp" />

    <Button
        android:id="@+id/button"
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:layout_marginTop="16dp"
        android:text="Tap me" />

</LinearLayout>
'@

$AllExamples = @($ExampleWeb, $ExampleKotlin, $ExampleJava)

# ---------------- Colors and fonts ----------------

$ColBg        = [System.Drawing.Color]::FromArgb(245, 247, 250)
$ColHeader    = [System.Drawing.Color]::FromArgb(22, 33, 62)
$ColAccent    = [System.Drawing.Color]::FromArgb(16, 185, 129)
$ColDropBg    = [System.Drawing.Color]::FromArgb(236, 253, 245)
$ColDropHover = [System.Drawing.Color]::FromArgb(209, 250, 229)
$ColText      = [System.Drawing.Color]::FromArgb(30, 41, 59)
$ColSubtle    = [System.Drawing.Color]::FromArgb(100, 116, 139)
$FontUi       = New-Object System.Drawing.Font('Segoe UI', 9.5)
$FontUiBold   = New-Object System.Drawing.Font('Segoe UI', 9.5, [System.Drawing.FontStyle]::Bold)
$FontCode     = New-Object System.Drawing.Font('Consolas', 10)

# ---------------- The window ----------------

$form = New-Object System.Windows.Forms.Form
$form.Text = 'DroidForge - turn code into an Android app'
$form.ClientSize = New-Object System.Drawing.Size(1000, 782)
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox = $false
$form.StartPosition = 'CenterScreen'
$form.BackColor = $ColBg
$form.Font = $FontUi

# Header
$header = New-Object System.Windows.Forms.Panel
$header.SetBounds(0, 0, 1000, 62)
$header.BackColor = $ColHeader
$form.Controls.Add($header)

$title = New-Object System.Windows.Forms.Label
$title.Text = 'DroidForge'
$title.Font = New-Object System.Drawing.Font('Segoe UI', 16, [System.Drawing.FontStyle]::Bold)
$title.ForeColor = [System.Drawing.Color]::White
$title.AutoSize = $true
$title.Location = New-Object System.Drawing.Point(20, 12)
$header.Controls.Add($title)

$subtitle = New-Object System.Windows.Forms.Label
$subtitle.Text = 'Drop files or paste code  ->  get an Android app (APK)'
$subtitle.ForeColor = [System.Drawing.Color]::FromArgb(170, 190, 220)
$subtitle.AutoSize = $true
$subtitle.Location = New-Object System.Drawing.Point(180, 22)
$header.Controls.Add($subtitle)

# ---- DROP ZONE (top, full width) ----

$dropPanel = New-Object System.Windows.Forms.Panel
$dropPanel.SetBounds(20, 72, 960, 86)
$dropPanel.BackColor = $ColDropBg
$dropPanel.BorderStyle = 'FixedSingle'
$form.Controls.Add($dropPanel)

$dropTitle = New-Object System.Windows.Forms.Label
$dropTitle.Text = 'DRAG && DROP HERE  -  a project folder, a .zip, or files'
$dropTitle.Font = New-Object System.Drawing.Font('Segoe UI', 12, [System.Drawing.FontStyle]::Bold)
$dropTitle.ForeColor = [System.Drawing.Color]::FromArgb(6, 95, 70)
$dropTitle.TextAlign = 'MiddleCenter'
$dropTitle.SetBounds(0, 10, 958, 30)
$dropPanel.Controls.Add($dropTitle)

$dropSub = New-Object System.Windows.Forms.Label
$dropSub.Text = ".kt  .java  .kts  .gradle  .pro  .html  .css  .js  .xml  .json  -  I recognize what they are and build the app automatically.`nDropping works anywhere on this window."
$dropSub.ForeColor = $ColText
$dropSub.TextAlign = 'MiddleCenter'
$dropSub.SetBounds(0, 40, 958, 40)
$dropPanel.Controls.Add($dropSub)

function New-Label { param($Text, $X, $Y, [bool]$Bold = $false, $Color = $null)
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $Text; $l.AutoSize = $true
    $l.Location = New-Object System.Drawing.Point($X, $Y)
    if ($Bold) { $l.Font = $FontUiBold }
    if ($Color) { $l.ForeColor = $Color } else { $l.ForeColor = $ColText }
    $form.Controls.Add($l)
    return $l
}

# ---- Left column: settings ----

[void](New-Label 'STEP 1  -  Name your app' 20 170 $true)
$nameBox = New-Object System.Windows.Forms.TextBox
$nameBox.SetBounds(20, 192, 290, 26)
$nameBox.Text = 'My First App'
$form.Controls.Add($nameBox)

[void](New-Label 'STEP 2  -  What kind of code?' 20 232 $true)
$radioWeb = New-Object System.Windows.Forms.RadioButton
$radioWeb.Text = 'Website code  (HTML / CSS / JavaScript)'
$radioWeb.SetBounds(20, 254, 300, 22); $radioWeb.Checked = $true
$radioKotlin = New-Object System.Windows.Forms.RadioButton
$radioKotlin.Text = 'Android code  (Kotlin)'
$radioKotlin.SetBounds(20, 278, 300, 22)
$radioJava = New-Object System.Windows.Forms.RadioButton
$radioJava.Text = 'Android code  (Java)'
$radioJava.SetBounds(20, 302, 300, 22)
$form.Controls.AddRange(@($radioWeb, $radioKotlin, $radioJava))

[void](New-Label 'STEP 3  -  App icon (optional)' 20 340 $true)
$iconBtn = New-Object System.Windows.Forms.Button
$iconBtn.Text = 'Choose a PNG picture...'
$iconBtn.SetBounds(20, 362, 170, 28)
$form.Controls.Add($iconBtn)
$iconLabel = New-Object System.Windows.Forms.Label
$iconLabel.Text = 'using default icon'
$iconLabel.ForeColor = $ColSubtle
$iconLabel.SetBounds(196, 368, 130, 20)
$form.Controls.Add($iconLabel)
$script:IconPath = ''

[void](New-Label 'STEP 4' 20 404 $true)
$buildBtn = New-Object System.Windows.Forms.Button
$buildBtn.Text = 'BUILD MY APP'
$buildBtn.SetBounds(20, 426, 290, 52)
$buildBtn.BackColor = $ColAccent
$buildBtn.ForeColor = [System.Drawing.Color]::White
$buildBtn.FlatStyle = 'Flat'
$buildBtn.Font = New-Object System.Drawing.Font('Segoe UI', 12, [System.Drawing.FontStyle]::Bold)
$form.Controls.Add($buildBtn)

$openBtn = New-Object System.Windows.Forms.Button
$openBtn.Text = 'Open folder with my finished apps'
$openBtn.SetBounds(20, 488, 290, 30)
$form.Controls.Add($openBtn)

$helpLabel = New-Object System.Windows.Forms.Label
$helpLabel.Text = "To install: copy the .apk to your phone`n(USB / Drive / send to yourself on`nWhatsApp or email) and tap it there.`n`nFirst ever build: one-time 10-15 min`ntool download. Later: 1-2 minutes."
$helpLabel.ForeColor = $ColSubtle
$helpLabel.SetBounds(20, 530, 300, 100)
$form.Controls.Add($helpLabel)

# ---- Right side: code boxes ----

[void](New-Label 'Your code (an example is already filled in - just press BUILD to try it)' 340 170 $true)
$codeBox = New-Object System.Windows.Forms.TextBox
$codeBox.Multiline = $true
$codeBox.ScrollBars = 'Both'
$codeBox.WordWrap = $false
$codeBox.AcceptsTab = $true
$codeBox.AcceptsReturn = $true
$codeBox.Font = $FontCode
$codeBox.SetBounds(340, 192, 640, 438)
$codeBox.MaxLength = 20000000
$codeBox.Text = $ExampleWeb
$form.Controls.Add($codeBox)

$layoutLabel = New-Label 'Screen layout XML (optional - leave as it is if unsure)' 340 488 $true
$layoutBox = New-Object System.Windows.Forms.TextBox
$layoutBox.Multiline = $true
$layoutBox.ScrollBars = 'Both'
$layoutBox.WordWrap = $false
$layoutBox.AcceptsTab = $true
$layoutBox.Font = $FontCode
$layoutBox.SetBounds(340, 510, 640, 120)
$layoutBox.MaxLength = 20000000
$layoutBox.Text = $ExampleLayout
$form.Controls.Add($layoutBox)

# ---- Progress log ----

[void](New-Label 'Progress' 20 642 $true)
$logBox = New-Object System.Windows.Forms.TextBox
$logBox.Multiline = $true
$logBox.ReadOnly = $true
$logBox.ScrollBars = 'Vertical'
$logBox.Font = New-Object System.Drawing.Font('Consolas', 9)
$logBox.BackColor = [System.Drawing.Color]::FromArgb(15, 23, 42)
$logBox.ForeColor = [System.Drawing.Color]::FromArgb(134, 239, 172)
$logBox.MaxLength = 50000000
$logBox.SetBounds(20, 664, 960, 104)
$form.Controls.Add($logBox)

# ---------------- Wiring ----------------

Set-ForgeLogSink {
    param($line)
    $logBox.AppendText($line + [Environment]::NewLine)
    [System.Windows.Forms.Application]::DoEvents()
}
Set-ForgeUiPump { [System.Windows.Forms.Application]::DoEvents() }

function Update-Mode {
    $isWeb = $radioWeb.Checked
    $layoutLabel.Visible = -not $isWeb
    $layoutBox.Visible = -not $isWeb
    if ($isWeb) { $codeBox.Height = 438 } else { $codeBox.Height = 288 }

    # Swap the example only if the user has not typed their own code yet
    $current = $codeBox.Text.Trim()
    $isExample = $false
    if (-not $current) { $isExample = $true }
    foreach ($ex in $AllExamples) { if ($current -eq $ex.Trim()) { $isExample = $true } }
    if ($isExample) {
        if ($radioWeb.Checked) { $codeBox.Text = $ExampleWeb }
        elseif ($radioKotlin.Checked) { $codeBox.Text = $ExampleKotlin }
        else { $codeBox.Text = $ExampleJava }
    }
}
$radioWeb.Add_CheckedChanged({ if ($radioWeb.Checked) { Update-Mode } })
$radioKotlin.Add_CheckedChanged({ if ($radioKotlin.Checked) { Update-Mode } })
$radioJava.Add_CheckedChanged({ if ($radioJava.Checked) { Update-Mode } })

$iconBtn.Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Filter = 'PNG pictures (*.png)|*.png'
    $dlg.Title = 'Choose a square PNG picture for your app icon'
    if ($dlg.ShowDialog() -eq 'OK') {
        $script:IconPath = $dlg.FileName
        $iconLabel.Text = [IO.Path]::GetFileName($dlg.FileName)
    }
})

$openBtn.Add_Click({
    if (-not (Test-Path $script:OutputDir)) { New-Item -ItemType Directory -Path $script:OutputDir -Force | Out-Null }
    Start-Process explorer.exe ('"' + $script:OutputDir + '"')
})

$script:Busy = $false

function Invoke-ForgeGuiTask {
    param([scriptblock]$Work)
    if ($script:Busy) { return }
    $script:Busy = $true
    $controls = @($buildBtn, $nameBox, $codeBox, $layoutBox, $radioWeb, $radioKotlin, $radioJava, $iconBtn)
    foreach ($c in $controls) { $c.Enabled = $false }
    $buildBtn.Text = 'BUILDING...'
    $dropTitle.Text = 'BUILDING... please wait'
    try {
        $apk = & $Work
        if ($apk) {
            [void][System.Windows.Forms.MessageBox]::Show(
                ("Your app is ready!`n`n" + $apk + "`n`nCopy this file to your phone and tap it to install."),
                'DroidForge - Success', 'OK', 'Information')
            Start-Process explorer.exe ('/select,"' + $apk + '"')
        }
    }
    catch {
        Add-ForgeLog ('PROBLEM: ' + $_.Exception.Message)
        [void][System.Windows.Forms.MessageBox]::Show(
            ("Something went wrong:`n`n" + $_.Exception.Message + "`n`nThe progress box at the bottom has more details."),
            'DroidForge - Problem', 'OK', 'Warning')
    }
    finally {
        foreach ($c in $controls) { $c.Enabled = $true }
        $buildBtn.Text = 'BUILD MY APP'
        $dropTitle.Text = 'DRAG && DROP HERE  -  a project folder, a .zip, or files'
        $dropPanel.BackColor = $ColDropBg
        $script:Busy = $false
    }
}

$buildBtn.Add_Click({
    Invoke-ForgeGuiTask {
        $type = 'Web'
        if ($radioKotlin.Checked) { $type = 'Kotlin' }
        if ($radioJava.Checked)   { $type = 'Java' }
        $layoutText = ''
        if ($type -ne 'Web') { $layoutText = $layoutBox.Text }
        Build-ForgeApp -Type $type -AppName $nameBox.Text -Code $codeBox.Text -LayoutXml $layoutText -IconPath $script:IconPath
    }
})

# ---------------- Drag and drop ----------------

function Get-NiceNameFromPath {
    param([string]$Path)
    $b = [IO.Path]::GetFileNameWithoutExtension($Path)
    $n = ($b -replace '[-_]+', ' ').Trim()
    if (-not $n) { $n = 'My App' }
    return $n
}

function Start-ForgeDropBuild {
    param([string[]]$Paths)
    Invoke-ForgeGuiTask {
        Add-ForgeLog ('You dropped ' + $Paths.Count + ' item(s). Looking at what they are...')
        $res = Resolve-ForgeDrop -Paths $Paths
        foreach ($note in $res.Notes) { Add-ForgeLog ('Note: ' + $note) }

        # Pick a sensible app name if the user has not typed one
        if (($nameBox.Text.Trim() -eq '') -or ($nameBox.Text -eq 'My First App')) {
            if ($res.ContainsKey('Name') -and $res.Name) { $nameBox.Text = (Get-NiceNameFromPath $res.Name) }
            else { $nameBox.Text = (Get-NiceNameFromPath $Paths[0]) }
        }

        if ($res.Kind -eq 'Project') {
            return Build-ForgeAndroidProject -Root $res.Root -DisplayName $nameBox.Text
        }
        elseif ($res.Kind -eq 'Module') {
            return Build-ForgeAndroidModule -ModuleDir $res.ModuleDir -DisplayName $nameBox.Text
        }
        elseif ($res.Kind -eq 'Web') {
            $radioWeb.Checked = $true
            $codeBox.Text = [IO.File]::ReadAllText($res.IndexFile)
            [System.Windows.Forms.Application]::DoEvents()
            return Build-ForgeApp -Type 'Web' -AppName $nameBox.Text -Code $codeBox.Text -IconPath $script:IconPath -ExtraAssets $res.Assets
        }
        else {
            if ($res.Lang -eq 'Kotlin') { $radioKotlin.Checked = $true } else { $radioJava.Checked = $true }
            $codeBox.Text = [IO.File]::ReadAllText($res.MainCode)
            if ($res.MainLayout) { $layoutBox.Text = [IO.File]::ReadAllText($res.MainLayout) }
            [System.Windows.Forms.Application]::DoEvents()
            return Build-ForgeApp -Type $res.Lang -AppName $nameBox.Text -Code $codeBox.Text -LayoutXml $layoutBox.Text -IconPath $script:IconPath -ExtraCodeFiles $res.ExtraCode -ExtraLayoutFiles $res.ExtraLayouts -ExtraAssets $res.Assets
        }
    }
}

$onDragEnter = {
    param($sender, $e)
    if ((-not $script:Busy) -and $e.Data.GetDataPresent([System.Windows.Forms.DataFormats]::FileDrop)) {
        $e.Effect = [System.Windows.Forms.DragDropEffects]::Copy
        $dropPanel.BackColor = $ColDropHover
    } else {
        $e.Effect = [System.Windows.Forms.DragDropEffects]::None
    }
}
$onDragLeave = {
    param($sender, $e)
    $dropPanel.BackColor = $ColDropBg
}
$onDragDrop = {
    param($sender, $e)
    $dropPanel.BackColor = $ColDropBg
    if ($script:Busy) { return }
    $paths = @($e.Data.GetData([System.Windows.Forms.DataFormats]::FileDrop))
    if ($paths.Count -gt 0) { Start-ForgeDropBuild -Paths $paths }
}

foreach ($dropTarget in @($form, $header, $dropPanel, $dropTitle, $dropSub, $codeBox, $layoutBox, $logBox)) {
    $dropTarget.AllowDrop = $true
    $dropTarget.Add_DragEnter($onDragEnter)
    $dropTarget.Add_DragLeave($onDragLeave)
    $dropTarget.Add_DragDrop($onDragDrop)
}

# ---------------- Start ----------------

Update-Mode
Add-ForgeLog 'Welcome to DroidForge!'
Add-ForgeLog 'Fastest way: drag and drop your project folder, a .zip, or your code files onto the green area at the top.'
Add-ForgeLog 'Or: type an app name, paste code (or keep the example), then press BUILD MY APP.'
Add-ForgeLog 'The very first build sets up the free Android tools automatically - please be patient once.'

[void]$form.ShowDialog()
