use std::collections::HashMap;
use std::fs::{self, File};
use std::io::{self, Read};
use std::path::Path;
use std::sync::{Mutex, PoisonError};
use std::time::{Duration, Instant};

use rustix::io::Errno;
use rustix::process::{Pid, PidfdFlags, Signal, pidfd_open, pidfd_send_signal};
use serde_json::{Value, json};
use tokio::task;

use crate::server::Answer;
use crate::stats;

/// An older sample gives no rates: reopening the window must not show an average over hours.
const STALE: Duration = Duration::from_secs(10);
const PF_KTHREAD: u64 = 0x0020_0000;
/// Bytes of a command line: enough to search, small enough for ~30 browser processes every 2 s.
const CMD_MAX: u64 = 1024;

static LAST: Mutex<Option<Sample>> = Mutex::new(None);

struct Sample {
    at: Instant,
    /// Ticks of all CPUs since boot.
    total: u64,
    /// By pid and start time: a pid that comes back is another process.
    procs: HashMap<(i32, u64), Proc>,
}

struct Proc {
    name: String,
    cmd: String,
    uid: u32,
    ticks: u64,
    /// Bytes.
    rss: u64,
    /// Bytes read and written since start; None when it is not ours.
    io: Option<(u64, u64)>,
}

struct Stat {
    flags: u64,
    ticks: u64,
    start: u64,
}

/// The "proc.list" call. Not on the main thread: it reads a folder per process.
pub async fn list() -> Answer<Value> {
    let work = || {
        let now = sample(Path::new("/proc"), Instant::now()).map_err(|_| "Failed")?;
        let users = users(&fs::read_to_string("/etc/passwd").unwrap_or_default());
        let me = rustix::process::getuid().as_raw();
        let mut last = LAST.lock().unwrap_or_else(PoisonError::into_inner);
        let procs = rows(&now, last.as_ref(), &users, me);
        *last = Some(now);
        Ok(json!({ "procs": procs }))
    };
    task::spawn_blocking(work).await.map_err(|_| "Failed")?
}

/// The "proc.signal" call: Quit (SIGTERM) or Force quit (SIGKILL).
pub fn signal(args: &Value) -> Answer<Value> {
    let pid = args["pid"]
        .as_i64()
        .and_then(|p| i32::try_from(p).ok())
        .filter(|&p| p > 0);
    let (Some(pid), Some(start), Some(force)) =
        (pid, args["start"].as_u64(), args["force"].as_bool())
    else {
        return Err("InvalidArgs".into());
    };
    send(Path::new("/proc"), pid, start, force).map(|()| Value::Null)
}

/// The start time tells a reused pid apart. Checked after the open: the pidfd keeps to that one process.
fn send(proc: &Path, pid: i32, start: u64, force: bool) -> Answer<()> {
    let id = Pid::from_raw(pid).ok_or("InvalidArgs")?;
    let fd = pidfd_open(id, PidfdFlags::empty()).map_err(code)?;
    let stat = fs::read_to_string(proc.join(pid.to_string()).join("stat")).ok();
    if stat.as_deref().and_then(parse_stat).map(|s| s.start) != Some(start) {
        return Err("Gone".into());
    }
    let number = if force { Signal::KILL } else { Signal::TERM };
    pidfd_send_signal(&fd, number).map_err(code)
}

fn code(e: Errno) -> String {
    match e {
        Errno::SRCH => "Gone",
        Errno::PERM => "Denied",
        _ => "Failed",
    }
    .into()
}

fn sample(proc: &Path, at: Instant) -> io::Result<Sample> {
    let total = stats::cpu(&fs::read_to_string(proc.join("stat"))?)
        .ok_or(io::ErrorKind::InvalidData)?
        .total;
    let page = rustix::param::page_size() as u64;
    let mut procs = HashMap::new();
    for entry in fs::read_dir(proc)? {
        let entry = entry?;
        let Some(pid) = entry.file_name().to_str().and_then(|n| n.parse().ok()) else {
            continue;
        };
        // None: ended meanwhile, or a kernel thread
        if let Some((start, p)) = process(&entry.path(), page) {
            procs.insert((pid, start), p);
        }
    }
    Ok(Sample { at, total, procs })
}

fn process(dir: &Path, page: u64) -> Option<(u64, Proc)> {
    let text = |name| fs::read_to_string(dir.join(name)).ok();
    let stat = parse_stat(&text("stat")?)?;
    if stat.flags & PF_KTHREAD != 0 {
        return None;
    }
    let pages: u64 = text("statm")?.split_whitespace().nth(1)?.parse().ok()?;
    let status = text("status")?;
    let uid = status.lines().find_map(|l| l.strip_prefix("Uid:"))?;
    let mut cmd = Vec::new();
    if let Ok(file) = File::open(dir.join("cmdline")) {
        let _ = file.take(CMD_MAX).read_to_end(&mut cmd);
    }
    let proc = Proc {
        name: text("comm")?.trim_end().to_owned(),
        cmd: String::from_utf8_lossy(&cmd)
            .replace('\0', " ")
            .trim_end()
            .to_owned(),
        uid: uid.split_whitespace().next()?.parse().ok()?,
        ticks: stat.ticks,
        rss: pages * page,
        io: text("io").and_then(|t| io_bytes(&t)),
    };
    Some((stat.start, proc))
}

/// comm, the second field, may hold spaces and ")": the fields after it start at the last ")".
fn parse_stat(text: &str) -> Option<Stat> {
    let (_, rest) = text.rsplit_once(')')?;
    let fields: Vec<&str> = rest.split_whitespace().collect();
    let n = |i: usize| fields.get(i)?.parse::<u64>().ok();
    Some(Stat {
        flags: n(6)?,
        ticks: n(11)? + n(12)?,
        start: n(19)?,
    })
}

fn io_bytes(text: &str) -> Option<(u64, u64)> {
    let n = |name| {
        let rest = text.lines().find_map(|l| l.strip_prefix(name))?;
        rest.trim().parse().ok()
    };
    Some((n("read_bytes:")?, n("write_bytes:")?))
}

fn users(passwd: &str) -> HashMap<u32, String> {
    let user = |line: &str| {
        let mut fields = line.split(':');
        let name = fields.next()?;
        Some((fields.nth(1)?.parse().ok()?, name.to_owned()))
    };
    passwd.lines().filter_map(user).collect()
}

fn rows(now: &Sample, last: Option<&Sample>, users: &HashMap<u32, String>, me: u32) -> Vec<Value> {
    let last = last.filter(|l| now.at.duration_since(l.at) <= STALE);
    let elapsed = last.map(|l| now.at.duration_since(l.at).as_secs_f64());
    let total = last.map(|l| now.total.saturating_sub(l.total));
    let per_second = |now: u64, then: u64| {
        let secs = elapsed.filter(|&s| s > 0.0)?;
        Some(now.saturating_sub(then) as f64 / secs)
    };
    let row = |(&(pid, start), p): (&(i32, u64), &Proc)| {
        let before = last.and_then(|l| l.procs.get(&(pid, start)));
        let cpu = before
            .zip(total.filter(|&t| t > 0))
            .map(|(b, t)| p.ticks.saturating_sub(b.ticks) as f64 / t as f64);
        let io = before.and_then(|b| b.io).zip(p.io);
        let user = users
            .get(&p.uid)
            .cloned()
            .unwrap_or_else(|| p.uid.to_string());
        json!({
            "pid": pid,
            "start": start,
            "name": p.name,
            "cmd": p.cmd,
            "user": user,
            "own": p.uid == me,
            "cpu": cpu,
            "mem": p.rss,
            "read": io.and_then(|((r0, _), (r1, _))| per_second(r1, r0)),
            "write": io.and_then(|((_, w0), (_, w1))| per_second(w1, w0)),
        })
    };
    now.procs.iter().map(row).collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::PathBuf;

    /// A fake /proc, removed at the end.
    struct Root(PathBuf);
    impl Root {
        fn new(name: &str) -> Root {
            let dir =
                std::env::temp_dir().join(format!("kaericed-{}-procs-{name}", std::process::id()));
            let _ = fs::remove_dir_all(&dir);
            fs::create_dir_all(&dir).unwrap();
            Root(dir).total(1000)
        }
        /// Ticks of all CPUs.
        fn total(self, ticks: u64) -> Root {
            let line = format!("cpu  {ticks} 0 0 0 0 0 0 0 0 0\ncpu0 1 0 0 0 0 0 0 0 0 0\n");
            fs::write(self.0.join("stat"), line).unwrap();
            self
        }
        fn process(
            self,
            pid: i32,
            comm: &str,
            flags: u64,
            ticks: u64,
            start: u64,
            uid: u32,
        ) -> Root {
            let dir = self.0.join(pid.to_string());
            fs::create_dir_all(&dir).unwrap();
            let stat = format!(
                "{pid} ({comm}) S 1 1 1 0 -1 {flags} 0 0 0 0 {ticks} 0 0 0 20 0 1 0 {start} 100 25 rest\n"
            );
            fs::write(dir.join("stat"), stat).unwrap();
            fs::write(dir.join("statm"), "100 25 10 1 0 20 0\n").unwrap();
            fs::write(
                dir.join("status"),
                format!("Name:\t{comm}\nUid:\t{uid}\t{uid}\t{uid}\t{uid}\n"),
            )
            .unwrap();
            fs::write(dir.join("comm"), format!("{comm}\n")).unwrap();
            fs::write(dir.join("cmdline"), format!("/usr/bin/{comm}\0--flag\0")).unwrap();
            self
        }
        fn io(self, pid: i32, read: u64, write: u64) -> Root {
            let text = format!("rchar: 1\nwchar: 1\nread_bytes: {read}\nwrite_bytes: {write}\n");
            fs::write(self.0.join(pid.to_string()).join("io"), text).unwrap();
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

    fn rows_of(now: &Sample, last: Option<&Sample>) -> Vec<Value> {
        rows(now, last, &HashMap::new(), 1000)
    }

    fn page() -> f64 {
        rustix::param::page_size() as f64
    }

    #[test]
    fn stat_with_odd_comm() {
        let stat =
            parse_stat("7 (a) (b) S 1 1 1 0 -1 64 0 0 0 0 30 12 0 0 20 0 1 0 555 1 2\n").unwrap();
        assert_eq!((stat.flags, stat.ticks, stat.start), (64, 42, 555));
        assert!(parse_stat("7 (cut").is_none());
    }

    #[test]
    fn kernel_threads_skipped() {
        let root = Root::new("kthread")
            .process(2, "kthreadd", 0x0020_0040, 0, 1, 0)
            .process(300, "fish", 0x0040_0100, 0, 50, 1000);
        let rows = rows_of(&root.sample(Instant::now()), None);
        assert_eq!(rows.len(), 1);
        assert_eq!(rows[0]["name"], "fish");
        assert_eq!(rows[0]["cmd"], "/usr/bin/fish --flag");
    }

    #[test]
    fn first_sample_has_no_rates() {
        let root = Root::new("first")
            .process(300, "fish", 0, 5, 50, 1000)
            .io(300, 10, 10);
        let rows = rows_of(&root.sample(Instant::now()), None);
        assert_eq!(rows[0]["cpu"], Value::Null);
        assert_eq!(rows[0]["read"], Value::Null);
        assert_eq!(rows[0]["write"], Value::Null);
        assert_eq!(rows[0]["mem"].as_f64(), Some(25.0 * page()));
    }

    #[test]
    fn rates_over_real_time() {
        let at = Instant::now();
        let root = Root::new("rates")
            .process(300, "fish", 0, 50, 7, 1000)
            .io(300, 100, 900);
        let before = root.sample(at);
        let root = root
            .total(2000)
            .process(300, "fish", 0, 150, 7, 1000)
            .io(300, 4196, 900);
        let rows = rows_of(&root.sample(at + Duration::from_secs(2)), Some(&before));
        assert_eq!(rows[0]["cpu"].as_f64(), Some(0.1));
        assert_eq!(rows[0]["read"].as_f64(), Some(2048.0));
        assert_eq!(rows[0]["write"].as_f64(), Some(0.0));
    }

    #[test]
    fn new_pid_reused_is_new() {
        let at = Instant::now();
        let root = Root::new("reused").process(300, "fish", 0, 50, 7, 1000);
        let before = root.sample(at);
        let root = root.total(2000).process(300, "bash", 0, 900, 8, 1000);
        let rows = rows_of(&root.sample(at + Duration::from_secs(2)), Some(&before));
        assert_eq!(
            (rows[0]["name"].as_str(), rows[0]["start"].as_u64()),
            (Some("bash"), Some(8))
        );
        assert_eq!(rows[0]["cpu"], Value::Null);
    }

    #[test]
    fn old_sample_dropped() {
        let at = Instant::now();
        let root = Root::new("old").process(300, "fish", 0, 50, 7, 1000);
        let before = root.sample(at);
        let root = root.total(2000).process(300, "fish", 0, 150, 7, 1000);
        let rows = rows_of(&root.sample(at + Duration::from_secs(11)), Some(&before));
        assert_eq!(rows[0]["cpu"], Value::Null);
    }

    #[test]
    fn unreadable_io_is_null() {
        let at = Instant::now();
        let root = Root::new("noio").process(1, "systemd", 0, 50, 1, 0);
        let before = root.sample(at);
        let root = root.total(2000);
        let rows = rows_of(&root.sample(at + Duration::from_secs(2)), Some(&before));
        assert_eq!(rows.len(), 1);
        assert_eq!(rows[0]["cpu"].as_f64(), Some(0.0));
        assert_eq!(rows[0]["read"], Value::Null);
        assert_eq!(rows[0]["write"], Value::Null);
    }

    #[test]
    fn user_names() {
        let users = users("root:x:0:0::/root:/bin/sh\nbroken\n");
        let root = Root::new("users")
            .process(1, "systemd", 0, 0, 1, 0)
            .process(300, "fish", 0, 0, 50, 4321);
        let mut rows = rows(&root.sample(Instant::now()), None, &users, 4321);
        rows.sort_by_key(|row| row["pid"].as_i64());
        assert_eq!(
            (rows[0]["user"].as_str(), rows[0]["own"].as_bool()),
            (Some("root"), Some(false))
        );
        assert_eq!(
            (rows[1]["user"].as_str(), rows[1]["own"].as_bool()),
            (Some("4321"), Some(true))
        );
    }

    /// A process of this test's own: the only kind a test may signal.
    fn child() -> std::process::Child {
        std::process::Command::new("sleep")
            .arg("30")
            .spawn()
            .unwrap()
    }

    fn start_of(pid: u32) -> u64 {
        let stat = fs::read_to_string(format!("/proc/{pid}/stat")).unwrap();
        parse_stat(&stat).unwrap().start
    }

    #[test]
    fn wrong_start_is_gone() {
        let mut child = child();
        let pid = child.id();
        let answer = send(Path::new("/proc"), pid as i32, start_of(pid) + 1, true);
        assert_eq!(answer, Err("Gone".into()));
        assert!(
            child.try_wait().unwrap().is_none(),
            "another process must live on"
        );
        child.kill().unwrap();
        child.wait().unwrap();
    }

    #[test]
    fn term_and_kill() {
        use std::os::unix::process::ExitStatusExt;
        for (force, number) in [(false, 15), (true, 9)] {
            let mut child = child();
            let pid = child.id();
            assert_eq!(
                send(Path::new("/proc"), pid as i32, start_of(pid), force),
                Ok(())
            );
            assert_eq!(
                child.wait().unwrap().signal(),
                Some(number),
                "force {force}"
            );
        }
    }

    #[test]
    fn errno_codes() {
        use rustix::io::Errno;
        assert_eq!(code(Errno::SRCH), "Gone");
        assert_eq!(code(Errno::PERM), "Denied");
        assert_eq!(code(Errno::IO), "Failed");
    }

    #[test]
    fn bad_args() {
        // a pid above pid_max: even a broken check cannot signal anyone
        let pid = 999_999_999;
        for args in [
            json!({}),
            json!({"pid": 0, "start": 1, "force": false}),
            json!({"pid": -5, "start": 1, "force": false}),
            json!({"pid": pid.to_string(), "start": 1, "force": false}),
            json!({"pid": pid, "start": -1, "force": false}),
            json!({"pid": pid, "start": 1}),
        ] {
            assert_eq!(signal(&args), Err("InvalidArgs".into()), "{args}");
        }
    }

    #[tokio::test]
    async fn reads_this_machine() {
        list().await.unwrap();
        // long enough for /proc/stat to move on
        tokio::time::sleep(Duration::from_millis(100)).await;
        let now = list().await.unwrap();
        let me = std::process::id() as i64;
        let row = now["procs"]
            .as_array()
            .unwrap()
            .iter()
            .find(|row| row["pid"].as_i64() == Some(me));
        let row = row.expect("this test's own process");
        assert_eq!(row["own"], true);
        assert!(row["mem"].as_f64().unwrap() > 0.0);
        assert!(row["cpu"].as_f64().is_some());
    }
}
