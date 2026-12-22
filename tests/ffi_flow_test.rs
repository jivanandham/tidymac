//! Scan, delete, undo and settings through the C interface the app uses.
//!
//! Everything happens in a temporary HOME, and only files this test wrote itself are
//! ever handed to a deleting function: `cargo test` must be harmless on a real Mac.
//! One test only, because HOME is process-wide.

use serde_json::{json, Value};
use std::ffi::{CStr, CString};
use std::fs;
use std::os::raw::c_char;
use std::path::Path;
use tidymac::cleaner::manifest::CleanManifest;
use tidymac::ffi::*;

fn c(s: &str) -> CString {
    CString::new(s).unwrap()
}

fn take(ptr: *mut c_char) -> Value {
    assert!(!ptr.is_null());
    let text = unsafe { CStr::from_ptr(ptr) }.to_str().unwrap().to_string();
    tidymac_free_string(ptr);
    serde_json::from_str(&text).unwrap()
}

fn scan() -> Value {
    take(tidymac_scan(c("quick").as_ptr()))
}

fn set(changes: Value) -> Value {
    take(tidymac_config_set(c(&changes.to_string()).as_ptr()))
}

fn write(path: &Path, bytes: usize) {
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    fs::write(path, vec![7u8; bytes]).unwrap();
}

#[test]
fn scan_delete_undo_and_settings() {
    let home = tempfile::tempdir().unwrap();
    let home = home.path().canonicalize().unwrap();
    std::env::set_var("HOME", &home);
    let cache = home.join("Library/Caches/com.example.a");
    write(&cache.join("data.bin"), 300_000);

    // Cancelling must not leak into the operations that follow.
    tidymac_cancel(c("scan").as_ptr());
    tidymac_cancel(c("duplicates").as_ptr());
    let first = scan();
    assert!(first["error"].is_null(), "{first}");
    assert!(first["total_reclaimable"].as_u64().unwrap() >= 300_000);
    assert!(first["items"].to_string().contains("com.example.a"));
    assert_eq!(take(tidymac_scan_progress())["active"], false);

    // Move two of our own files to the undo area, then bring them back.
    let a = home.join("Documents/a.bin");
    let b = home.join("Documents/b.bin");
    write(&a, 30_000);
    write(&b, 20_000);
    let request = json!({ "paths": [&a, &b], "mode": "soft", "label": "test" });
    let deleted = take(tidymac_delete_paths(c(&request.to_string()).as_ptr()));
    assert!(deleted["error"].is_null(), "{deleted}");
    assert!(!a.exists() && !b.exists(), "{deleted}");
    assert_eq!(take(tidymac_staging_status())["session_count"], 1);
    let session = deleted["session_id"].as_str().unwrap().to_string();

    // A newer file sits where `a` belongs. It must survive, and the staged `a` must
    // stay undoable rather than vanish with a session marked as restored.
    write(&a, 10);
    let undo = take(tidymac_undo_session(c(&session).as_ptr()));
    assert!(b.exists(), "{undo}");
    assert_eq!(fs::metadata(&a).unwrap().len(), 10, "{undo}");
    assert_eq!(undo["remaining"], 1, "{undo}");
    fs::rename(&a, home.join("Documents/newer.bin")).unwrap();
    let again = take(tidymac_undo_session(c(&session).as_ptr()));
    assert_eq!(again["remaining"], 0, "{again}");
    assert_eq!(fs::metadata(&a).unwrap().len(), 30_000);

    // A 1.1 session marked as restored although a file is still staged is reopened,
    // and doesn't expire.
    let c_file = home.join("Documents/c.bin");
    write(&c_file, 5_000);
    let request = json!({ "paths": [&c_file], "mode": "soft", "label": "test" });
    let deleted = take(tidymac_delete_paths(c(&request.to_string()).as_ptr()));
    let old = deleted["session_id"].as_str().unwrap().to_string();
    let mut manifest = CleanManifest::load_from_session(&old).unwrap();
    manifest.expires_at = Some(chrono::Utc::now() - chrono::Duration::days(30));
    manifest.mark_restored().unwrap();
    let reopened = CleanManifest::load_from_session(&old).unwrap();
    assert!(!reopened.restored && !reopened.is_expired());
    let undo = take(tidymac_undo_session(c(&old).as_ptr()));
    assert_eq!(undo["remaining"], 0, "{undo}");
    assert!(c_file.exists());

    // Session ids are never paths. Checked on the validator, which deletes nothing.
    for bad in ["../../Documents", "..", "/", "", "a/b"] {
        assert!(CleanManifest::session_dir(bad).is_err(), "{bad:?}");
    }
    assert!(CleanManifest::session_dir(&session).is_ok());

    // Settings are validated and saved all or nothing.
    let bad = set(json!({ "staging_retention_days": 14, "stale_days": 0 }));
    assert!(bad["error"].is_string(), "{bad}");
    assert_eq!(take(tidymac_config_get())["staging_retention_days"], 7);
    let good = set(json!({
        "staging_retention_days": 14,
        "stale_days": 45,
        "use_custom_thresholds": false,
        "exclude_paths": [&cache],
    }));
    assert_eq!(good["staging_retention_days"], 14, "{good}");
    assert_eq!(good["use_custom_thresholds"], false);

    // Exclusions apply to the next scan.
    assert!(!scan()["items"].to_string().contains("com.example.a"));
}
