#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$WebView2Sdk,
    [switch]$SmokeTest
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path "$PSScriptRoot\..\..").Path
$sdk = (Resolve-Path -LiteralPath $WebView2Sdk).Path
$version = (Select-String '^VERSION_NAME=(.+)$' "$repo\composeApp\Configuration\DesktopVersion.properties").Matches[0].Groups[1].Value
$filename = "Nuvio-Windows-x64-$version-portable"
$output = "$repo\composeApp\build\compose\portable"
$zip = Join-Path $output "$filename.zip"
$launcher = $null
$webProcesses = @()
$previousSmokeUrl = $env:NUVIO_DESKTOP_SMOKE_PLAYER_URL
$work = Join-Path ([IO.Path]::GetTempPath()) "nuvio-portable-$([Guid]::NewGuid())"

Push-Location $repo
try {
    New-Item -ItemType Directory -Path $work, $output -Force | Out-Null
    $properties = Join-Path $repo 'local.properties'
    if (-not (Test-Path -LiteralPath $properties)) {
        New-Item -ItemType File -Path $properties | Out-Null
    }
    $gradleArgs = @(
        ':composeApp:createReleaseDistributable', '--configure-on-demand',
        '--no-configuration-cache', '--no-daemon', '--stacktrace',
        "-Pnuvio.webview2.dir=$sdk", '-Pcompose.desktop.packaging.checkJdkVendor=false'
    )
    & .\gradlew.bat @gradleArgs
    if ($LASTEXITCODE -ne 0) { throw "Gradle failed with exit code $LASTEXITCODE." }

    $appImage = "$repo\composeApp\build\compose\binaries\main-release\app\Nuvio"
    $stage = Join-Path $work $filename
    Copy-Item -LiteralPath $appImage -Destination $stage -Recurse
    $appJar = Get-ChildItem "$stage\app" -Filter 'composeApp-desktop-*.jar' | Select-Object -First 1
    if (-not $appJar) { throw 'The packaged desktop JAR is missing.' }
    if ($env:NUVIO_SUPABASE_URL -and $env:NUVIO_SUPABASE_ANON_KEY) {
        $jar = [IO.Compression.ZipFile]::OpenRead($appJar.FullName)
        try {
            $entry = $jar.GetEntry('com/nuvio/app/core/network/SupabaseConfig.class')
            if (-not $entry) { throw 'The packaged sign-in configuration is missing.' }
            $reader = [IO.StreamReader]::new($entry.Open(), [Text.Encoding]::Latin1)
            try {
                $config = $reader.ReadToEnd()
                if (-not $config.Contains($env:NUVIO_SUPABASE_URL) -or -not $config.Contains($env:NUVIO_SUPABASE_ANON_KEY)) {
                    throw 'The packaged sign-in configuration does not match the build configuration.'
                }
            } finally {
                $reader.Dispose()
            }
        } finally {
            $jar.Dispose()
        }
    }
    $entries = & jar tf $appJar.FullName
    if ($LASTEXITCODE -ne 0) { throw 'Could not inspect the packaged desktop JAR.' }
    foreach ($entry in 'player_bridge.dll', 'libmpv-2.dll', 'WebView2Loader.dll', 'vcruntime140.dll', 'msvcp140.dll', 'nuvio_engine.dll', 'runtime-files.txt') {
        if ($entries -notcontains "native/windows/$entry") { throw "Missing native runtime file: $entry" }
    }
    foreach ($file in "$stage\Nuvio.exe", "$stage\runtime\bin\server\jvm.dll") {
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "Missing application image file: $file" }
    }

    # Fixed version x64 from Microsoft's WebView2 download page.
    $cabUrl = 'https://msedge.sf.dl.delivery.mp.microsoft.com/filestreamingservice/files/fb04cb1e-4719-4b6d-adbd-c0733f160944/Microsoft.WebView2.FixedVersionRuntime.158.0.4370.61.x64.cab'
    $cab = Join-Path $work 'webview2.cab'
    $unpacked = Join-Path $work 'webview2'
    New-Item -ItemType Directory -Path $unpacked | Out-Null
    & curl.exe --fail --silent --show-error --location --retry 3 --output $cab $cabUrl
    if ($LASTEXITCODE -ne 0) { throw 'The WebView2 download failed.' }
    if ((Get-FileHash $cab -Algorithm SHA256).Hash -ne '46f5d06fa2d0709513f0e92df5ece1d95acd22b2748bb17385bd35e8b0514567') {
        throw 'The WebView2 download failed SHA-256 verification.'
    }
    & expand.exe $cab '-F:*' $unpacked | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Could not extract the fixed WebView2 runtime.' }
    $browser = Get-ChildItem $unpacked -Recurse -Filter 'msedgewebview2.exe' | Select-Object -First 1
    if (-not $browser) { throw 'The fixed WebView2 executable is missing.' }
    $signature = Get-AuthenticodeSignature -LiteralPath $browser.FullName
    if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'CN=Microsoft Corporation(?:,|$)') {
        throw 'The bundled WebView2 executable has an unexpected signature.'
    }
    Move-Item -LiteralPath $browser.DirectoryName -Destination "$stage\WebView2"
    New-Item -ItemType File -Path "$stage\nuvio-portable.marker" | Out-Null
    Copy-Item LICENSE "$stage\LICENSE.txt"
    @'
NUVIO PORTABLE — Windows 10/11 x64

Extraé el ZIP completo a una carpeta local donde puedas escribir y abrí Nuvio.exe.
En Windows 10, usá una carpeta de una unidad NTFS. WebView2 requiere una unidad
local, no una ruta de red. Java y WebView2 se incluyen en el ZIP.

Nuvio crea Data junto al ejecutable para guardar perfiles, ajustes y descargas.
Cerrá Nuvio antes de mover la carpeta completa. Si actualizás, extraé el nuevo ZIP
en otra carpeta y copiá Data desde la versión anterior.
'@ | Set-Content -Encoding utf8 -LiteralPath "$stage\LEEME.txt"

    $archive = Join-Path $work "$filename.zip"
    [IO.Compression.ZipFile]::CreateFromDirectory($stage, $archive, [IO.Compression.CompressionLevel]::Fastest, $true)

    if ($SmokeTest) {
        # Test the distributable from a new path with spaces and a separate working directory.
        $extract = Join-Path $work 'Another location'
        [IO.Compression.ZipFile]::ExtractToDirectory($archive, $extract)
        $relocated = Join-Path $extract $filename
        $exe = Join-Path $relocated 'Nuvio.exe'
        $fixedBrowser = Join-Path $relocated 'WebView2\msedgewebview2.exe'
        $fixture = (Resolve-Path 'testFixtures/subtitles/video.mp4').Path
        $env:NUVIO_DESKTOP_SMOKE_PLAYER_URL = ([Uri]::new($fixture)).AbsoluteUri
        $stdout = Join-Path $work 'nuvio-stdout.log'
        $stderr = Join-Path $work 'nuvio-stderr.log'
        $launcher = Start-Process -FilePath $exe -WorkingDirectory $work -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
        $deadline = [DateTime]::UtcNow.AddSeconds(90)
        do {
            Start-Sleep -Seconds 2
            $launcher.Refresh()
            if ($launcher.HasExited) { throw "Nuvio exited during startup with code $($launcher.ExitCode)." }
            $window = Get-Process -Name Nuvio -ErrorAction SilentlyContinue |
                Where-Object { $_.Path -eq $exe -and $_.MainWindowTitle -eq 'Nuvio Player Smoke' }
            $webProcesses = @(Get-Process -Name msedgewebview2 -ErrorAction SilentlyContinue |
                Where-Object { $_.Path -eq $fixedBrowser })
        } until (($window -and $webProcesses.Count) -or [DateTime]::UtcNow -ge $deadline)
        if (-not $window) { throw 'The relocated application did not show the Nuvio window.' }
        if (-not $webProcesses.Count) { throw 'Nuvio did not start the bundled WebView2 runtime.' }
        if (-not (Test-Path -LiteralPath "$relocated\Data\WebView2" -PathType Container)) {
            throw 'WebView2 data was not created alongside the relocated application.'
        }
        Write-Host 'Verified the relocated Nuvio player window, bundled WebView2, and portable data directory.'
    }

    Move-Item -LiteralPath $archive -Destination $zip -Force
    "$((Get-FileHash $zip -Algorithm SHA256).Hash.ToLowerInvariant())  $filename.zip" |
        Set-Content -LiteralPath "$zip.sha256" -Encoding ascii
    Write-Host "Portable ZIP: $zip"
} catch {
    if ($stdout -and (Test-Path -LiteralPath $stdout)) { Get-Content -LiteralPath $stdout -Tail 40 }
    if ($stderr -and (Test-Path -LiteralPath $stderr)) { Get-Content -LiteralPath $stderr -Tail 40 }
    throw
} finally {
    $env:NUVIO_DESKTOP_SMOKE_PLAYER_URL = $previousSmokeUrl
    if ($launcher -and -not $launcher.HasExited) {
        $null = $launcher.CloseMainWindow()
        if (-not $launcher.WaitForExit(5000)) { Stop-Process -Id $launcher.Id -ErrorAction SilentlyContinue }
    }
    $webProcesses | Stop-Process -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    Pop-Location
}
