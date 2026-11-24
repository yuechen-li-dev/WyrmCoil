# WyrmCoil Studio

WyrmCoil is a Rust game engine hosted inside Zed. Games are ordinary Rust
projects, characters run compiled autonomous AI, and humans and LLMs can
play together. This preview includes **The Last Watch**, a tactical encounter
with three adventurers, three guards and a relic to recover.

![The Last Watch in the packaged preview](workspace/docs/media/studio-last-watch.jpg)

## Play

1. Extract the ZIP into a writable local folder. Double-click
   **Start-WyrmCoil.cmd**.
2. In the editor, press **Ctrl+Shift+P** and run **wyrmcoil: run game**.
3. The game starts paused. Queue an order, then press **Space** to start
   combat. Defeat the watch and send an adventurer to the relic.

| Input | Action |
|---|---|
| **1**, **2**, **3** or left click a party member | Possess an adventurer |
| Right click a tile or enemy | Queue a move or attack |
| **Q**, **E**, **R** | Shield Bash, Backstab or Frost Bolt for the possessed adventurer |
| **Space** | Tactical pause or resume |
| **C**, **H**, **Y** | Clear orders, hold position or return the adventurer to their brain |
| **I** | Cycle the Dunewyrm inspector |
| **WASD**, wheel | Pan and zoom |

Use **wyrmcoil: restart game** to start a fresh encounter.

Play Mode uses the included release executable and shaders. It needs
Windows x64 and a working D3D11 graphics driver. Supported devices use
Vulkan 1.3 for the game. Use `Start-WyrmCoil.cmd -Direct3D11` from a
terminal to select D3D11 explicitly. Studio stores settings, logs and
extensions in a dedicated folder under `%LOCALAPPDATA%\WyrmCoil\Studio`.
The build is unsigned. Publisher and driver compatibility details are in
the [quick-start guide](workspace/docs/quick-start.md).

## Create and collaborate

The workspace includes the game, brain and shader sources. Run
`Start-WyrmCoil.cmd -Creator` to use a Cargo-built game. Creator Mode
requires Rust, PowerShell 7.2+ and Windows x64 MSVC build tools. The
editor's **Build Last Watch** and **Playtest Last Watch** tasks work from
the same project. The build task publishes to the project's `target`
directory. Play Mode continues to use the supplied release artifact.

To add an LLM player, opt in with `Start-WyrmCoil.cmd -McpSession last-watch`
and merge the workspace MCP example into the project's Zed settings.
Sign in to your agent through its own setup. The game server uses
local invitations, with gameplay tool approval managed by Zed.
[Setup and Agent Panel qualification status](workspace/docs/zed-integration-m15.md)

[Quick start](workspace/docs/quick-start.md) ·
[Studio architecture](workspace/docs/studio-architecture.md) ·
[Licenses](licenses/THIRD-PARTY-NOTICES.md) ·
[Source](https://github.com/yuechen-li-dev/wyrmcoil)
