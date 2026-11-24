# WyrmCoil Studio third-party notices

- **Zed** editor and command-line launcher are based on Zed Industries'
  GPL-3.0-or-later programs. The matching upstream revision is listed in
  `release-manifest.json`. WyrmCoil's patch stack and integration crate
  are included in the source snapshot.
  [Zed license](Zed-GPL-3.0.txt) · [Source and build instructions](CORRESPONDING-SOURCE.md)
- **GPUI** is Apache-2.0, including the Windows backend used here.
  [GPUI license](GPUI-Apache-2.0.txt)
- **Zed media** are embedded from the pinned tree. The included theme,
  Lucide/Feather icon, Lilex and IBM Plex notices accompany the package.
  Zed application identity and media are attributed to upstream Zed and
  the named authors in those records. WyrmCoil Studio is an independent
  modified build.
  [Themes](Zed-themes.txt) · [Icons](Zed-icons.txt) ·
  [Lilex](Lilex-OFL.txt) · [IBM Plex](IBM-Plex-OFL.txt)
- **Microsoft ConPTY and OpenConsole**, version 1.25.260710002-preview,
  come from the upstream Zed build's pinned Windows Terminal NuGet package.
  Microsoft declares MIT for that package.
  [NuGet metadata](ConPTY.nuspec) · [Microsoft MIT license](ConPTY-MIT.txt)
- **WebRTC** is linked into Zed via LiveKit. Its release archive includes
  third-party notices for the native library.
  [WebRTC notices](WebRTC-LICENSE.md)
- **Rust crates** are listed from the locked Windows dependency graphs
  rooted at the shipped Rust programs. The inventory includes build
  dependencies. It records Cargo's declared terms, source references and
  the license, copyright and notice files found in the source packages.
  [Cargo inventory](cargo-inventory.json)
- **WyrmCoil, Dunewyrm and Last Watch source** use the repository MIT license.
  [MIT license](WyrmCoil-MIT.txt)
- **KayKit** models, textures, and animation data are by Kay Lousberg.
  The original files and CC0 credits are preserved.
  [Asset licenses](ASSET_LICENSES.md)
- **DXC, FXC and SPIRV-Tools** are build inputs. The package contains only
  the output binaries for the project's shaders. Compiler provenance
  appears in the shader manifest. The Windows D3D11, system shader DLLs,
  ICU and UCRT are OS components. The Vulkan loader comes from the GPU driver.
  [DXC license](https://github.com/microsoft/DirectXShaderCompiler/blob/main/LICENSE.TXT)
