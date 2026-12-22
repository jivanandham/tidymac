//! Cancellation of long-running operations.
//!
//! Each cancellable operation has its own flag. A shared flag used to leak
//! between operations: after cancelling a scan, every later size measurement
//! (dashboard, apps, privacy…) stopped early and reported almost nothing until
//! the next scan reset it. Work that isn't cancellable uses
//! [`CancelToken::never`] and is unaffected by any flag.

use std::sync::atomic::{AtomicBool, Ordering};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Operation {
    Scan,
    DiskMap,
    Duplicates,
}

static SCAN: AtomicBool = AtomicBool::new(false);
static DISK_MAP: AtomicBool = AtomicBool::new(false);
static DUPLICATES: AtomicBool = AtomicBool::new(false);

impl Operation {
    fn flag(self) -> &'static AtomicBool {
        match self {
            Operation::Scan => &SCAN,
            Operation::DiskMap => &DISK_MAP,
            Operation::Duplicates => &DUPLICATES,
        }
    }

    pub fn parse(s: &str) -> Option<Self> {
        match s {
            "scan" => Some(Operation::Scan),
            "disk_map" => Some(Operation::DiskMap),
            "duplicates" => Some(Operation::Duplicates),
            _ => None,
        }
    }

    /// Clear a cancellation left over from an earlier run.
    pub fn begin(self) {
        self.flag().store(false, Ordering::SeqCst);
    }

    /// Ask the running operation to stop.
    pub fn cancel(self) {
        self.flag().store(true, Ordering::SeqCst);
    }

    pub fn is_cancelled(self) -> bool {
        self.flag().load(Ordering::Relaxed)
    }
}

/// Which operation (if any) can interrupt a piece of work.
#[derive(Debug, Clone, Copy, Default)]
pub struct CancelToken(Option<Operation>);

impl CancelToken {
    pub fn never() -> Self {
        Self(None)
    }

    pub fn of(op: Operation) -> Self {
        Self(Some(op))
    }

    pub fn is_cancelled(&self) -> bool {
        self.0.map(Operation::is_cancelled).unwrap_or(false)
    }
}
