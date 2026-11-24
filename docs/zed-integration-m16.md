# M16 — WyrmCoil Studio portable preview

The Studio package stages the pinned Windows x64 Zed application,
The Last Watch, the game SDK and source workspace, two precompiled
shader targets, and the optional WyrmCoil CLI and MCP server.

[Quick start](quick-start.md) · [Architecture](studio-architecture.md)

## Build the package

Use a Windows x64 Visual Studio developer PowerShell with desktop
C++ tools, the Windows SDK, Git, PowerShell 7.2+, Rust 1.95.0 MSVC
or newer for WyrmCoil, and Rust 1.98.1 MSVC for pinned Zed. The
build also needs a Vulkan SDK with matching `dxc.exe`,
`dxcompiler.dll` and `spirv-val.exe`. Shader Model 4.1 is published
with the Windows SDK's x64 `fxc.exe`.

Extract the pinned LiveKit release's Windows x64 archive. Pass the
directory containing `lib/webrtc.lib` and `LICENSE.md` to the builder.
[LiveKit WebRTC release](https://github.com/zed-industries/livekit-rust-sdks/releases/tag/webrtc-0001d84-4)

```powershell
./scripts/package-studio.ps1 -Output ./target/studio-preview -VulkanSdkBin $sdkBin -Fxc $fxc -WebRtc $webRtc
```

The output directory must be new. The script builds both programs,
publishes and validates shaders, stages the package, audits PE imports
and collects notices. It creates a binary ZIP, corresponding-source
ZIP and `SHA256SUMS`, then extracts and verifies every packaged file
in a new folder containing spaces. Cargo outputs remain outside the
distribution. The release manifest records the base commit, a source
inventory for the working-tree snapshot, the Zed pin and build inputs.
Manifest inventories are ordered and free of timestamps. Cross-machine
binary reproducibility is unmeasured.

## Deployment contract

Open the included Last Watch project and use the existing
**wyrmcoil: run game** action. Play Mode explicitly selects the hashed
game in the project's `release/` directory. Creator Mode uses the
game built by the established task in the project's `target/`
directory. Both enter the same child-process host and use the same
simulation, scene and renderer contracts. The game sends its own
validated scene artifact on the handshake. The package also archives
the scene produced offline by the same authoring function.

Zed is built with its existing patch stack on
`a246423a3b24a08e0d0c8574eab3a9de422747e0`. M16 adds zero upstream
Zed or GPUI source changes. Zed's existing Dev release channel
allows this build to coexist with installed Zed. The launcher passes
`--user-data-dir` and opens the included project and README. It uses
Windows PowerShell included with the OS. Studio's defaults suppress
automatic updates and telemetry in that dedicated profile.

The application embeds Zed's resources. The package also includes
the matching ConPTY DLL and x64 OpenConsole from pinned Zed's
upstream Windows distribution layout. It uses the Windows D3D11,
DXGI, D3DCompiler, ICU and UCRT system libraries. A hardware
graphics driver is required. Vulkan needs the driver-supplied loader,
Vulkan 1.3, Win32 external memory, keyed mutex and a LUID match with
the D3D11 adapter. The portable app's optional AMD AGS diagnostics
depend on the system supporting that feature. Shader Model 4.1 and
CPU pose preparation remain available through the established
D3D11 path.

The publisher compiles the four game preview SDSL-V programs.
It ships six SPIR-V stages and six DXBC stages. Skinning uses the
Vulkan-only program. The 2D viewport uses its existing D3D11 program.
The launcher verifies the manifest and shader files. The host also
checks the manifest digest, embedded source and published HLSL
identities, entry, profile, payload digest and bytecode structure
before passing bytes to GPU APIs. In Play Mode this path loads published
front-end output and bytecode without running SDSL-V compilation, DXC,
FXC, validation-layer SDK or shader cache. GPUI's own editor rendering
continues using Windows system graphics libraries.

## Redistribution and qualification

Keep the matching source ZIP and checksums adjacent to the binary
ZIP on release. The source ZIP holds the WyrmCoil snapshot and exact
upstream Zed source plus the ordered patch stack. Zed uses
GPL-3.0-or-later and GPUI uses Apache-2.0. The notices record the
Windows dependency graphs, native WebRTC, Microsoft ConPTY, bundled
fonts and icons, and the original KayKit CC0 attribution.
[Pinned Zed GPL text](https://github.com/zed-industries/zed/blob/a246423a3b24a08e0d0c8574eab3a9de422747e0/LICENSE-GPL) ·
[Studio notices template](../integrations/zed/studio/THIRD-PARTY-NOTICES.md)

The local candidate preserves the pinned editor's executable metadata
and embedded logo. Review those marks for public redistribution.
Zed distinguishes source licenses from rights to the logo and name.
[Software overview](https://zed.dev/software-overview) · [Zed brand guidance](https://zed.dev/brand)

The local package is a release candidate. Independent clean Windows
qualification, public release status and the exact verification results
are recorded separately from the build manifest.

The generated inventory covers 1,338 package entries from the locked
Windows Cargo graphs, including build dependencies. The 1,097 external
entries all declare license terms. For 92 entries the generator found
no separate notice file in the downloaded source package. Review those
entries against their pinned sources before redistribution. Upstream
Zed's embedded marks and the native dependency source links also
remain release-review items. No public release was posted.

## Local qualification

The packaged release-fast editor ran from a separate ZIP extraction
outside the repository on Windows 11 Pro x64 build 26300. The RTX 3070
used driver 32.0.16.1088. The test launched with a system-only PATH,
fresh user-data folders, and empty shader caches. Rust, Cargo, DXC,
the Vulkan SDK and Git were absent from the launch environment. This
developer workstation still had those tools installed, so the run
does not establish clean-machine qualification.

The live Vulkan preview showed six GPU-skinned actors. Keyboard and
mouse input possessed all three adventurers, queued and executed
Shield Bash, Backstab and Frost Bolt, froze the world while paused,
and let Vey recover the relic at tick 1,422. Restart returned to tick
zero. The inspector showed both suspended and active Dunewyrm frames.
The regular editor opened the included party policy source.
[Combat](media/studio-last-watch.jpg) · [Inspector](media/studio-dunewyrm.jpg) ·
[Rust brain source](media/studio-party-source.jpg)

The initial Vulkan mount took 240.57 ms. The Vulkan producer reported
352.15 ms to readiness, including 8.65 ms for shader artifacts.
The trace contains release SPIR-V and DXBC loads and zero DXC
invocations. This is one startup sample. Presentation FPS was
unmeasured. The first smoke run also exposed stock Zed's optional
Prettier/Node bootstrap when opening Markdown. The launcher now
disables Prettier in the fresh Studio profile.

The packaged CLI passed 54 assertions across 11 Last Watch sessions and
six replays. That report included both win and defeat. A separate
Creator run built the game from the extracted Rust sources with Alda's
health changed to 145 and Regroup utility to 0.85. The build task's
shell command published to the game's `target` directory and kept
the shipped release executable's SHA-256 unchanged. The stock task
picker listed both game tasks. The rebuilt preview displayed Alda at
145 health and its CLI replay passed all 54 assertions.

The forced D3D11 run used the batch launcher, showed six characters with
CPU-cached poses, and rendered defeat at tick 1,054 after the bundled
CLI's MCP client claimed a guest seat and issued movement orders.
Closing removed its local invitation and reaped the game. The native
Agent Panel run remained gated on workspace trust and sign-in.
The package keeps the opt-in setup and the M15 ACP workflow.

The final ZIP verified 2,090 files and 29 source art files. It measures
148,282,150 bytes compressed and 430,778,609 bytes extracted. All 12
GPU shader payload hashes match the prior Windows playthrough
candidate. Source, shader and package checksums are in their
respective manifests and the adjacent `SHA256SUMS`.

The final ZIP's batch launcher opened an extraction outside the
checkout on the same workstation. Vulkan and forced D3D11 both
rendered the six actors. The Vulkan trace measured a 199.60 ms game
mount and a 202.24 ms producer initialization. This is one sample
per stage. The final traces record zero shader compilation calls
on either backend. Deliberately corrupting a SPIR-V file in another
extraction made the launcher reject the package before opening
the editor. All qualification processes and capture sessions were
closed.

The root suite passed 432 tests, Last Watch passed nine, and the
real-process Game MCP test passed. The adapter passed 30 tests,
shader conformance passed 13, and the Vulkan and D3D11 hardware
suites passed two each. Guardhouse passed nine playtest assertions.
The release shader test published FXC and DXC outputs and confirmed
source mismatch, corrupt HLSL, wrong-target payload, missing file
and manifest corruption rejection. Rust formatting and whitespace
checks passed. `wyrmfmt` reported its existing eight findings.

## M17 handoff

Qualify the same binary ZIP on a separate Windows x64 machine with a
compatible GPU driver. Verify release-source availability alongside the
download and review the dependency notice inventory before posting.
Focus the next gameplay milestone on encounter pacing, command
readability and feedback during tactical pause.
