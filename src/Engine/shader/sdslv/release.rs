//! Published shader binaries are validated release inputs, separate from the DXC cache.

use std::fs::{self, File};
use std::io::Read;
use std::path::{Path, PathBuf};
use std::process::Command;

use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

use super::spirv_cache::CheckPublishedSpirv;
use super::{
    CompileHlslWithDxc, DxcCompileRequest, DxcOptions, SdslvEntryPoint, SdslvShaderArtifact,
    SdslvShaderStage,
};

const MANIFEST: &str = "release-manifest.json";
const SCHEMA: u32 = 1;
const MAX_MANIFEST: u64 = 64 * 1024;
const MAX_BINARY: u64 = 512 * 1024;

#[derive(Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct Manifest {
    schema: u32,
    pipeline: String,
    dxc_version: String,
    dxc_sha256: String,
    dxcompiler_sha256: String,
    fxc_sha256: String,
    validator_version: String,
    programs: Vec<Program>,
}

#[derive(Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct Program {
    source: String,
    sdslv_sha256: String,
    hlsl_sha256: String,
    stages: Vec<Stage>,
}

#[derive(Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct Stage {
    entry: String,
    profile: String,
    shader: String,
    method: String,
    spirv_target: Option<String>,
    spirv_sha256: Option<String>,
    dxbc_profile: Option<String>,
    dxbc_sha256: Option<String>,
}

#[derive(Clone, Copy)]
pub enum ReleaseTarget {
    Vulkan,
    Direct3D11,
}

/// In a Studio launch, validate the published front-end output without invoking the compiler.
pub fn LoadPublishedSource(
    name: &str,
    source: &str,
) -> Result<Option<SdslvShaderArtifact>, String> {
    let Some(root) = std::env::var_os("WYRMCOIL_RELEASE_SHADERS") else {
        return Ok(None);
    };
    ReadPublishedSource(Path::new(&root), name, source)
        .map(Some)
        .map_err(|error| format!("release shader {name}: {error}"))
}

pub fn ReadPublishedSource(
    root: &Path,
    name: &str,
    source: &str,
) -> Result<SdslvShaderArtifact, String> {
    let manifest = ReadManifest(root)?;
    let program = FindProgram(&manifest, name)?;
    let source_digest: [u8; 32] = Sha256::digest(source).into();
    if Hex(&source_digest) != program.sdslv_sha256 {
        return Err("release manifest does not match embedded SDSL-V".into());
    }
    let hlsl = Read(&root.join(format!("hlsl/{name}.hlsl")), MAX_BINARY)?;
    if Sha(&hlsl) != program.hlsl_sha256 {
        return Err("published HLSL SHA-256 mismatch".into());
    }
    let mut entry_points = Vec::with_capacity(program.stages.len());
    for stage in &program.stages {
        let kind = match stage.profile.as_str() {
            "vs_6_0" => SdslvShaderStage::Vertex,
            "ps_6_0" => SdslvShaderStage::Pixel,
            "cs_6_0" => SdslvShaderStage::Compute,
            _ => return Err(format!("unsupported SDSL-V profile {}", stage.profile)),
        };
        if stage.entry.is_empty()
            || !stage
                .entry
                .bytes()
                .all(|byte| byte.is_ascii_alphanumeric() || byte == b'_')
        {
            return Err("invalid published shader entry".into());
        }
        entry_points.push(SdslvEntryPoint {
            Name: stage.entry.clone(),
            Stage: kind,
            ShaderName: stage.shader.clone(),
            MethodName: stage.method.clone(),
            TargetProfile: stage.profile.clone(),
        });
    }
    Ok(SdslvShaderArtifact {
        SourceName: name.into(),
        Hlsl: String::from_utf8(hlsl).map_err(|error| error.to_string())?,
        EntryPoints: entry_points,
        SourceDigest: Some(source_digest),
    })
}

fn Hex(bytes: &[u8]) -> String {
    use std::fmt::Write;
    let mut text = String::with_capacity(bytes.len() * 2);
    for byte in bytes {
        write!(text, "{byte:02x}").unwrap();
    }
    text
}

fn Sha(bytes: &[u8]) -> String {
    Hex(&Sha256::digest(bytes))
}

fn Read(path: &Path, limit: u64) -> Result<Vec<u8>, String> {
    let read = || -> std::io::Result<Vec<u8>> {
        let mut bytes = Vec::new();
        File::open(path)?.take(limit + 1).read_to_end(&mut bytes)?;
        Ok(bytes)
    };
    let bytes = read().map_err(|error| format!("{}: {error}", path.display()))?;
    if bytes.len() as u64 > limit {
        return Err(format!("{} exceeds {limit} bytes", path.display()));
    }
    Ok(bytes)
}

fn DxbcProfile(stage: SdslvShaderStage) -> Result<&'static str, String> {
    match stage {
        SdslvShaderStage::Vertex => Ok("vs_4_1"),
        SdslvShaderStage::Pixel => Ok("ps_4_1"),
        SdslvShaderStage::Compute => {
            Err("SM 4.1 viewport compiler requires a graphics stage".into())
        }
    }
}

fn CheckDxbc(bytes: &[u8], stage: SdslvShaderStage) -> Result<(), String> {
    let word = |offset: usize| {
        bytes
            .get(offset..offset.checked_add(4)?)
            .map(|value| u32::from_le_bytes(value.try_into().unwrap()))
    };
    if !bytes.starts_with(b"DXBC") || word(24) != Some(bytes.len() as u32) {
        return Err("DXBC header or size is invalid".into());
    }
    let chunks = word(28).ok_or("DXBC chunk count is missing")? as usize;
    if chunks > (bytes.len() - 32) / 4 {
        return Err("DXBC chunk table is invalid".into());
    }
    let token = match stage {
        SdslvShaderStage::Vertex => 0x0001_0041,
        SdslvShaderStage::Pixel => 0x0000_0041,
        SdslvShaderStage::Compute => return Err("unexpected compute DXBC stage".into()),
    };
    let mut found = false;
    for offset in (32..32 + chunks * 4).step_by(4) {
        let start = word(offset).unwrap() as usize;
        let length = word(start + 4).ok_or("DXBC chunk header is truncated")? as usize;
        if start + 8 + length > bytes.len() {
            return Err("DXBC chunk is truncated".into());
        }
        if &bytes[start..start + 4] == b"SHDR" && length >= 8 && word(start + 8) == Some(token) {
            found = true;
        }
    }
    if !found {
        return Err("DXBC shader type or model is not the expected SM 4.1 stage".into());
    }
    Ok(())
}

/// `None` is the development workflow. An explicit release directory must validate.
pub fn LoadReleaseStages(
    artifact: &SdslvShaderArtifact,
    target: ReleaseTarget,
) -> Result<Option<Vec<Vec<u8>>>, String> {
    let Some(root) = std::env::var_os("WYRMCOIL_RELEASE_SHADERS") else {
        return Ok(None);
    };
    let root = PathBuf::from(root);
    ReadReleaseStages(&root, artifact, target)
        .map(Some)
        .map_err(|error| format!("release shader {}: {error}", artifact.SourceName))
}

pub fn ReadReleaseStages(
    root: &Path,
    artifact: &SdslvShaderArtifact,
    target: ReleaseTarget,
) -> Result<Vec<Vec<u8>>, String> {
    let manifest = ReadManifest(root)?;
    let program = FindProgram(&manifest, &artifact.SourceName)?;
    if artifact.SourceDigest.map(|hash| Hex(&hash)).as_ref() != Some(&program.sdslv_sha256)
        || Sha(artifact.Hlsl.as_bytes()) != program.hlsl_sha256
        || artifact.EntryPoints.len() != program.stages.len()
    {
        return Err("release manifest does not match embedded SDSL-V and emitted HLSL".into());
    }
    let mut binaries = Vec::with_capacity(program.stages.len());
    for (entry, stage) in artifact.EntryPoints.iter().zip(&program.stages) {
        if entry.Name != stage.entry || entry.TargetProfile != stage.profile {
            return Err("shader entry or profile mismatch".into());
        }
        let (path, expected) = match target {
            ReleaseTarget::Vulkan if stage.spirv_target.as_deref() == Some("vulkan1.3") => {
                (format!("spirv/{}.spv", entry.Name), &stage.spirv_sha256)
            }
            ReleaseTarget::Direct3D11
                if stage.dxbc_profile.as_deref() == Some(DxbcProfile(entry.Stage)?) =>
            {
                (format!("dxbc/{}.dxbc", entry.Name), &stage.dxbc_sha256)
            }
            _ => return Err(format!("incompatible release target for {}", entry.Name)),
        };
        let bytes = Read(&root.join(&path), MAX_BINARY)?;
        if expected.as_ref() != Some(&Sha(&bytes)) {
            return Err(format!("{path}: artifact SHA-256 mismatch"));
        }
        match target {
            ReleaseTarget::Vulkan => CheckPublishedSpirv(&bytes, entry).map_err(str::to_owned)?,
            ReleaseTarget::Direct3D11 => CheckDxbc(&bytes, entry.Stage)?,
        }
        binaries.push(bytes);
    }
    Ok(binaries)
}

fn ReadManifest(root: &Path) -> Result<Manifest, String> {
    let raw = Read(&root.join(MANIFEST), MAX_MANIFEST)?;
    let expected = Read(&root.join("release-manifest.sha256"), 80)?;
    if String::from_utf8_lossy(&expected).trim() != Sha(&raw) {
        return Err("manifest SHA-256 mismatch".into());
    }
    let manifest: Manifest = serde_json::from_slice(&raw).map_err(|error| error.to_string())?;
    if manifest.schema != SCHEMA {
        return Err("unsupported release shader schema".into());
    }
    Ok(manifest)
}

fn FindProgram<'a>(manifest: &'a Manifest, name: &str) -> Result<&'a Program, String> {
    manifest
        .programs
        .iter()
        .find(|program| program.source == name)
        .ok_or_else(|| "program is missing from release manifest".into())
}

pub fn PublishRelease(
    root: &Path,
    dxc: &Path,
    fxc: &Path,
    validator: &Path,
    programs: &[(SdslvShaderArtifact, bool, bool)],
) -> Result<(), String> {
    let build = |error: std::io::Error| format!("release shaders: {error}");
    let mut manifest = Manifest {
        schema: SCHEMA,
        pipeline: "SDSL-V canonical → VdMir → HLSL".into(),
        dxc_version: Run(dxc, &["--version"])?,
        dxc_sha256: Sha(&Read(dxc, 128 * 1024 * 1024)?),
        dxcompiler_sha256: Sha(&Read(
            &dxc.with_file_name("dxcompiler.dll"),
            128 * 1024 * 1024,
        )?),
        fxc_sha256: Sha(&Read(fxc, 128 * 1024 * 1024)?),
        validator_version: Run(validator, &["--version"])?,
        programs: Vec::new(),
    };
    // Publish to a new directory. The enclosing package script only archives a complete tree.
    fs::create_dir(root).map_err(build)?;
    fs::create_dir(root.join("spirv")).map_err(build)?;
    fs::create_dir(root.join("dxbc")).map_err(build)?;
    fs::create_dir(root.join("hlsl")).map_err(build)?;
    for (artifact, spirv, dxbc) in programs {
        let mut program = Program {
            source: artifact.SourceName.clone(),
            sdslv_sha256: Hex(&artifact
                .SourceDigest
                .ok_or("missing SDSL-V source identity")?),
            hlsl_sha256: Sha(artifact.Hlsl.as_bytes()),
            stages: Vec::new(),
        };
        let hlsl = root.join(format!("hlsl/{}.hlsl", artifact.SourceName));
        fs::write(&hlsl, &artifact.Hlsl).map_err(build)?;
        for entry in &artifact.EntryPoints {
            let mut stage = Stage {
                entry: entry.Name.clone(),
                profile: entry.TargetProfile.clone(),
                shader: entry.ShaderName.clone(),
                method: entry.MethodName.clone(),
                spirv_target: None,
                spirv_sha256: None,
                dxbc_profile: None,
                dxbc_sha256: None,
            };
            if *spirv {
                let request = DxcCompileRequest::FromArtifactEntry(artifact, entry);
                let options = DxcOptions {
                    DxcPath: dxc.to_string_lossy().into_owned(),
                    OutputSpirv: true,
                    ExtraArgs: vec!["-fspv-target-env=vulkan1.3".into()],
                };
                let bytes = CompileHlslWithDxc(&request, &options)
                    .map_err(|error| {
                        format!("{} / {}: {error:?}", artifact.SourceName, entry.Name)
                    })?
                    .OutputBytes;
                CheckPublishedSpirv(&bytes, entry).map_err(str::to_owned)?;
                let path = root.join(format!("spirv/{}.spv", entry.Name));
                fs::write(&path, &bytes).map_err(build)?;
                Run(
                    validator,
                    &["--target-env", "vulkan1.3", &path.to_string_lossy()],
                )?;
                stage.spirv_target = Some("vulkan1.3".into());
                stage.spirv_sha256 = Some(Sha(&bytes));
            }
            if *dxbc {
                let profile = DxbcProfile(entry.Stage)?;
                let path = root.join(format!("dxbc/{}.dxbc", entry.Name));
                Run(
                    fxc,
                    &[
                        "/nologo",
                        "/T",
                        profile,
                        "/E",
                        &entry.Name,
                        "/Fo",
                        &path.to_string_lossy(),
                        &hlsl.to_string_lossy(),
                    ],
                )?;
                let bytes = Read(&path, MAX_BINARY)?;
                CheckDxbc(&bytes, entry.Stage)?;
                stage.dxbc_profile = Some(profile.into());
                stage.dxbc_sha256 = Some(Sha(&bytes));
            }
            program.stages.push(stage);
        }
        manifest.programs.push(program);
    }
    let bytes = serde_json::to_vec_pretty(&manifest).map_err(|error| error.to_string())?;
    fs::write(root.join(MANIFEST), &bytes).map_err(build)?;
    fs::write(root.join("release-manifest.sha256"), Sha(&bytes)).map_err(build)?;
    for (artifact, spirv, dxbc) in programs {
        if *spirv {
            ReadReleaseStages(root, artifact, ReleaseTarget::Vulkan)?;
        }
        if *dxbc {
            ReadReleaseStages(root, artifact, ReleaseTarget::Direct3D11)?;
        }
    }
    Ok(())
}

fn Run(tool: &Path, args: &[&str]) -> Result<String, String> {
    let output = Command::new(tool)
        .args(args)
        .output()
        .map_err(|error| format!("{}: {error}", tool.display()))?;
    if !output.status.success() {
        return Err(format!(
            "{} {args:?}: {}\n{}",
            tool.display(),
            String::from_utf8_lossy(&output.stdout),
            String::from_utf8_lossy(&output.stderr)
        ));
    }
    Ok(String::from_utf8_lossy(&output.stdout)
        .trim()
        .replace("\r\n", "\n"))
}
