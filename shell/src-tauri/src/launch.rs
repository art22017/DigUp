
use std::ffi::OsStr;
use std::path::Path;
use std::process::{Command, Stdio};

pub fn outside(program: impl AsRef<OsStr>) -> Command {
    let command = Command::new(program);
    command
}

/// Starts `program` with `args`, without waiting for it: an editor's command line hands the file over and ends, an
/// app that is its own program (a PDF viewer) stays; either way it's reaped when it ends.
pub fn start(program: &Path, args: &[String]) -> std::io::Result<()> {
    let mut command = outside(program);
    command.args(args).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null());
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        command.creation_flags(0x0800_0000); // CREATE_NO_WINDOW: a .cmd would otherwise flash a console
    }
    let mut child = command.spawn()?;
    std::thread::spawn(move || {
        let _ = child.wait();
    });
    Ok(())
}

pub fn open(app: &tauri::AppHandle, path: &str) -> Result<(), String> {
    use tauri_plugin_opener::OpenerExt;
    app.opener().open_path(path, None::<&str>).map_err(|error| error.to_string())
}

pub fn reveal(app: &tauri::AppHandle, path: &str) -> Result<(), String> {
    use tauri_plugin_opener::OpenerExt;
    app.opener().reveal_item_in_dir(path).map_err(|error| error.to_string())
}
