use std::ffi::OsStr;
use std::fs;
use std::path::Path;
use std::sync::{Mutex, PoisonError};
use std::time::{Duration, Instant};

use nvml_wrapper::Nvml;
use nvml_wrapper::enum_wrappers::device::TemperatureSensor;
use serde_json::{Value, json};
use tokio::task;

use crate::server::Answer;
use crate::stats::{self, Cpu};

/// An older sample gives no rates: reopening the window must not show an average over hours.
const STALE: Duration = Duration::from_secs(10);
const SECTOR: u64 = 512;

static LAST: Mutex<Option<Sample>> = Mutex::new(None);

struct Sample {
    at: Instant,
    cpu: Option<Cpu>,
    /// By index: a line that cannot be read keeps its place.
    cores: Vec<Option<Cpu>>,
    model: Option<String>,
    mhz: Option<f64>,
    temp: Option<f64>,
    mem: Value,
    disks: Vec<Disk>,
    nets: Vec<Net>,
    gpus: Vec<Value>,
}

/// Bytes since boot.
struct Disk {
    name: String,
    read: u64,
    write: u64,
    temp: Option<f64>,
}

/// Bytes since the link came up.
struct Net {
    name: String,
    wifi: bool,
    up: bool,
    rx: u64,
    tx: u64,
}

/// The "perf.read" call. Not on the main thread: it reads several folders.
pub async fn read() -> Answer<Value> {
    let work = || {
        let now = sample(Path::new("/"), Instant::now()).ok_or("Failed")?;
        let mut last = LAST.lock().unwrap_or_else(PoisonError::into_inner);
        let mut data = answer(&now, last.as_ref());
        data["root"] = serde_json::to_value(stats::disk()).expect("disk usage is plain data");
        *last = Some(now);
        Ok(data)
    };
    task::spawn_blocking(work).await.map_err(|_| "Failed")?
}

fn sample(root: &Path, at: Instant) -> Option<Sample> {
    let text = |path: &str| fs::read_to_string(root.join(path)).ok();
    let stat = text("proc/stat")?;
    let core = |line: &str| {
        let (name, numbers) = line.split_once(' ')?;
        let n = name.strip_prefix("cpu")?;
        (!n.is_empty() && n.bytes().all(|b| b.is_ascii_digit())).then(|| stats::ticks(numbers))
    };
    let cpuinfo = text("proc/cpuinfo").unwrap_or_default();
    let model = cpuinfo.lines().find(|l| l.starts_with("model name"));
    Some(Sample {
        at,
        cpu: stats::cpu(&stat),
        cores: stat.lines().filter_map(core).collect(),
        model: model.and_then(|l| Some(l.split_once(':')?.1.trim().to_owned())),
        mhz: mhz(&root.join("sys/devices/system/cpu")),
        temp: cpu_temp(&root.join("sys/class/hwmon")),
        mem: mem(&text("proc/meminfo")?),
        disks: disks(
            &root.join("sys/block"),
            &text("proc/diskstats").unwrap_or_default(),
        ),
        nets: nets(&root.join("sys/class/net")),
        gpus: gpus(&root.join("sys/class/drm")),
    })
}

fn number<T: std::str::FromStr>(path: &Path) -> Option<T> {
    fs::read_to_string(path).ok()?.trim().parse().ok()
}

/// Entries of a folder, sorted: read_dir has no order.
fn entries(dir: &Path) -> Vec<(String, std::path::PathBuf)> {
    let Ok(read) = fs::read_dir(dir) else {
        return Vec::new();
    };
    let mut all: Vec<_> = read
        .filter_map(|e| e.ok())
        .filter_map(|e| Some((e.file_name().into_string().ok()?, e.path())))
        .collect();
    all.sort();
    all
}

fn millidegrees(path: &Path) -> Option<f64> {
    number::<f64>(path).map(|t| t / 1000.0)
}

fn mhz(cpus: &Path) -> Option<f64> {
    let khz: Vec<f64> = entries(cpus)
        .iter()
        .filter(|(name, _)| {
            name.strip_prefix("cpu")
                .is_some_and(|n| n.parse::<u32>().is_ok())
        })
        .filter_map(|(_, path)| number(&path.join("cpufreq/scaling_cur_freq")))
        .collect();
    (!khz.is_empty()).then(|| khz.iter().sum::<f64>() / khz.len() as f64 / 1000.0)
}

fn cpu_temp(hwmon: &Path) -> Option<f64> {
    entries(hwmon).iter().find_map(|(_, path)| {
        let name = fs::read_to_string(path.join("name")).ok()?;
        ["k10temp", "coretemp"]
            .contains(&name.trim())
            .then(|| millidegrees(&path.join("temp1_input")))?
    })
}

/// The sensor of a device: hwmonN right under it (nvme) or in hwmon/ (amdgpu).
fn device_temp(device: &Path) -> Option<f64> {
    [device.to_path_buf(), device.join("hwmon")]
        .iter()
        .find_map(|dir| {
            entries(dir)
                .iter()
                .filter(|(name, _)| name.starts_with("hwmon"))
                .find_map(|(_, path)| millidegrees(&path.join("temp1_input")))
        })
}

fn mem(meminfo: &str) -> Value {
    let bytes = |name: &str| {
        let rest = meminfo
            .lines()
            .find_map(|l| l.strip_prefix(name)?.strip_prefix(':'))?;
        Some(rest.split_whitespace().next()?.parse::<u64>().ok()? * 1024)
    };
    json!({
        "total": bytes("MemTotal"),
        "available": bytes("MemAvailable"),
        "swapTotal": bytes("SwapTotal"),
        "swapFree": bytes("SwapFree"),
    })
}

/// Disks with a device behind them: no loop, zram or device-mapper.
fn disks(block: &Path, diskstats: &str) -> Vec<Disk> {
    let counters = |name: &str| {
        let fields: Vec<&str> = diskstats
            .lines()
            .map(|l| l.split_whitespace().collect::<Vec<_>>())
            .find(|f| f.get(2) == Some(&name))?;
        let n = |i: usize| fields.get(i)?.parse::<u64>().ok();
        Some((n(5)? * SECTOR, n(9)? * SECTOR))
    };
    entries(block)
        .into_iter()
        .filter(|(_, path)| path.join("device").exists())
        .filter_map(|(name, path)| {
            let (read, write) = counters(&name)?;
            let temp = device_temp(&path.join("device"));
            Some(Disk {
                name,
                read,
                write,
                temp,
            })
        })
        .collect()
}

/// Links with a device behind them: no lo, bridges or tunnels.
fn nets(class: &Path) -> Vec<Net> {
    entries(class)
        .into_iter()
        .filter(|(_, path)| path.join("device").exists())
        .filter_map(|(name, path)| {
            let state = fs::read_to_string(path.join("operstate")).unwrap_or_default();
            Some(Net {
                wifi: path.join("wireless").exists(),
                up: state.trim() == "up",
                rx: number(&path.join("statistics/rx_bytes"))?,
                tx: number(&path.join("statistics/tx_bytes"))?,
                name,
            })
        })
        .collect()
}

/// A sleeping GPU is not read: reading its files would wake it.
fn gpus(drm: &Path) -> Vec<Value> {
    let card = |name: &str| {
        name.strip_prefix("card")
            .is_some_and(|n| n.parse::<u32>().is_ok())
    };
    entries(drm)
        .into_iter()
        .filter(|(name, _)| card(name))
        .map(|(key, path)| {
            let device = path.join("device");
            let vendor = match fs::read_to_string(device.join("vendor"))
                .unwrap_or_default()
                .trim()
            {
                "0x1002" => "amd",
                "0x10de" => "nvidia",
                "0x8086" => "intel",
                _ => "other",
            };
            let state = fs::read_to_string(device.join("power/runtime_status")).unwrap_or_default();
            let sleeping = state.trim() == "suspended";
            let mut gpu = json!({
                "key": key, "vendor": vendor, "name": null, "sleeping": sleeping,
                "usage": null, "vramUsed": null, "vramTotal": null, "temp": null,
            });
            if !sleeping && vendor == "amd" {
                gpu["usage"] =
                    json!(number::<f64>(&device.join("gpu_busy_percent")).map(|p| p / 100.0));
                gpu["vramUsed"] = json!(number::<u64>(&device.join("mem_info_vram_used")));
                gpu["vramTotal"] = json!(number::<u64>(&device.join("mem_info_vram_total")));
                gpu["temp"] = json!(device_temp(&device));
            }
            let bus = fs::canonicalize(&device)
                .ok()
                .and_then(|p| Some(p.file_name()?.to_str()?.to_owned()));
            if let (false, "nvidia", Some(bus)) = (sleeping, vendor, bus) {
                for (key, value) in nvidia(&NVML_PATHS, &bus).into_iter().flatten() {
                    gpu[key] = value;
                }
            }
            gpu
        })
        .collect()
}

/// Full paths: a Nix-built daemon does not look in /usr/lib by itself.
const NVML_PATHS: [&str; 3] = [
    "/usr/lib/libnvidia-ml.so.1",
    "/usr/lib64/libnvidia-ml.so.1",
    "/usr/lib/x86_64-linux-gnu/libnvidia-ml.so.1",
];

/// Opened and closed again in every call (~20 ms): NVML held open keeps the GPU from sleeping.
fn nvidia(paths: &[&str], bus: &str) -> Option<Vec<(&'static str, Value)>> {
    let path = paths.iter().find(|p| Path::new(p).exists())?;
    let nvml = Nvml::builder().lib_path(OsStr::new(path)).init().ok()?;
    let device = nvml.device_by_pci_bus_id(bus).ok()?;
    let memory = device.memory_info().ok();
    Some(vec![
        ("name", json!(device.name().ok())),
        (
            "usage",
            json!(
                device
                    .utilization_rates()
                    .ok()
                    .map(|u| f64::from(u.gpu) / 100.0)
            ),
        ),
        ("vramUsed", json!(memory.as_ref().map(|m| m.used))),
        ("vramTotal", json!(memory.as_ref().map(|m| m.total))),
        (
            "temp",
            json!(
                device
                    .temperature(TemperatureSensor::Gpu)
                    .ok()
                    .map(f64::from)
            ),
        ),
    ])
}

fn answer(now: &Sample, last: Option<&Sample>) -> Value {
    let last = last.filter(|l| now.at.duration_since(l.at) <= STALE);
    let secs = last
        .map(|l| now.at.duration_since(l.at).as_secs_f64())
        .filter(|&s| s > 0.0);
    let rate = |now: u64, then: u64| secs.map(|s| now.saturating_sub(then) as f64 / s);
    let usage = |now: Option<&Cpu>, then: Option<&Cpu>| {
        let (now, then) = (now?, then?);
        let total = now.total.checked_sub(then.total).filter(|&t| t > 0)?;
        Some(1.0 - now.idle.saturating_sub(then.idle) as f64 / total as f64)
    };
    let cores: Vec<Option<f64>> = (now.cores.iter().enumerate())
        .map(|(i, core)| usage(core.as_ref(), last.and_then(|l| l.cores.get(i)?.as_ref())))
        .collect();
    let disks: Vec<Value> = (now.disks.iter())
        .map(|d| {
            let then = last.and_then(|l| l.disks.iter().find(|o| o.name == d.name));
            json!({
                "name": d.name,
                "read": then.and_then(|t| rate(d.read, t.read)),
                "write": then.and_then(|t| rate(d.write, t.write)),
                "temp": d.temp,
            })
        })
        .collect();
    let nets: Vec<Value> = (now.nets.iter())
        .map(|n| {
            let then = last.and_then(|l| l.nets.iter().find(|o| o.name == n.name));
            json!({
                "name": n.name, "wifi": n.wifi, "up": n.up,
                "rx": then.and_then(|t| rate(n.rx, t.rx)),
                "tx": then.and_then(|t| rate(n.tx, t.tx)),
            })
        })
        .collect();
    json!({
        "cpu": {
            "model": now.model,
            "usage": usage(now.cpu.as_ref(), last.and_then(|l| l.cpu.as_ref())),
            "cores": cores,
            "mhz": now.mhz,
            "temp": now.temp,
        },
        "mem": now.mem,
        "disks": disks,
        "nets": nets,
        "gpus": now.gpus,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::PathBuf;

    /// A fake root with proc/ and sys/, removed at the end.
    struct Root(PathBuf);
    impl Root {
        fn new(name: &str) -> Root {
            let dir =
                std::env::temp_dir().join(format!("kaericed-{}-perf-{name}", std::process::id()));
            let _ = fs::remove_dir_all(&dir);
            fs::create_dir_all(&dir).unwrap();
            Root(dir)
                .write(
                    "proc/stat",
                    "cpu  100 0 0 100 0 0 0 0 0 0\ncpu0 50 0 0 50 0 0 0 0 0 0\n",
                )
                .write(
                    "proc/meminfo",
                    "MemTotal: 16 kB\nMemAvailable: 8 kB\nSwapTotal: 4 kB\nSwapFree: 1 kB\n",
                )
                .write("proc/diskstats", "")
                .write("proc/cpuinfo", "processor\t: 0\nmodel name\t: Test CPU\n")
        }
        fn write(self, path: &str, text: &str) -> Root {
            let path = self.0.join(path);
            fs::create_dir_all(path.parent().unwrap()).unwrap();
            fs::write(path, text).unwrap();
            self
        }
        fn dir(self, path: &str) -> Root {
            fs::create_dir_all(self.0.join(path)).unwrap();
            self
        }
        fn sample(&self, at: Instant) -> Sample {
            sample(&self.0, at).unwrap()
        }
    }
    impl Drop for Root {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    fn two(root: Root, change: impl FnOnce(Root) -> Root) -> Value {
        let at = Instant::now();
        let before = root.sample(at);
        let root = change(root);
        answer(&root.sample(at + Duration::from_secs(2)), Some(&before))
    }

    #[test]
    fn cpu_total_and_cores() {
        let root = Root::new("cpu")
            .write(
                "proc/stat",
                "cpu  100 0 0 100 0 0 0 0 0 0\ncpu0 50 0 0 50 0 0 0 0 0 0\ncpu1 50 0 0 50 0 0 0 0 0 0\n",
            )
            .write("sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq", "2000000\n")
            .write("sys/devices/system/cpu/cpu1/cpufreq/scaling_cur_freq", "4000000\n");
        let now = two(root, |root| {
            root.write(
                "proc/stat",
                "cpu  250 0 0 150 0 0 0 0 0 0\ncpu0 150 0 0 50 0 0 0 0 0 0\ncpu1 100 0 0 100 0 0 0 0 0 0\n",
            )
        });
        assert_eq!(now["cpu"]["usage"].as_f64(), Some(0.75));
        assert_eq!(now["cpu"]["cores"], json!([1.0, 0.5]));
        assert_eq!(now["cpu"]["mhz"].as_f64(), Some(3000.0));
        assert_eq!(now["cpu"]["model"], "Test CPU");
    }

    #[test]
    fn mem_and_swap() {
        let now = answer(&Root::new("mem").sample(Instant::now()), None);
        let wanted =
            json!({"total": 16384, "available": 8192, "swapTotal": 4096, "swapFree": 1024});
        assert_eq!(now["mem"], wanted);
    }

    #[test]
    fn physical_disks_only() {
        let stats = |read: u64| {
            format!(
                " 259 0 nvme0n1 5 0 {read} 1 5 0 2000 1 0 1 1\n   7 0 loop0 5 0 99 1 5 0 99 1 0 1 1\n 252 0 zram0 5 0 99 1 5 0 99 1 0 1 1\n"
            )
        };
        let root = Root::new("disks")
            .dir("sys/block/nvme0n1/device")
            .write("sys/block/nvme0n1/device/hwmon4/temp1_input", "41000\n")
            .dir("sys/block/loop0")
            .dir("sys/block/zram0")
            .write("proc/diskstats", &stats(1000));
        let now = two(root, |root| root.write("proc/diskstats", &stats(1008)));
        let wanted = json!([{"name": "nvme0n1", "read": 2048.0, "write": 0.0, "temp": 41.0}]);
        assert_eq!(now["disks"], wanted);
    }

    #[test]
    fn physical_nets_only() {
        let root = Root::new("nets")
            .write("sys/class/net/lo/operstate", "unknown\n")
            .write("sys/class/net/lo/statistics/rx_bytes", "5\n")
            .write("sys/class/net/lo/statistics/tx_bytes", "5\n")
            .dir("sys/class/net/wlan0/device")
            .dir("sys/class/net/wlan0/wireless")
            .write("sys/class/net/wlan0/operstate", "up\n")
            .write("sys/class/net/wlan0/statistics/rx_bytes", "1000\n")
            .write("sys/class/net/wlan0/statistics/tx_bytes", "7\n");
        let now = two(root, |root| {
            root.write("sys/class/net/wlan0/statistics/rx_bytes", "3048\n")
        });
        let wanted = json!([{"name": "wlan0", "wifi": true, "up": true, "rx": 1024.0, "tx": 0.0}]);
        assert_eq!(now["nets"], wanted);
    }

    #[test]
    fn hwmon_by_name() {
        let root = Root::new("hwmon")
            .write("sys/class/hwmon/hwmon0/name", "acpitz\n")
            .write("sys/class/hwmon/hwmon0/temp1_input", "30000\n")
            .write("sys/class/hwmon/hwmon1/name", "k10temp\n")
            .write("sys/class/hwmon/hwmon1/temp1_input", "62000\n");
        assert_eq!(
            answer(&root.sample(Instant::now()), None)["cpu"]["temp"].as_f64(),
            Some(62.0)
        );
        let bare = Root::new("nohwmon");
        assert_eq!(
            answer(&bare.sample(Instant::now()), None)["cpu"]["temp"],
            Value::Null
        );
    }

    #[test]
    fn suspended_gpu_not_read() {
        let root = Root::new("asleep")
            .write("sys/class/drm/card1/device/vendor", "0x1002\n")
            .write(
                "sys/class/drm/card1/device/power/runtime_status",
                "suspended\n",
            )
            .write("sys/class/drm/card1/device/gpu_busy_percent", "50\n")
            .dir("sys/class/drm/card1-eDP-1");
        let now = answer(&root.sample(Instant::now()), None);
        assert_eq!(now["gpus"].as_array().unwrap().len(), 1);
        assert_eq!(now["gpus"][0]["sleeping"], true);
        assert_eq!(now["gpus"][0]["usage"], Value::Null);
    }

    #[test]
    fn amd_gpu_values() {
        let root = Root::new("amd")
            .write("sys/class/drm/card1/device/vendor", "0x1002\n")
            .write(
                "sys/class/drm/card1/device/power/runtime_status",
                "active\n",
            )
            .write("sys/class/drm/card1/device/gpu_busy_percent", "5\n")
            .write("sys/class/drm/card1/device/mem_info_vram_used", "500\n")
            .write("sys/class/drm/card1/device/mem_info_vram_total", "2000\n")
            .write(
                "sys/class/drm/card1/device/hwmon/hwmon3/temp1_input",
                "48000\n",
            );
        let wanted = json!([{
            "key": "card1", "vendor": "amd", "name": null, "sleeping": false,
            "usage": 0.05, "vramUsed": 500, "vramTotal": 2000, "temp": 48.0
        }]);
        assert_eq!(answer(&root.sample(Instant::now()), None)["gpus"], wanted);
    }

    #[test]
    fn first_sample_no_rates() {
        let root = Root::new("first").dir("sys/block/nvme0n1/device").write(
            "proc/diskstats",
            " 259 0 nvme0n1 5 0 1000 1 5 0 2000 1 0 1 1\n",
        );
        let now = answer(&root.sample(Instant::now()), None);
        assert_eq!(now["cpu"]["usage"], Value::Null);
        assert_eq!(now["cpu"]["cores"], json!([null]));
        assert_eq!(now["disks"][0]["read"], Value::Null);
    }

    #[test]
    fn old_sample_dropped() {
        let root = Root::new("old");
        let at = Instant::now();
        let before = root.sample(at);
        let root = root.write(
            "proc/stat",
            "cpu  250 0 0 150 0 0 0 0 0 0\ncpu0 150 0 0 50 0 0 0 0 0 0\n",
        );
        let now = answer(&root.sample(at + Duration::from_secs(11)), Some(&before));
        assert_eq!(now["cpu"]["usage"], Value::Null);
    }

    #[test]
    fn nvml_missing_library() {
        assert_eq!(
            nvidia(&["/nonexistent/libnvidia-ml.so.1"], "0000:01:00.0"),
            None
        );
    }

    #[tokio::test]
    async fn reads_this_machine() {
        read().await.unwrap();
        tokio::time::sleep(Duration::from_millis(100)).await;
        let now = read().await.unwrap();
        let threads = std::thread::available_parallelism().unwrap().get();
        assert_eq!(now["cpu"]["cores"].as_array().unwrap().len(), threads);
        assert!(now["cpu"]["usage"].as_f64().is_some());
        // no disks: the Nix build sandbox has no /sys/block devices
        assert!(now["root"]["total"].as_u64().unwrap() > 0);
    }
}
