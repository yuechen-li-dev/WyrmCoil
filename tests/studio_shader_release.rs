use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;

use wyrmcoil::Engine::shader::sdslv::{
    CompileCanonicalSourceToShaderArtifact,
    release::{ReadPublishedSource, ReadReleaseStages, ReleaseTarget},
};

#[test]
#[ignore = "requires the Windows SDK FXC and the Vulkan SDK DXC and spirv-val"]
fn published_graphics_artifacts_validate_and_reject_corruption() {
    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let output = root
        .join("target")
        .join(format!("studio-shader-release-{}", std::process::id()));
    let sdk = PathBuf::from(std::env::var_os("WYRMCOIL_TEST_VULKAN_BIN").unwrap());
    let fxc = PathBuf::from(std::env::var_os("WYRMCOIL_TEST_FXC").unwrap());
    let result = Command::new(env!("CARGO_BIN_EXE_wyrmcoil"))
        .arg("shader-publish")
        .args([
            &output,
            &sdk.join("dxc.exe"),
            &fxc,
            &sdk.join("spirv-val.exe"),
        ])
        .output()
        .unwrap();
    assert!(
        result.status.success(),
        "{}",
        String::from_utf8_lossy(&result.stderr)
    );
    CheckArtifacts(&root, &output);
    fs::remove_dir_all(output).unwrap();
}

fn CheckArtifacts(root: &Path, output: &Path) {
    const NAME: &str = "tactical.sdslv";
    let source =
        fs::read_to_string(root.join("integrations/zed/wyrmcoil_view/src").join(NAME)).unwrap();
    let artifact = CompileCanonicalSourceToShaderArtifact(NAME, &source).unwrap();
    assert_eq!(
        ReadPublishedSource(output, NAME, &source).unwrap(),
        artifact
    );
    let spirv = ReadReleaseStages(output, &artifact, ReleaseTarget::Vulkan).unwrap();
    let dxbc = ReadReleaseStages(output, &artifact, ReleaseTarget::Direct3D11).unwrap();
    assert_eq!(spirv.len(), 2);
    assert_eq!(dxbc.len(), 2);

    let same_shader = CompileCanonicalSourceToShaderArtifact(NAME, &format!("{source}\n")).unwrap();
    let hlsl = output.join("hlsl/tactical.sdslv.hlsl");
    fs::write(hlsl, "invalid HLSL").unwrap();
    assert_eq!(
        ReadPublishedSource(output, NAME, &source).unwrap_err(),
        "published HLSL SHA-256 mismatch"
    );
    assert!(
        ReadReleaseStages(output, &same_shader, ReleaseTarget::Vulkan)
            .unwrap_err()
            .contains("does not match embedded SDSL-V")
    );
    let binary = output.join("spirv/Tactical_VS.spv");
    fs::write(&binary, &dxbc[0]).unwrap();
    assert!(
        ReadReleaseStages(output, &artifact, ReleaseTarget::Vulkan)
            .unwrap_err()
            .contains("artifact SHA-256 mismatch")
    );
    fs::remove_file(binary).unwrap();
    assert!(ReadReleaseStages(output, &artifact, ReleaseTarget::Vulkan).is_err());
    fs::write(output.join("release-manifest.sha256"), "wrong").unwrap();
    assert_eq!(
        ReadReleaseStages(output, &artifact, ReleaseTarget::Direct3D11).unwrap_err(),
        "manifest SHA-256 mismatch"
    );
}
