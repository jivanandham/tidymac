use colored::*;
use rayon::prelude::*;
use std::path::PathBuf;

use crate::common::format;
use crate::scanner::walker;

/// Category of disk usage
#[derive(Debug, Clone)]
pub struct UsageCategory {
    pub name: String,
    pub icon: &'static str,
    pub path: PathBuf,
    pub size: u64,
    pub color: CategoryColor,
}

#[derive(Debug, Clone)]
pub enum CategoryColor {
    Blue,
    Green,
    Yellow,
    Red,
    Cyan,
    Magenta,
    White,
}

/// Complete disk usage breakdown
#[derive(Debug, Clone)]
pub struct DiskUsage {
    pub total_capacity: u64,
    pub used: u64,
    pub available: u64,
    pub categories: Vec<UsageCategory>,
    pub mount_point: String,
}

/// Capacity of the startup disk (total, used, available). Instant.
pub fn volume_usage() -> (u64, u64, u64) {
    let (total, available) = get_disk_info("/");
    (total, total.saturating_sub(available), available)
}

/// Analyze disk usage and categorize by directory. Walks every category, which
/// can take a while; use [`volume_usage`] for just the totals.
pub fn analyze_disk_usage() -> DiskUsage {
    let home = dirs::home_dir().unwrap_or_default();
    let (total, used, available) = volume_usage();

    use CategoryColor::*;
    let mut targets: Vec<(String, &'static str, PathBuf, CategoryColor)> = [
        ("Applications", "📱", PathBuf::from("/Applications"), Blue),
        ("Documents", "📄", home.join("Documents"), Green),
        ("Desktop", "🖥️", home.join("Desktop"), Cyan),
        ("Downloads", "📥", home.join("Downloads"), Yellow),
        ("Pictures", "🖼️", home.join("Pictures"), Magenta),
        ("Music", "🎵", home.join("Music"), Cyan),
        ("Movies", "🎬", home.join("Movies"), Red),
        ("Developer", "🔧", home.join("Developer"), Green),
        (
            "Developer Tools Data",
            "🔨",
            home.join("Library/Developer"),
            Green,
        ),
        ("Library Caches", "📁", home.join("Library/Caches"), Yellow),
        (
            "App Containers",
            "📦",
            home.join("Library/Containers"),
            White,
        ),
        (
            "Library App Support",
            "📁",
            home.join("Library/Application Support"),
            White,
        ),
    ]
    .into_iter()
    .map(|(name, icon, path, color)| (name.to_string(), icon, path, color))
    .collect();

    // The folder where projects live, if there is one with a common name.
    let dev_dirs = [
        "Projects",
        "projects",
        "Code",
        "code",
        "repos",
        "src",
        "workspace",
        "dev",
    ];
    if let Some(name) = dev_dirs.iter().find(|d| home.join(d).is_dir()) {
        targets.push((format!("~/{}", name), "💻", home.join(name), Green));
    }

    let mut categories: Vec<UsageCategory> = targets
        .into_par_iter()
        .filter(|(_, _, path, _)| path.exists())
        .map(|(name, icon, path, color)| UsageCategory {
            size: walker::dir_size(&path),
            name,
            icon,
            path,
            color,
        })
        .filter(|c| c.size > 0)
        .collect();
    categories.sort_by(|a, b| b.size.cmp(&a.size));

    DiskUsage {
        total_capacity: total,
        used,
        available,
        categories,
        mount_point: "/".to_string(),
    }
}

/// Get disk total and available space using statvfs-style approach
fn get_disk_info(mount: &str) -> (u64, u64) {
    let output = std::process::Command::new("df")
        .args(["-k", mount])
        .output();

    match output {
        Ok(out) => {
            let stdout = String::from_utf8_lossy(&out.stdout);
            // Parse second line: filesystem 1K-blocks used available capacity ...
            if let Some(line) = stdout.lines().nth(1) {
                let parts: Vec<&str> = line.split_whitespace().collect();
                if parts.len() >= 4 {
                    let total = parts[1].parse::<u64>().unwrap_or(0) * 1024;
                    let available = parts[3].parse::<u64>().unwrap_or(0) * 1024;
                    return (total, available);
                }
            }
            (0, 0)
        }
        Err(_) => (0, 0),
    }
}

/// Print the storage visualization
pub fn print_viz(usage: &DiskUsage) {
    let bar_width: usize = 40;

    println!();
    println!("  💾 Storage Overview");
    println!("{}", "─".repeat(65).dimmed());
    println!();

    // Overall disk usage bar
    let used_frac = if usage.total_capacity > 0 {
        usage.used as f64 / usage.total_capacity as f64
    } else {
        0.0
    };

    let filled = (used_frac * bar_width as f64).round() as usize;
    let empty = bar_width.saturating_sub(filled);

    let bar_color = if used_frac > 0.9 {
        "━".repeat(filled).red()
    } else if used_frac > 0.75 {
        "━".repeat(filled).yellow()
    } else {
        "━".repeat(filled).green()
    };

    println!(
        "  {} / {}  ({:.1}% used)",
        format::format_size(usage.used),
        format::format_size(usage.total_capacity),
        used_frac * 100.0,
    );
    println!(
        "  {}{}  {} available",
        bar_color,
        "━".repeat(empty).dimmed(),
        format::format_size(usage.available).cyan(),
    );
    println!();

    // Category breakdown
    println!("  📊 Category Breakdown");
    println!("{}", "─".repeat(65).dimmed());
    println!();

    // Bars are relative to the largest row, "Other" included — it is often the
    // largest, and the only one when no category could be measured.
    let categorized: u64 = usage.categories.iter().map(|c| c.size).sum();
    let other = usage.used.saturating_sub(categorized);
    let max_size = usage
        .categories
        .first()
        .map(|c| c.size)
        .unwrap_or(0)
        .max(other)
        .max(1);

    for cat in &usage.categories {
        let frac = cat.size as f64 / max_size as f64;
        let bar_len = (frac * 25.0).round().max(1.0) as usize;
        let pct_of_disk = if usage.total_capacity > 0 {
            (cat.size as f64 / usage.total_capacity as f64) * 100.0
        } else {
            0.0
        };

        let bar = match cat.color {
            CategoryColor::Blue => "█".repeat(bar_len).blue(),
            CategoryColor::Green => "█".repeat(bar_len).green(),
            CategoryColor::Yellow => "█".repeat(bar_len).yellow(),
            CategoryColor::Red => "█".repeat(bar_len).red(),
            CategoryColor::Cyan => "█".repeat(bar_len).cyan(),
            CategoryColor::Magenta => "█".repeat(bar_len).magenta(),
            CategoryColor::White => "█".repeat(bar_len).white(),
        };

        println!(
            "  {} {:<25} {:<25} {:>10}  ({:.1}%)",
            cat.icon,
            format::truncate(&cat.name, 25),
            bar,
            format::format_size(cat.size),
            pct_of_disk,
        );
    }

    // "Other" category
    if other > 0 {
        let pct = if usage.total_capacity > 0 {
            (other as f64 / usage.total_capacity as f64) * 100.0
        } else {
            0.0
        };
        let frac = other as f64 / max_size as f64;
        let bar_len = (frac * 25.0).round().max(1.0) as usize;
        println!(
            "  📦 {:<25} {:<25} {:>10}  ({:.1}%)",
            "Other / System",
            "░".repeat(bar_len).dimmed(),
            format::format_size(other),
            pct,
        );
    }

    println!();
}

/// Print visualization as JSON
pub fn print_viz_json(usage: &DiskUsage) {
    let json = serde_json::json!({
        "mount_point": usage.mount_point,
        "total_capacity": usage.total_capacity,
        "used": usage.used,
        "available": usage.available,
        "used_percentage": if usage.total_capacity > 0 {
            (usage.used as f64 / usage.total_capacity as f64) * 100.0
        } else { 0.0 },
        "categories": usage.categories.iter().map(|c| {
            serde_json::json!({
                "name": c.name,
                "path": c.path.display().to_string(),
                "size": c.size,
                "percentage": if usage.total_capacity > 0 {
                    (c.size as f64 / usage.total_capacity as f64) * 100.0
                } else { 0.0 },
            })
        }).collect::<Vec<_>>(),
    });
    match serde_json::to_string_pretty(&json) {
        Ok(s) => println!("{}", s),
        Err(e) => eprintln!("Error: {}", e),
    }
}
