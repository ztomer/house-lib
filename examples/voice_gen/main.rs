//! Writes the two generated faces of `voice.toml`: `cargo run --example voice_gen`.
//!
//! The faces are committed, so neither a cargo consumer (no new dependency, no build step) nor a
//! `SwiftPM` one (no plugin, no resource bundle that can be missing at run time) pays for them.
//! `src/voice/tests.rs` renders the file again and goes red when a committed face is not it.

mod render;

use std::{error::Error, fs, path::Path};

fn main() -> Result<(), Box<dyn Error>> {
    let root = Path::new(env!("CARGO_MANIFEST_DIR"));
    let faces = render::faces(&fs::read_to_string(root.join(render::SOURCE))?)?;
    for (path, text) in faces {
        fs::write(root.join(path), text)?;
        println!("wrote {path}");
    }
    Ok(())
}
