use anyhow::{Context, Result};
use std::collections::HashSet;
use std::path::{Path, PathBuf};

/// A startup/login item on the system
#[derive(Debug, Clone)]
pub struct StartupItem {
    pub name: String,
    pub label: String,
    pub path: PathBuf,
    pub kind: StartupKind,
    pub enabled: bool,
    pub program: Option<String>,
    pub run_at_load: bool,
}

impl StartupItem {
    /// Only the user's own agents can be changed without administrator rights.
    pub fn can_toggle(&self) -> bool {
        self.kind == StartupKind::UserLaunchAgent
    }

    /// The program this item starts no longer exists — usually a leftover of an
    /// app that was deleted.
    pub fn program_missing(&self) -> bool {
        self.program
            .as_deref()
            .is_some_and(|p| p.starts_with('/') && !Path::new(p).exists())
    }
}

#[derive(Debug, Clone, PartialEq)]
pub enum StartupKind {
    UserLaunchAgent,
    SystemLaunchAgent,
    SystemLaunchDaemon,
}

impl std::fmt::Display for StartupKind {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            StartupKind::UserLaunchAgent => write!(f, "User Agent"),
            StartupKind::SystemLaunchAgent => write!(f, "System Agent"),
            StartupKind::SystemLaunchDaemon => write!(f, "System Daemon"),
        }
    }
}

/// Discover all startup items on the system
pub fn discover_startup_items() -> Vec<StartupItem> {
    let mut items = Vec::new();
    let home = dirs::home_dir().unwrap_or_default();
    // One launchctl call per domain, not one per item.
    let user_disabled = disabled_labels(&crate::common::sys::gui_domain());
    let system_disabled = disabled_labels("system");

    // User Launch Agents
    let user_agents = home.join("Library/LaunchAgents");
    scan_launch_dir(
        &user_agents,
        StartupKind::UserLaunchAgent,
        &user_disabled,
        &mut items,
    );

    // System Launch Agents
    scan_launch_dir(
        Path::new("/Library/LaunchAgents"),
        StartupKind::SystemLaunchAgent,
        &user_disabled,
        &mut items,
    );

    // System Launch Daemons
    scan_launch_dir(
        Path::new("/Library/LaunchDaemons"),
        StartupKind::SystemLaunchDaemon,
        &system_disabled,
        &mut items,
    );

    items.sort_by(|a, b| a.name.cmp(&b.name));
    items
}

/// Scan a LaunchAgents/Daemons directory
fn scan_launch_dir(
    dir: &Path,
    kind: StartupKind,
    overrides: &HashSet<String>,
    items: &mut Vec<StartupItem>,
) {
    if !dir.exists() {
        return;
    }

    let entries = match std::fs::read_dir(dir) {
        Ok(e) => e,
        Err(_) => return,
    };

    for entry in entries.filter_map(|e| e.ok()) {
        let path = entry.path();
        if path.extension().and_then(|e| e.to_str()) != Some("plist") {
            continue;
        }

        if let Some(item) = parse_launch_plist(&path, kind.clone(), overrides) {
            items.push(item);
        }
    }
}

/// Parse a launchd plist file
fn parse_launch_plist(
    path: &Path,
    kind: StartupKind,
    overrides: &HashSet<String>,
) -> Option<StartupItem> {
    let plist_val = plist::Value::from_file(path).ok()?;
    let dict = plist_val.as_dictionary()?;

    let label = dict
        .get("Label")
        .and_then(|v| v.as_string())
        .unwrap_or("unknown")
        .to_string();

    // Extract program path
    let program = dict
        .get("Program")
        .and_then(|v| v.as_string())
        .map(|s| s.to_string())
        .or_else(|| {
            dict.get("ProgramArguments")
                .and_then(|v| v.as_array())
                .and_then(|arr| arr.first())
                .and_then(|v| v.as_string())
                .map(|s| s.to_string())
        });

    let run_at_load = dict
        .get("RunAtLoad")
        .and_then(|v| v.as_boolean())
        .unwrap_or(false);

    // Check if disabled
    let disabled = dict
        .get("Disabled")
        .and_then(|v| v.as_boolean())
        .unwrap_or(false);

    let name = label.rsplit('.').next().unwrap_or(&label).to_string();

    let enabled = !(disabled || overrides.contains(&label));
    Some(StartupItem {
        name,
        label,
        path: path.to_path_buf(),
        kind,
        enabled,
        program,
        run_at_load,
    })
}

/// Labels switched off in a launchd domain.
fn disabled_labels(domain: &str) -> HashSet<String> {
    std::process::Command::new("/bin/launchctl")
        .args(["print-disabled", domain])
        .output()
        .map(|out| parse_disabled(&String::from_utf8_lossy(&out.stdout)))
        .unwrap_or_default()
}

/// Parse `launchctl print-disabled`: `"label" => disabled` (`=> true` before macOS 13).
fn parse_disabled(text: &str) -> HashSet<String> {
    text.lines()
        .filter_map(|line| {
            let (label, state) = line.trim().split_once(" => ")?;
            matches!(state.trim(), "disabled" | "true").then(|| label.trim_matches('"').to_string())
        })
        .collect()
}

/// Disable a startup item by label
pub fn disable_item(item: &StartupItem) -> Result<String> {
    if !item.enabled {
        return Ok(format!("'{}' is already disabled", item.label));
    }

    match item.kind {
        StartupKind::UserLaunchAgent => {
            // Use launchctl to disable
            let status = std::process::Command::new("/bin/launchctl")
                .args([
                    "disable",
                    &format!("{}/{}", crate::common::sys::gui_domain(), item.label),
                ])
                .status()
                .context("Failed to run launchctl")?;

            if status.success() {
                // Also unload if loaded
                let _ = std::process::Command::new("/bin/launchctl")
                    .args([
                        "bootout",
                        &format!("{}/{}", crate::common::sys::gui_domain(), item.label),
                    ])
                    .status();

                Ok(format!("Disabled '{}'", item.label))
            } else {
                anyhow::bail!("launchctl disable failed for '{}'", item.label)
            }
        }
        StartupKind::SystemLaunchAgent | StartupKind::SystemLaunchDaemon => {
            anyhow::bail!(
                "Cannot disable system item '{}'. Requires sudo.",
                item.label
            )
        }
    }
}

/// Enable a previously disabled startup item
pub fn enable_item(item: &StartupItem) -> Result<String> {
    if item.enabled {
        return Ok(format!("'{}' is already enabled", item.label));
    }

    match item.kind {
        StartupKind::UserLaunchAgent => {
            let status = std::process::Command::new("/bin/launchctl")
                .args([
                    "enable",
                    &format!("{}/{}", crate::common::sys::gui_domain(), item.label),
                ])
                .status()
                .context("Failed to run launchctl")?;

            if status.success() {
                // Also bootstrap (load) the service
                let _ = std::process::Command::new("/bin/launchctl")
                    .args([
                        "bootstrap",
                        &crate::common::sys::gui_domain(),
                        &item.path.display().to_string(),
                    ])
                    .status();

                Ok(format!("Enabled '{}'", item.label))
            } else {
                anyhow::bail!("launchctl enable failed for '{}'", item.label)
            }
        }
        StartupKind::SystemLaunchAgent | StartupKind::SystemLaunchDaemon => {
            anyhow::bail!("Cannot enable system item '{}'. Requires sudo.", item.label)
        }
    }
}

/// Find startup items: an exact label match wins; otherwise exact name
/// matches; otherwise case-insensitive partial matches (for listing only).
pub fn find_item_by_name<'a>(items: &'a [StartupItem], name: &str) -> Vec<&'a StartupItem> {
    if let Some(exact) = find_item_by_label(items, name) {
        return vec![exact];
    }
    let lower = name.to_lowercase();
    let exact_names: Vec<&StartupItem> = items
        .iter()
        .filter(|i| i.name.to_lowercase() == lower)
        .collect();
    if !exact_names.is_empty() {
        return exact_names;
    }
    items
        .iter()
        .filter(|i| {
            i.name.to_lowercase().contains(&lower) || i.label.to_lowercase().contains(&lower)
        })
        .collect()
}

/// Exact (case-sensitive) launchd label lookup — use this before changing anything.
pub fn find_item_by_label<'a>(items: &'a [StartupItem], label: &str) -> Option<&'a StartupItem> {
    items.iter().find(|i| i.label == label)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_print_disabled_output() {
        let text = "\tdisabled services = {\n\t\t\"com.a.off\" => disabled\n\t\t\"com.a.on\" => enabled\n\t\t\"com.old.off\" => true\n\t\t\"com.old.on\" => false\n\t}\n";
        let set = parse_disabled(text);
        assert_eq!(set.len(), 2);
        assert!(set.contains("com.a.off") && set.contains("com.old.off"));
    }

    #[test]
    fn flags_items_whose_program_is_gone() {
        let dir = tempfile::TempDir::new().unwrap();
        let plist = dir.path().join("com.example.gone.plist");
        std::fs::write(
            &plist,
            r#"<?xml version="1.0"?><plist version="1.0"><dict>
            <key>Label</key><string>com.example.gone</string>
            <key>ProgramArguments</key><array><string>/nonexistent/tool</string></array>
            <key>RunAtLoad</key><true/></dict></plist>"#,
        )
        .unwrap();
        let mut items = Vec::new();
        let off = HashSet::from(["com.example.gone".to_string()]);
        scan_launch_dir(dir.path(), StartupKind::UserLaunchAgent, &off, &mut items);
        assert_eq!(items.len(), 1);
        assert!(items[0].program_missing() && items[0].can_toggle() && items[0].run_at_load);
        assert!(!items[0].enabled);
    }
}
