#Requires -Version 7.2
param(
    [Parameter(Mandatory)][string]$Output,
    [Parameter(Mandatory)][string]$VulkanSdkBin,
    [Parameter(Mandatory)][string]$Fxc,
    [Parameter(Mandatory)][string]$WebRtc,
    [ValidatePattern('^[A-Za-z0-9.-]+$')][string]$Version = '0.1.0-preview.1'
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
. "$PSScriptRoot/studio-notices.ps1"
Add-Type -AssemblyName System.IO.Compression.FileSystem

function Get-Sha([string]$Path) {
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Copy-Required([string]$Source, [string]$Destination) {
    if (!(Test-Path -LiteralPath $Source -PathType Leaf)) { throw "Required file is missing: $Source" }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Destination) | Out-Null
    Copy-Item -LiteralPath $Source -Destination $Destination
}

function Get-Inventory([string]$Root) {
    $paths = [string[]]@(Get-ChildItem -LiteralPath $Root -Force -Recurse -File | ForEach-Object {
        [IO.Path]::GetRelativePath($Root, $_.FullName).Replace('\', '/')
    })
    [Array]::Sort($paths, [StringComparer]::Ordinal)
    foreach ($relative in $paths) {
        $file = Get-Item -LiteralPath (Join-Path $Root $relative)
        [ordered]@{ path = $relative; bytes = $file.Length; sha256 = Get-Sha $file.FullName }
    }
}

function Save-Json($Value, [string]$Path) {
    ConvertTo-Json -InputObject $Value -Depth 15 | Set-Content -LiteralPath $Path -Encoding utf8NoBOM
}

function New-Zip([string]$Directory, [string]$Zip) {
    $archive = [IO.Compression.ZipFile]::Open($Zip, [IO.Compression.ZipArchiveMode]::Create)
    try {
        $files = [string[]]@(Get-ChildItem -LiteralPath $Directory -Force -File -Recurse |
            ForEach-Object FullName)
        [Array]::Sort($files, [StringComparer]::Ordinal)
        foreach ($file in $files) {
            $relative = [IO.Path]::GetRelativePath($Directory, $file).Replace('\', '/')
            $entry = $archive.CreateEntry($relative, [IO.Compression.CompressionLevel]::Optimal)
            $entry.LastWriteTime = [DateTimeOffset]::new(2000, 1, 1, 0, 0, 0, [TimeSpan]::Zero)
            $input_stream = [IO.File]::OpenRead($file)
            try {
                $entry_stream = $entry.Open()
                try { $input_stream.CopyTo($entry_stream) } finally { $entry_stream.Dispose() }
            } finally {
                $input_stream.Dispose()
            }
        }
    } finally {
        $archive.Dispose()
    }
}

$repo = Split-Path -Parent $PSScriptRoot
$zed = Join-Path $repo 'vendor/zed'
$project = 'examples/games/last-watch'
$studio = Join-Path $repo 'integrations/zed/studio'
$output_root = [IO.Path]::GetFullPath($Output)
$sdk = (Resolve-Path -LiteralPath $VulkanSdkBin).Path
$fxc_path = (Resolve-Path -LiteralPath $Fxc).Path
$env:LK_CUSTOM_WEBRTC = (Resolve-Path -LiteralPath $WebRtc).Path
$webrtc_library = Join-Path $env:LK_CUSTOM_WEBRTC 'lib/webrtc.lib'
$sdk_version = Split-Path -Leaf (Split-Path -Parent $sdk)
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64' -or
    $env:VSCMD_ARG_TGT_ARCH -ne 'x64') {
    throw 'Run the builder from a Windows x64 Visual Studio developer PowerShell.'
}
$null = Get-Command cargo, git, dumpbin.exe
foreach ($input_file in "$sdk/dxc.exe", "$sdk/dxcompiler.dll", "$sdk/spirv-val.exe",
    "$env:LK_CUSTOM_WEBRTC/LICENSE.md", $webrtc_library) {
    if (!(Test-Path -LiteralPath $input_file -PathType Leaf)) { throw "Missing build input $input_file." }
}
if (Test-Path -LiteralPath $output_root) { throw "Output directory already exists: $output_root" }
New-Item -ItemType Directory -Path $output_root | Out-Null
$stage = Join-Path $output_root 'WyrmCoil Studio'
$work = Join-Path $output_root 'build-inputs'
$source = Join-Path $work 'corresponding-source'
$licenses = Join-Path $stage 'licenses'
New-Item -ItemType Directory -Path $stage,$work,$source,$licenses | Out-Null

Push-Location -LiteralPath $repo
try {
    $commit = (git rev-parse HEAD).Trim()
    $dirty = @(git status --porcelain).Count -gt 0
    $env:CARGO_PROFILE_RELEASE_FAST_DEBUG = '0'
    $env:CARGO_TARGET_DIR = $null
    $env:ZED_UPDATE_EXPLANATION = 'Use a WyrmCoil Studio preview ZIP to update this build.'
    Write-Host 'Building the pinned release-fast editor and CLI.'
    & "$PSScriptRoot/build-zed.ps1" -Profile release-fast
    $zed_commit = (git -C $zed rev-parse HEAD).Trim()
    Push-Location -LiteralPath $zed
    try { $zed_toolchain = (rustc -Vv) -join [char]10 } finally { Pop-Location }

    Write-Host 'Building Last Watch and the WyrmCoil CLI.'
    $cargo_dir = Join-Path $repo 'target/studio-build'
    $saved_flags = $env:RUSTFLAGS
    try {
        $env:RUSTFLAGS = '-C target-feature=+crt-static'
        cargo build --release --locked --target-dir $cargo_dir --bin wyrmcoil
        cargo build --release --locked --target-dir $cargo_dir --manifest-path "$project/Cargo.toml" --bin last-watch
    } finally {
        $env:RUSTFLAGS = $saved_flags
    }
    $cli = Join-Path $cargo_dir 'release/wyrmcoil.exe'
    $game = Join-Path $cargo_dir 'release/last-watch.exe'

    Write-Host 'Publishing the release shaders and scene.'
    & $cli shader-publish "$stage/shaders" "$sdk/dxc.exe" $fxc_path "$sdk/spirv-val.exe"
    $game_stage = Join-Path $stage "workspace/$project/release"
    New-Item -ItemType Directory -Path $game_stage -Force | Out-Null
    & $game --publish-scene "$game_stage/scene.toml"
    Copy-Required $game "$game_stage/last-watch.exe"
    Copy-Required $cli "$stage/bin/wyrmcoil.exe"

    Write-Host 'Staging source and checking editor resources.'
    $source_paths = @(git -c core.quotepath=false ls-files --cached --others --exclude-standard)
    foreach ($file in $source_paths | Sort-Object -Unique -CaseSensitive) {
        if ($file -notmatch '^(Cargo\.(toml|lock)|LICENSE|README\.md|AGENTS\.md|\.gitignore|\.gitattributes)$|^(src|examples|tests|integrations|tools|docs|primer|scripts)/') {
            continue
        }
        Copy-Required (Join-Path $repo $file) (Join-Path $stage "workspace/$file")
        Copy-Required (Join-Path $repo $file) (Join-Path $source "WyrmCoil/$file")
    }
    Copy-Required "$studio/README.md" "$stage/README.md"
    Copy-Required "$studio/Start-WyrmCoil.cmd" "$stage/Start-WyrmCoil.cmd"
    Copy-Required "$studio/Launch-WyrmCoil.ps1" "$stage/Launch-WyrmCoil.ps1"
    Set-Content -LiteralPath "$stage/VERSION" -Value $Version -Encoding ascii
    $editor_output = Join-Path $zed 'target/release-fast'
    Copy-Required "$editor_output/zed.exe" "$stage/app/Zed.exe"
    Copy-Required "$editor_output/cli.exe" "$stage/app/bin/zed.exe"
    Copy-Required "$editor_output/conpty.dll" "$stage/app/conpty.dll"
    Copy-Required "$editor_output/OpenConsole.exe" "$stage/app/x64/OpenConsole.exe"

    $conpty = Get-ChildItem -LiteralPath (Join-Path $editor_output 'build') -Directory -Filter 'zed-*' |
        ForEach-Object { Join-Path $_.FullName 'out/conpty' } |
        Where-Object {
            (Test-Path -LiteralPath "$_/Microsoft.Windows.Console.ConPTY.nuspec" -PathType Leaf) -and
            (Get-Sha "$_/runtimes/win-x64/native/conpty.dll") -eq (Get-Sha "$stage/app/conpty.dll") -and
            (Get-Sha "$_/build/native/runtimes/x64/OpenConsole.exe") -eq (Get-Sha "$stage/app/x64/OpenConsole.exe")
        } | Select-Object -First 1
    if (!$conpty) { throw 'No pinned ConPTY NuGet metadata matched the packaged binaries.' }
    Copy-Required "$conpty/Microsoft.Windows.Console.ConPTY.nuspec" "$licenses/ConPTY.nuspec"
    Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/microsoft/terminal/v1.25.1912.0/LICENSE' -OutFile "$licenses/ConPTY-MIT.txt"
    Copy-Required "$env:LK_CUSTOM_WEBRTC/LICENSE.md" "$licenses/WebRTC-LICENSE.md"
    Copy-Required "$repo/LICENSE" "$licenses/WyrmCoil-MIT.txt"
    Copy-Required "$zed/LICENSE-GPL" "$licenses/Zed-GPL-3.0.txt"
    Copy-Required "$zed/LICENSE-APACHE" "$licenses/GPUI-Apache-2.0.txt"
    Copy-Required "$zed/assets/themes/LICENSES" "$licenses/Zed-themes.txt"
    Copy-Required "$zed/assets/icons/LICENSES" "$licenses/Zed-icons.txt"
    Copy-Required "$zed/assets/fonts/lilex/OFL.txt" "$licenses/Lilex-OFL.txt"
    Copy-Required "$zed/assets/fonts/ibm-plex-sans/license.txt" "$licenses/IBM-Plex-OFL.txt"
    Copy-Required "$repo/$project/ASSET_LICENSES.md" "$licenses/ASSET_LICENSES.md"
    Copy-Required "$studio/THIRD-PARTY-NOTICES.md" "$licenses/THIRD-PARTY-NOTICES.md"
    Copy-Required "$studio/CORRESPONDING-SOURCE.md" "$source/CORRESPONDING-SOURCE.md"
    Export-StudioNotices @(
        @{ root = $zed; packages = @('zed', 'cli') }
        @{ root = $repo; packages = @('wyrmcoil') }
        @{ root = (Join-Path $repo $project); packages = @('last-watch') }
    ) $licenses

    $runtime_imports = [ordered]@{}
    foreach ($file in 'app/Zed.exe','app/bin/zed.exe','app/conpty.dll','app/x64/OpenConsole.exe',
        'bin/wyrmcoil.exe',"workspace/$project/release/last-watch.exe") {
        $imports = @(dumpbin.exe /nologo /dependents "$stage/$file" | ForEach-Object {
            if ($_ -match '^\s+([a-zA-Z0-9_.-]+\.dll)\s*$') { $Matches[1].ToLowerInvariant() }
        } | Sort-Object -Unique)
        if (!$imports.Count) { throw "No PE dependencies were identified for $file." }
        foreach ($import in $imports) {
            if ($import -match '^(api|ext)-ms-win-') { continue }
            if (!(Test-Path -LiteralPath (Join-Path "$env:SystemRoot/System32" $import)) -or
                $import -match '^(msvcp\d+|vcruntime\d+|dxcompiler|dxil|vulkan-1)') {
                throw "Unqualified static runtime import $import in $file."
            }
        }
        $runtime_imports[$file] = $imports
    }

    $build_info = [ordered]@{
        wyrmcoil_commit = $commit
        working_tree_snapshot = $dirty
        zed_commit = $zed_commit
        game_rustc = (rustc -Vv) -join [char]10
        zed_rustc = $zed_toolchain
        zed_profile = 'release-fast'
        zed_profile_overrides = @{ debug = 0 }
        game_profile = 'release'
        game_and_cli_rustflags = '-C target-feature=+crt-static'
        windows_sdk = $env:WindowsSDKVersion.TrimEnd('\')
        msvc = $env:VCToolsVersion.TrimEnd('\')
        vulkan_sdk = $sdk_version
        webrtc_library_sha256 = Get-Sha $webrtc_library
        project_source_manifest_sha256 = ''
    }
    $source_files = @(Get-Inventory "$source/WyrmCoil")
    Save-Json $source_files "$source/source-inventory.json"
    $build_info.project_source_manifest_sha256 = Get-Sha "$source/source-inventory.json"
    Save-Json $build_info "$source/build-provenance.json"
    git -C $zed archive --format=zip --prefix=zed/ -o "$source/zed-upstream.zip" $zed_commit
    $source_zip = Join-Path $output_root 'WyrmCoil-Studio-Preview-Source.zip'
    New-Zip $source $source_zip
    $source_hash = Get-Sha $source_zip
    Copy-Required "$source/CORRESPONDING-SOURCE.md" "$licenses/CORRESPONDING-SOURCE.md"

    $asset_inventory = @(Get-Inventory "$stage/workspace/$project/assets")
    if (!$asset_inventory.Count) { throw 'No Last Watch assets were staged.' }
    Save-Json $asset_inventory "$game_stage/assets.json"
    $game_hash = Get-Sha "$game_stage/last-watch.exe"
    $scene_hash = Get-Sha "$game_stage/scene.toml"
    $asset_hash = Get-Sha "$game_stage/assets.json"
    $content = [Text.Encoding]::UTF8.GetBytes((@($game_hash, $scene_hash, $asset_hash) -join [char]10))
    $game_content = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($content)).ToLowerInvariant()
    $manifest = [ordered]@{
        schema = 1
        version = $Version
        platform = 'windows-x64'
        provenance = $build_info
        game_protocol = 1
        game_executable_sha256 = $game_hash
        game_content_sha256 = $game_content
        scene_artifact_sha256 = $scene_hash
        asset_manifest_sha256 = $asset_hash
        shader_manifest_sha256 = Get-Sha "$stage/shaders/release-manifest.json"
        corresponding_source = @{ name = (Split-Path -Leaf $source_zip); sha256 = $source_hash }
        graphics_backends = @('Vulkan 1.3 + Win32 external memory/keyed mutex', 'D3D11 SM 4.1')
        runtime_requirements = @('64-bit Windows with system D3D11, DXGI, D3DCompiler 47, ICU and UCRT',
            'Compatible graphics driver. Vulkan additionally needs the driver-supplied Vulkan loader.')
        pe_imports = $runtime_imports
        files = @(Get-Inventory $stage)
    }
    Save-Json $manifest "$stage/release-manifest.json"
    Get-Sha "$stage/release-manifest.json" | Set-Content "$stage/release-manifest.sha256" -Encoding ascii
    $zip = Join-Path $output_root 'WyrmCoil-Studio-Windows-x64-Preview.zip'
    New-Zip $stage $zip
    $zip_hash = Get-Sha $zip
    @("$zip_hash  $(Split-Path -Leaf $zip)", "$source_hash  $(Split-Path -Leaf $source_zip)") |
        Set-Content (Join-Path $output_root 'SHA256SUMS') -Encoding ascii

    Write-Host 'Extracting and verifying every release file.'
    $extracted = Join-Path $output_root 'Extracted Studio Preview'
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $extracted)
    $expected = @(Get-Inventory $stage)
    $actual = @(Get-Inventory $extracted)
    if ($expected.Count -ne $actual.Count) { throw 'Extracted file count differs from the staged package.' }
    for ($index = 0; $index -lt $expected.Count; $index++) {
        if ($expected[$index].path -cne $actual[$index].path -or
            $expected[$index].sha256 -cne $actual[$index].sha256) {
            throw "Archive verification failed at $($expected[$index].path)."
        }
    }
    $unpacked = ($expected | ForEach-Object { $_.bytes } | Measure-Object -Sum).Sum
    $release_report = [ordered]@{
        archive = Split-Path -Leaf $zip
        sha256 = $zip_hash
        archive_bytes = (Get-Item -LiteralPath $zip).Length
        uncompressed_bytes = $unpacked
        archive_to_uncompressed_ratio = (Get-Item -LiteralPath $zip).Length / $unpacked
        files_verified = $actual.Count
        assets = $asset_inventory.Count
        asset_bytes = ($asset_inventory | ForEach-Object { $_.bytes } | Measure-Object -Sum).Sum
        release_manifest_sha256 = Get-Sha "$stage/release-manifest.json"
        corresponding_source = $manifest.corresponding_source
        independent_machine_qualification = 'pending'
    }
    Save-Json $release_report "$output_root/release-report.json"
    Write-Host "Verified $($actual.Count) files in $zip"
} finally {
    Pop-Location
}
