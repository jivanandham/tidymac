use assert_cmd::Command;
use predicates::prelude::*;

/// Runs with an empty HOME, so that tests neither touch nor depend on the
/// undo area, settings and files of whoever runs them.
fn tidymac() -> Command {
    static HOME: std::sync::OnceLock<tempfile::TempDir> = std::sync::OnceLock::new();
    let home = HOME.get_or_init(|| {
        let dir = tempfile::tempdir().unwrap();
        std::fs::create_dir_all(dir.path().join("Library/Caches")).unwrap();
        dir
    });
    let mut command = Command::cargo_bin("tidymac").unwrap();
    command.env("HOME", home.path());
    command
}

// ─── Help & version ──────────────────────────────────────────────────────────

#[test]
fn test_help_flag() {
    tidymac()
        .arg("--help")
        .assert()
        .success()
        .stdout(predicate::str::contains("developer caches"))
        .stdout(predicate::str::contains("scan"))
        .stdout(predicate::str::contains("clean"))
        .stdout(predicate::str::contains("dup"))
        .stdout(predicate::str::contains("apps"))
        .stdout(predicate::str::contains("startup"))
        .stdout(predicate::str::contains("privacy"))
        .stdout(predicate::str::contains("viz"))
        .stdout(predicate::str::contains("undo"))
        .stdout(predicate::str::contains("purge"));
}

#[test]
fn test_version_flag() {
    tidymac()
        .arg("--version")
        .assert()
        .success()
        .stdout(predicate::str::contains("tidymac"));
}

// ─── Scan command ────────────────────────────────────────────────────────────

#[test]
fn test_scan_quiet_mode() {
    tidymac().args(["scan", "--quiet"]).assert().success();
}

#[test]
fn test_scan_json_output() {
    tidymac()
        .args(["scan", "--format", "json"])
        .assert()
        .success()
        .stdout(predicate::str::contains("total_reclaimable"));
}

#[test]
fn test_scan_with_profile() {
    tidymac()
        .args(["scan", "--profile", "quick"])
        .assert()
        .success();
}

#[test]
fn test_scan_invalid_profile() {
    tidymac()
        .args(["scan", "--profile", "nonexistent_xyz"])
        .assert()
        .failure()
        .stderr(predicate::str::contains("not found"));
}

// ─── Config command ──────────────────────────────────────────────────────────

#[test]
fn test_config_show() {
    tidymac()
        .args(["config", "show"])
        .assert()
        .success()
        .stdout(predicate::str::contains("staging_retention_days"));
}

// ─── Status command ──────────────────────────────────────────────────────────

#[test]
fn test_status() {
    tidymac()
        .arg("status")
        .assert()
        .success()
        .stdout(predicate::str::contains("TidyMac Status"));
}

// ─── Undo command ────────────────────────────────────────────────────────────

#[test]
fn test_undo_list() {
    tidymac().args(["undo", "--list"]).assert().success();
}

#[test]
fn test_undo_no_flags_shows_help() {
    tidymac()
        .arg("undo")
        .assert()
        .success()
        .stdout(predicate::str::contains("Undo"));
}

// ─── Purge command ───────────────────────────────────────────────────────────

#[test]
fn test_purge_no_flags_shows_help() {
    tidymac()
        .arg("purge")
        .assert()
        .success()
        .stdout(predicate::str::contains("Purge"));
}

#[test]
fn test_purge_expired() {
    tidymac().args(["purge", "--expired"]).assert().success();
}

// ─── Apps command ────────────────────────────────────────────────────────────

#[test]
fn test_apps_list() {
    tidymac()
        .args(["apps", "list"])
        .assert()
        .success()
        .stdout(predicate::str::contains("Installed Applications"));
}

#[test]
fn test_apps_list_json() {
    tidymac()
        .args(["apps", "list", "--format", "json"])
        .assert()
        .success()
        .stdout(predicate::str::starts_with("["));
}

#[test]
fn test_apps_info_nonexistent() {
    tidymac()
        .args(["apps", "info", "ThisAppDoesNotExist12345"])
        .assert()
        .success()
        .stdout(predicate::str::contains("No app found"));
}

// ─── Startup command ─────────────────────────────────────────────────────────

#[test]
fn test_startup_list() {
    tidymac().args(["startup", "list"]).assert().success();
}

// ─── Privacy command ─────────────────────────────────────────────────────────

#[test]
fn test_privacy_scan() {
    tidymac()
        .args(["privacy", "scan"])
        .assert()
        .success()
        .stdout(predicate::str::contains("Privacy"));
}

#[test]
fn test_privacy_scan_json() {
    tidymac()
        .args(["privacy", "scan", "--format", "json"])
        .assert()
        .success()
        .stdout(predicate::str::contains("browser_profiles"));
}

// ─── Viz command ─────────────────────────────────────────────────────────────

#[test]
fn test_viz() {
    tidymac()
        .arg("viz")
        .assert()
        .success()
        .stdout(predicate::str::contains("Storage"));
}

#[test]
fn test_viz_json() {
    tidymac()
        .args(["viz", "--format", "json"])
        .assert()
        .success()
        .stdout(predicate::str::contains("total_capacity"));
}

// ─── Clean command (dry-run only in tests) ───────────────────────────────────

#[test]
fn test_clean_dry_run() {
    tidymac()
        .args(["clean", "--dry-run", "--profile", "quick"])
        .assert()
        .success();
}

// ─── Dup command ─────────────────────────────────────────────────────────────

#[test]
fn test_dup_nonexistent_path() {
    tidymac()
        .args(["dup", "/nonexistent/path/xyz123"])
        .assert()
        .failure()
        .stderr(predicate::str::contains("does not exist"));
}

// ─── Invalid commands ────────────────────────────────────────────────────────

#[test]
fn test_no_subcommand_shows_help() {
    tidymac()
        .assert()
        .failure()
        .stderr(predicate::str::contains("Usage"));
}

#[test]
fn test_map_on_temp_dir() {
    let dir = tempfile::TempDir::new().unwrap();
    std::fs::write(dir.path().join("a.bin"), vec![0u8; 8192]).unwrap();
    tidymac()
        .args(["map", dir.path().to_str().unwrap(), "--format", "json"])
        .assert()
        .success()
        .stdout(predicate::str::contains("\"children\""));
}

#[test]
fn test_system_data_json() {
    tidymac()
        .args(["system-data", "--format", "json"])
        .assert()
        .success()
        .stdout(predicate::str::contains("entries"));
}

#[test]
fn test_apps_orphans_json() {
    tidymac()
        .args(["apps", "orphans", "--format", "json"])
        .assert()
        .success()
        .stdout(predicate::str::starts_with("["));
}

#[test]
fn test_schedule_status() {
    tidymac().args(["schedule", "status"]).assert().success();
}

#[test]
fn test_apps_remove_requires_exact_match() {
    tidymac()
        .args(["apps", "remove", "a", "--dry-run"])
        .assert()
        .success()
        .stdout(
            predicate::str::contains("doesn't identify a single app")
                .or(predicate::str::contains("No app found")),
        );
}

// ─── JSON mode ───────────────────────────────────────────────────────────────

/// `--format json` promises that stdout is one JSON document, whatever the state.
/// Read-only commands only.
#[test]
fn test_json_mode_prints_only_json() {
    let home = tempfile::tempdir().unwrap();
    std::fs::create_dir_all(home.path().join("Library/Caches")).unwrap();
    let check = |command: &str| {
        let out = tidymac()
            .env("HOME", home.path())
            .args(["--format", "json"])
            .args(command.split(' '))
            .output()
            .unwrap();
        assert!(out.status.success(), "{command}: {out:?}");
        let parsed: Result<serde_json::Value, _> = serde_json::from_slice(&out.stdout);
        assert!(
            parsed.is_ok(),
            "{command}: {}",
            String::from_utf8_lossy(&out.stdout)
        );
    };
    let commands = [
        "scan",
        "scan --no-cache",
        "clean --dry-run",
        "viz",
        "map",
        "dup",
        "privacy scan",
        "privacy clean --dry-run",
        "status",
        "schedule status",
        "docker",
        "undo --list",
        "config show",
        "apps list",
        "startup list",
        "system-data",
    ];
    // Some look at the whole Mac and take a while, so run four at a time.
    std::thread::scope(|scope| {
        for lane in 0..4 {
            let check = &check;
            scope.spawn(move || commands.iter().skip(lane).step_by(4).for_each(|c| check(c)));
        }
    });
}

#[test]
fn test_docker_volumes_needs_prune() {
    tidymac().args(["docker", "--volumes"]).assert().failure();
}

#[test]
fn test_config_set_rejects_nonsense() {
    let home = tempfile::tempdir().unwrap();
    for pair in [
        ["stale_days", "0"],
        ["staging_retention_days", "abc"],
        ["nope", "1"],
    ] {
        tidymac()
            .env("HOME", home.path())
            .args(["config", "set"])
            .args(pair)
            .assert()
            .failure();
    }
}
