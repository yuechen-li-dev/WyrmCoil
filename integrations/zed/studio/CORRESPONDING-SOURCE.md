# Source for the Studio preview

Keep this package's matching `WyrmCoil-Studio-Preview-Source.zip` and
`SHA256SUMS` with the binary ZIP. The binary release manifest records
the exact source archive SHA-256 and both project revisions.

The source archive contains the WyrmCoil build tree, the exact upstream
Zed export, the ordered integration and GPUI patch stack, the adapter
source, and build provenance. WyrmCoil provenance includes the base commit
and a per-file SHA-256 inventory for working-tree changes. The published
game source and KayKit inputs also appear in the Play Mode workspace.

Run `WyrmCoil/scripts/package-studio.ps1` from a Git checkout of the
included WyrmCoil tree. Follow the preview build instructions at
`WyrmCoil/docs/zed-integration-m16.md` in the archive.
The build script fetches the pinned upstream Git revision, verifies it,
applies the packaged patches, copies the WyrmCoil adapter, and builds the
Windows executables. The included Zed export is a source reference.

The locked Cargo files pin external Rust dependencies. Native ConPTY is
identified by its versioned upstream release and corresponding source.
The native WebRTC binary is identified by its release tag and digest.
See the license inventory and M16 report for exact upstream locations.

- [Zed source at the integration pin](https://github.com/zed-industries/zed/tree/a246423a3b24a08e0d0c8574eab3a9de422747e0)
- [Windows Terminal at the ConPTY release](https://github.com/microsoft/terminal/tree/v1.25.1912.0)
- [LiveKit WebRTC release](https://github.com/zed-industries/livekit-rust-sdks/releases/tag/webrtc-0001d84-4)
- [LiveKit WebRTC build scripts](https://github.com/livekit/webrtc-build)
