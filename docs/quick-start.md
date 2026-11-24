# WyrmCoil Studio quick start

Get the Windows x64 Studio ZIP and `SHA256SUMS` from the same
[WyrmCoil release](https://github.com/yuechen-li-dev/wyrmcoil/releases).
For a local release candidate, use the files produced by
`scripts/package-studio.ps1`. Compare the recorded checksum with
`Get-FileHash -Algorithm SHA256 .\WyrmCoil-Studio-Windows-x64-Preview.zip`.

## Play The Last Watch

1. Extract the whole ZIP into a writable local folder, such as
   `Documents\WyrmCoil Studio`.
2. Double-click **Start-WyrmCoil.cmd**. The game project and its README
   open in the bundled editor. Studio uses its own user-data directory.
   If Zed shows its project-trust dialog, use **Stay in Restricted Mode**
   for Play Mode. Review the project before enabling Creator tasks or
   workspace MCP configuration.
3. Press **Ctrl+Shift+P**, type **wyrmcoil: run game**, and press **Enter**.
4. Choose a party member with **1**, **2** or **3**, then right click a
   tile or an enemy to add an order. **Space** toggles tactical pause.
   Press **I** repeatedly to see each character's Dunewyrm state.
5. Defeat the three guards and approach the relic. Use **wyrmcoil:
   restart game** to reset the encounter.

Use **WASD** or the wheel to position the camera. **Y** releases the
possessed adventurer to Dunewyrm. For the complete controls and ability
tips, see the [Last Watch README](../examples/games/last-watch/README.md).

Play Mode uses the included game and shaders. A 64-bit Windows 11 system
with a hardware D3D11 driver is the qualification target. Vulkan also
requires Vulkan 1.3, a LUID match with the editor's DXGI adapter,
`VK_KHR_external_memory_win32` and `VK_KHR_win32_keyed_mutex`.
The GPU driver supplies the Vulkan loader. The preview names the active
renderer and reports why it selected fallback. To force D3D11, close
Studio and run `Start-WyrmCoil.cmd -Direct3D11` in a terminal. D3D11 uses
Shader Model 4.1 and CPU-cached animation poses. Store logs under the
Studio profile in `%LOCALAPPDATA%\WyrmCoil\Studio`.

## Edit or playtest

Install Rust 1.95.0 or newer for the game and project CLI, Visual Studio
Build Tools with desktop C++ and a Windows SDK, and PowerShell 7.2 or
newer. Run `Start-WyrmCoil.cmd -Creator` to start in Creator Mode.
Change a normal Rust file, save, and run **Build Last Watch** from Zed's
task picker. Use **wyrmcoil: run game** to launch the successful build.
The build and test outputs go to the project's `target` directory.

Run **Playtest Last Watch** to run assertions through the same game
protocol. Open `target/playtests/report.json` for the observation and
replay evidence. A fresh Cargo build may need network access to obtain
dependencies. Source inspection and Play Mode use the files in the ZIP.

## Invite an LLM player

Close Studio, then run `Start-WyrmCoil.cmd -McpSession last-watch`.
Merge `.zed/settings.game-mcp.example.json` into `.zed/settings.json`
in the game folder. Studio puts its bundled `wyrmcoil` command on the
editor's PATH. Sign in to a Zed agent or an ACP agent through the
provider's usual interface. Ask it to inspect the battle, claim a seat,
possess Merrit and play. Releasing her returns control to her
Dunewyrm brain. Use Zed's normal approval controls for mutations.
[MCP workflow, permissions and verified client paths](zed-integration-m15.md)
