#![allow(non_snake_case)]

mod encounter;
mod scene;

fn main() -> Result<(), String> {
    let mut args = std::env::args_os().skip(1);
    if let Some(option) = args.next() {
        if option != "--publish-scene" {
            return Err("expected --publish-scene <output>".into());
        }
        let output = args.next().ok_or("missing scene artifact output path")?;
        if args.next().is_some() {
            return Err("expected one scene artifact output path".into());
        }
        wyrmcoil_game::Scene::BuildArtifact(&scene::BuildScene(), std::path::Path::new(&output))?;
        return Ok(());
    }
    wyrmcoil_game::ServeTactical(encounter::Encounter::New())
}
