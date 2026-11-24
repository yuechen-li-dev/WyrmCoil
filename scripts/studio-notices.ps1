# The package build calls this for the three locked Windows Cargo graphs.
function Export-StudioNotices($Graphs, [string]$LicenseRoot) {
    $seen = @{}
    $inventory = foreach ($graph in $Graphs) {
        Push-Location -LiteralPath $graph.root
        try {
            $json = & cargo metadata --locked --filter-platform x86_64-pc-windows-msvc --format-version 1
            if ($LASTEXITCODE -ne 0) { throw "Could not resolve licensing graph in $($graph.root)." }
            $metadata = ($json -join "`n") | ConvertFrom-Json -Depth 100
        } finally {
            Pop-Location
        }
        $by_id = @{}
        $nodes = @{}
        foreach ($crate in $metadata.packages) { $by_id[$crate.id] = $crate }
        foreach ($node in $metadata.resolve.nodes) { $nodes[$node.id] = $node }
        $pending = [Collections.Generic.Queue[string]]::new()
        $workspace = $metadata.packages | Where-Object { $_.id -in $metadata.workspace_members }
        foreach ($name in $graph.packages) {
            $starts = @($workspace | Where-Object name -eq $name)
            if ($starts.Count -ne 1) { throw "Cannot identify license graph root $name." }
            $pending.Enqueue($starts[0].id)
        }
        $visited = [Collections.Generic.HashSet[string]]::new()
        while ($pending.Count) {
            $id = $pending.Dequeue()
            if (!$visited.Add($id)) { continue }
            foreach ($dependency in $nodes[$id].deps) {
                if ($dependency.dep_kinds | Where-Object kind -ne 'dev') {
                    $pending.Enqueue($dependency.pkg)
                }
            }
            $crate = $by_id[$id]
            $declared = [string]$crate.license
            $key = "$($crate.name)@$($crate.version)"
            if ($crate.source) { $key += " $($crate.source)" }
            if ($seen.ContainsKey($key)) { continue }
            $seen[$key] = $true
            $files = [Collections.Generic.List[string]]::new()
            $directory = Split-Path -Parent $crate.manifest_path
            if ($crate.license_file) {
                $explicit = Join-Path $directory $crate.license_file
                if (!(Test-Path -LiteralPath $explicit -PathType Leaf)) { throw "Missing declared license for $key." }
                $files.Add((Get-Item -LiteralPath $explicit).FullName)
            }
            if (!$crate.source) {
                $reference = 'Project or upstream tree (see the corresponding-source snapshot)'
            } else {
                do {
                    Get-ChildItem -LiteralPath $directory -File | Where-Object {
                        $_.Name -match '^(LICENSE|COPYING|NOTICE|COPYRIGHT|UNLICENSE)(\.|-|_|$)'
                    } | ForEach-Object { $files.Add($_.FullName) }
                    if (Test-Path -LiteralPath (Join-Path $directory 'LICENSES') -PathType Container) {
                        Get-ChildItem -LiteralPath (Join-Path $directory 'LICENSES') -File -Recurse |
                            ForEach-Object { $files.Add($_.FullName) }
                    }
                    $at_root = Test-Path -LiteralPath (Join-Path $directory '.git')
                    $checkout = $directory -like '*[\\/]git[\\/]checkouts[\\/]*' -or $directory -match '[\\/]git[\\/]checkouts[\\/]'
                    $directory = Split-Path -Parent $directory
                } while (!$files.Count -and $crate.source.StartsWith('git+') -and $checkout -and !$at_root)
                $reference = if ($crate.source.StartsWith('registry+')) {
                    "https://crates.io/crates/$($crate.name)/$($crate.version)"
                } else { $crate.source }
            }
            $notices = @()
            if ($files.Count) {
                $hash = [Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($key))
                $folder = "cargo/$($crate.name)-$($crate.version)-$([Convert]::ToHexString($hash).Substring(0,8))"
                New-Item -ItemType Directory -Path (Join-Path $LicenseRoot $folder) -Force | Out-Null
                $ordinal = 0
                $notices = foreach ($file in $files | Sort-Object -Unique) {
                    $ordinal += 1
                    $relative = "$folder/$ordinal-$(Split-Path -Leaf $file)"
                    Copy-Item -LiteralPath $file -Destination (Join-Path $LicenseRoot $relative)
                    $relative
                }
            }
            [ordered]@{
                crate = $crate.name
                version = $crate.version
                declared_license = $declared
                origin = $reference
                notice_files = @($notices)
            }
        }
    }
    $sorted = @($inventory | Sort-Object { $_.crate }, { $_.version }, { $_.origin } -CaseSensitive)
    ConvertTo-Json -InputObject $sorted -Depth 5 |
        Set-Content -LiteralPath (Join-Path $LicenseRoot 'cargo-inventory.json') -Encoding utf8NoBOM
}
