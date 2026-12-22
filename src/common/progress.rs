//! Live progress of the current scan, polled by the GUI.

use std::sync::atomic::{AtomicBool, AtomicU64, AtomicUsize, Ordering};
use std::sync::Mutex;

static ACTIVE: AtomicBool = AtomicBool::new(false);
static DONE: AtomicUsize = AtomicUsize::new(0);
static TOTAL: AtomicUsize = AtomicUsize::new(0);
static BYTES: AtomicU64 = AtomicU64::new(0);
static PHASE: Mutex<String> = Mutex::new(String::new());

#[derive(Debug, Clone, serde::Serialize)]
pub struct ScanProgress {
    pub active: bool,
    pub completed: usize,
    pub total: usize,
    /// Bytes found so far.
    pub bytes_found: u64,
    /// What is being scanned right now.
    pub phase: String,
}

/// Marks a scan as running; reset when dropped, also on errors and panics.
pub struct ProgressGuard(());

impl Drop for ProgressGuard {
    fn drop(&mut self) {
        ACTIVE.store(false, Ordering::Relaxed);
    }
}

pub fn start(total: usize) -> ProgressGuard {
    DONE.store(0, Ordering::Relaxed);
    TOTAL.store(total, Ordering::Relaxed);
    BYTES.store(0, Ordering::Relaxed);
    phase("");
    ACTIVE.store(true, Ordering::Relaxed);
    ProgressGuard(())
}

pub fn phase(name: &str) {
    if let Ok(mut p) = PHASE.lock() {
        p.clear();
        p.push_str(name);
    }
}

pub fn step(bytes: u64) {
    BYTES.fetch_add(bytes, Ordering::Relaxed);
    DONE.fetch_add(1, Ordering::Relaxed);
}

pub fn snapshot() -> ScanProgress {
    ScanProgress {
        active: ACTIVE.load(Ordering::Relaxed),
        completed: DONE.load(Ordering::Relaxed),
        total: TOTAL.load(Ordering::Relaxed),
        bytes_found: BYTES.load(Ordering::Relaxed),
        phase: PHASE.lock().map(|p| p.clone()).unwrap_or_default(),
    }
}
