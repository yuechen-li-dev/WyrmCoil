param(
    [switch]$Creator,
    [switch]$Direct3D11,
    [switch]$Diagnostic,
    [ValidatePattern('^[A-Za-z0-9-]{1,40}$')]
    [string]$McpSession
)

$ErrorActionPreference = 'Stop'

try {
    $root = [IO.Path]::GetFullPath($PSScriptRoot)
    $project = Join-Path $root 'workspace/examples/games/last-watch'
    $editor = Join-Path $root 'app/Zed.exe'
    $game = Join-Path $project 'release/last-watch.exe'
    $manifest = Join-Path $root 'release-manifest.json'
    $expected = (Get-Content -LiteralPath (Join-Path $root 'release-manifest.sha256') -Raw).Trim()
    if ((Get-FileHash -LiteralPath $manifest -Algorithm SHA256).Hash -ne $expected) {
        throw 'The Studio release manifest failed SHA-256 verification. Extract the original ZIP again.'
    }
    $release = Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json
    if ($release.schema -ne 1 -or $release.platform -ne 'windows-x64') {
        throw 'This launcher requires a Windows x64 Studio manifest with schema 1.'
    }
    $required = @('app/Zed.exe', 'app/conpty.dll', 'app/x64/OpenConsole.exe',
        'bin/wyrmcoil.exe', 'workspace/examples/games/last-watch/README.md',
        'workspace/examples/games/last-watch/release/last-watch.exe')
    foreach ($entry in $release.files) {
        if ($entry.path -in $required -or $entry.path -like 'shaders/*') {
            $full = Join-Path $root $entry.path
            if (!(Test-Path -LiteralPath $full -PathType Leaf) -or
                (Get-FileHash -LiteralPath $full -Algorithm SHA256).Hash -ne $entry.sha256) {
                throw "Missing or corrupt package file '$($entry.path)'. Extract the original ZIP again."
            }
            $required = @($required | Where-Object { $_ -ne $entry.path })
        }
    }
    if ($required.Count) {
        throw "Release manifest is missing required package files: $($required -join ', ')."
    }

    # The editor's supported data-dir option isolates settings, history and extensions.
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $key = ([BitConverter]::ToString($sha.ComputeHash(
            [Text.Encoding]::UTF8.GetBytes($root.ToUpperInvariant())))).Replace('-', '').Substring(0, 20)
    } finally {
        $sha.Dispose()
    }
    $profile = Join-Path $env:LOCALAPPDATA "WyrmCoil/Studio/$key"
    New-Item -ItemType Directory -Path (Join-Path $profile 'config') -Force | Out-Null
    $settings = Join-Path $profile 'config/settings.json'
    if (!(Test-Path -LiteralPath $settings)) {
        '{"auto_update":false,"telemetry":{"diagnostics":false,"metrics":false},"prettier":{"allowed":false}}' |
            Set-Content -LiteralPath $settings -Encoding ASCII
    }

    $env:WYRMCOIL_RELEASE_SHADERS = Join-Path $root 'shaders'
    $env:WYRMCOIL_STUDIO_GAME = if (!$Creator) { $game } else { $null }
    $env:WYRMCOIL_GAME_MCP = if ($McpSession) { $McpSession } else { $null }
    $env:WYRMCOIL_GRAPHICS_BACKEND = if ($Direct3D11) { 'd3d11' } else { $null }
    $env:Path = "$(Join-Path $root 'bin');$env:Path"
    $welcome = Join-Path $project 'README.md'
    $arguments = @('--foreground', '--user-data-dir', ('"{0}"' -f $profile),
        ('"{0}"' -f $project), ('"{0}"' -f $welcome))
    $launch = @{ FilePath = $editor; ArgumentList = $arguments
        WorkingDirectory = (Join-Path $root 'app'); PassThru = $true }
    if ($Diagnostic) {
        $env:WYRMCOIL_VULKAN_STARTUP = '1'
        $launch.RedirectStandardError = Join-Path $profile 'startup-trace.log'
        $launch.RedirectStandardOutput = Join-Path $profile 'startup-output.log'
    }
    $process = Start-Process @launch
    if ($process.WaitForExit(4000)) {
        throw "Studio exited during startup ($($process.ExitCode)). Check the GPU driver and $profile/logs/Zed.log."
    }
    Write-Host "Studio started. Open the command palette and run 'wyrmcoil: run game'."
} catch {
    Write-Error $_ -ErrorAction Continue
    exit 1
}
