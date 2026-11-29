mod brightness;
mod cursor;
mod follow;
mod install;
mod network;
mod perf;
mod procs;
mod server;
mod session;
mod sleep;
mod stats;
mod wifi;
mod windows;

use std::env;
use std::error::Error;
use std::path::{Path, PathBuf};
use std::process::ExitCode;
use std::time::Duration;

use serde_json::Value;
use tokio::sync::watch;

use brightness::Brightness;
use server::{Call, Topics};
use sleep::Sleep;
use wifi::Wifi;

#[tokio::main(flavor = "current_thread")]
async fn main() -> ExitCode {
    let mut args = env::args_os().skip(1);
    if args.next().is_some_and(|arg| arg == "install-cursor") {
        return install::run(args);
    }
    let error = match run().await {
        Err(e) => e,
        Ok(()) => "stopped".into(),
    };
    eprintln!("kaericed: {error}");
    ExitCode::FAILURE
}

/// Any part that ends takes the daemon down: systemd starts it again.
async fn run() -> Result<(), Box<dyn Error>> {
    let listener = server::bind(&directory()?.join("kaericed.sock"))?;
    let bus = zbus::Connection::system().await?;
    let (tx, rx) = watch::channel(Topics::new());
    let limit = Duration::from_secs(5);
    let wifi = Wifi::new(bus.clone(), Duration::from_secs(60));
    let class = Path::new("/sys/class/backlight");
    let backlight = Brightness::new(bus.clone(), tx.clone(), class, limit);
    let brightness = backlight.clone();
    let suspend = Sleep::new(bus.clone());
    let sleep = suspend.clone();
    let calls = move |call: Call| {
        let (wifi, brightness, sleep) = (wifi.clone(), brightness.clone(), sleep.clone());
        async move {
            match call.name.split_once('.') {
                Some(("wifi", what)) => wifi.call(what, &call.args).await.map(Value::from),
                Some(("brightness", what)) => {
                    brightness.call(what, &call.args).await.map(Value::from)
                }
                Some(("sleep", what)) => sleep.call(what).map(Value::from),
                Some(("stats", "read")) => stats::read(),
                Some(("proc", "list")) => procs::list().await,
                Some(("proc", "signal")) => procs::signal(&call.args),
                Some(("perf", "read")) => perf::read().await,
                Some(("cursor", "read")) => cursor::read().await,
                Some(("cursor", "set")) => cursor::set(call.args).await,
                Some(("session", "check")) => session::check().await,
                _ => Err("UnknownCall".into()),
            }
        }
    };
    tokio::select! {
        () = server::serve(listener, rx, calls) => {}
        r = network::watch(&bus, &tx, limit) => r?,
        r = wifi::watch(&bus, &tx, limit) => r?,
        r = suspend.watch(&tx, limit) => r?,
        () = backlight.watch() => {}
    }
    Ok(())
}

// RUNTIME_DIRECTORY is set by systemd
fn directory() -> Result<PathBuf, Box<dyn Error>> {
    if let Some(dir) = env::var_os("RUNTIME_DIRECTORY") {
        return Ok(dir.into());
    }
    let base = env::var_os("XDG_RUNTIME_DIR").ok_or("XDG_RUNTIME_DIR is not set")?;
    let dir = PathBuf::from(base).join("kaerice");
    std::fs::create_dir_all(&dir)?;
    Ok(dir)
}
