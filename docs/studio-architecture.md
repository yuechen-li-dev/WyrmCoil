# WyrmCoil Studio architecture

The bundled editor is the pinned modified Zed Windows application.
Its existing command palette opens WyrmCoil Preview and runs the same
game host used during development. GPUI owns the window, input, editor UI,
and final composition. Studio adds launch configuration and packaging
around that integration.

Last Watch is an ordinary Cargo project. Its compiled executable starts
in a distinct child process and talks to WyrmCoil using the versioned
game protocol. Scene functions author typed documents in Rust. At
startup the game compiles and serializes its scene, and the host
validates it and imports referenced content from the project folder.
The release also contains the scene artifact produced from the same
authoring function.

The host owns fixed-step scheduling and rendering. Last Watch owns the
game rules, ownership transitions, and the Dunewyrm brains. Tactical
pause freezes combat while allowing party selection and command
queueing. An unpossessed party member uses its compiled Rust brain.
Human and MCP orders enter the same validation and queue path.

The release shader publisher validates SDSL-V, lowers it through VdMir
and emits HLSL. DXC produces Vulkan 1.3 SPIR-V and `spirv-val` checks it.
The Windows SDK FXC compiler produces SM 4.1 DXBC for the fallback.
The package records SHA-256 values for the source, emitted HLSL and
target artifacts. The packaged renderer verifies and consumes those
artifacts through the same GPUI viewport.

Vulkan evaluates skeletal deformation on the GPU and shares the
offscreen surface with GPUI through Win32 interop. D3D11 fallback
uses the editor device and the established CPU pose preparation path.
Both use CPU animation evaluation and compositing without live
pixel readback.

The optional stdio MCP server reaches a running preview through a
local scoped invitation. Zed and ACP handle model access. WyrmCoil
validates the seat, revision and gameplay command. The CLI also
launches independent game executables for fixed-tick Rust playtests
and deterministic replay, with JSON reports for inspection.

[Game and host architecture](architecture.md) ·
[Rendering qualification](zed-integration-m13.md) ·
[Dunewyrm party brains](zed-integration-m14.md) ·
[MCP contract](zed-integration-m15.md)
