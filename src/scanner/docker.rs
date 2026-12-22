use anyhow::{Context, Result};
use serde::{Deserialize, Serialize};

/// Check if Docker is installed
pub fn is_docker_installed() -> bool {
    crate::common::sys::tool_command("docker")
        .arg("--version")
        .output()
        .map(|o| o.status.success())
        .unwrap_or(false)
}

/// Check if Docker daemon is running
pub fn is_docker_running() -> bool {
    crate::common::sys::tool_command("docker")
        .args(["info", "--format", "{{.ServerVersion}}"])
        .output()
        .map(|o| o.status.success())
        .unwrap_or(false)
}

/// Docker disk usage breakdown
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DockerUsage {
    pub installed: bool,
    pub running: bool,
    pub images: DockerCategory,
    pub containers: DockerCategory,
    pub volumes: DockerCategory,
    pub build_cache: DockerCategory,
    pub total_size: u64,
    pub reclaimable: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DockerCategory {
    pub label: String,
    pub count: usize,
    pub size: u64,
    pub reclaimable: u64,
    pub details: Vec<DockerItem>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DockerItem {
    pub id: String,
    pub name: String,
    pub size: String,
    pub created: String,
    pub status: String,
}

impl DockerUsage {
    /// Create an empty usage report (Docker not available)
    pub fn unavailable() -> Self {
        Self {
            installed: false,
            running: false,
            images: DockerCategory::empty("Images"),
            containers: DockerCategory::empty("Containers"),
            volumes: DockerCategory::empty("Volumes"),
            build_cache: DockerCategory::empty("Build Cache"),
            total_size: 0,
            reclaimable: 0,
        }
    }
}

impl DockerCategory {
    pub fn empty(label: &str) -> Self {
        Self {
            label: label.to_string(),
            count: 0,
            size: 0,
            reclaimable: 0,
            details: Vec::new(),
        }
    }
}

/// Get full Docker disk usage breakdown
pub fn get_docker_usage() -> DockerUsage {
    if !is_docker_installed() {
        return DockerUsage::unavailable();
    }

    if !is_docker_running() {
        let mut usage = DockerUsage::unavailable();
        usage.installed = true;
        return usage;
    }

    let df = docker_df();
    let mut usage = DockerUsage {
        installed: true,
        running: true,
        images: get_image_info(&df),
        containers: get_container_info(&df),
        volumes: get_volume_info(&df),
        build_cache: get_build_cache_info(&df),
        total_size: 0,
        reclaimable: 0,
    };

    usage.total_size =
        usage.images.size + usage.containers.size + usage.volumes.size + usage.build_cache.size;
    // Volumes are left out on purpose: they hold data, and a normal prune keeps them.
    usage.reclaimable =
        usage.images.reclaimable + usage.containers.reclaimable + usage.build_cache.reclaimable;

    usage
}

/// Get Docker image information
fn get_image_info(df: &str) -> DockerCategory {
    let mut cat = DockerCategory::empty("Images");

    // List all images
    let output = crate::common::sys::tool_command("docker")
        .args([
            "images",
            "--format",
            "{{.ID}}\t{{.Repository}}:{{.Tag}}\t{{.Size}}\t{{.CreatedSince}}",
        ])
        .output();

    if let Ok(out) = output {
        if out.status.success() {
            let stdout = String::from_utf8_lossy(&out.stdout);
            for line in stdout.lines() {
                let parts: Vec<&str> = line.split('\t').collect();
                if parts.len() >= 4 {
                    cat.details.push(DockerItem {
                        id: parts[0].to_string(),
                        name: parts[1].to_string(),
                        size: parts[2].to_string(),
                        created: parts[3].to_string(),
                        status: String::new(),
                    });
                }
            }
            cat.count = cat.details.len();
        }
    }

    // Get total image size
    cat.size = df_size(df, "Images");

    // Dangling images are reclaimable
    let dangling_count = crate::common::sys::tool_command("docker")
        .args(["images", "-f", "dangling=true", "-q"])
        .output()
        .map(|o| {
            String::from_utf8_lossy(&o.stdout)
                .lines()
                .filter(|l| !l.is_empty())
                .count()
        })
        .unwrap_or(0);

    // Estimate reclaimable as percentage of dangling
    if cat.count > 0 && dangling_count > 0 {
        cat.reclaimable = cat.size * dangling_count as u64 / cat.count as u64;
    }

    cat
}

/// Get Docker container information
fn get_container_info(df: &str) -> DockerCategory {
    let mut cat = DockerCategory::empty("Containers");

    let output = crate::common::sys::tool_command("docker")
        .args([
            "ps",
            "-a",
            "--format",
            "{{.ID}}\t{{.Names}}\t{{.Size}}\t{{.CreatedAt}}\t{{.Status}}",
        ])
        .output();

    if let Ok(out) = output {
        if out.status.success() {
            let stdout = String::from_utf8_lossy(&out.stdout);
            for line in stdout.lines() {
                let parts: Vec<&str> = line.split('\t').collect();
                if parts.len() >= 5 {
                    cat.details.push(DockerItem {
                        id: parts[0].to_string(),
                        name: parts[1].to_string(),
                        size: parts[2].to_string(),
                        created: parts[3].to_string(),
                        status: parts[4].to_string(),
                    });
                }
            }
            cat.count = cat.details.len();
        }
    }

    cat.size = df_size(df, "Containers");

    // Stopped containers are reclaimable
    let stopped = cat
        .details
        .iter()
        .filter(|c| c.status.contains("Exited"))
        .count();
    if cat.count > 0 && stopped > 0 {
        cat.reclaimable = cat.size * stopped as u64 / cat.count as u64;
    }

    cat
}

/// Get Docker volume information
fn get_volume_info(df: &str) -> DockerCategory {
    let mut cat = DockerCategory::empty("Volumes");

    let output = crate::common::sys::tool_command("docker")
        .args(["volume", "ls", "--format", "{{.Name}}\t{{.Driver}}"])
        .output();

    if let Ok(out) = output {
        if out.status.success() {
            let stdout = String::from_utf8_lossy(&out.stdout);
            for line in stdout.lines() {
                let parts: Vec<&str> = line.split('\t').collect();
                if !parts.is_empty() {
                    cat.details.push(DockerItem {
                        id: String::new(),
                        name: parts[0].to_string(),
                        size: String::new(),
                        created: String::new(),
                        status: parts.get(1).unwrap_or(&"").to_string(),
                    });
                }
            }
            cat.count = cat.details.len();
        }
    }

    cat.size = df_size(df, "Local Volumes");
    // Dangling volumes are reclaimable
    let dangling = crate::common::sys::tool_command("docker")
        .args(["volume", "ls", "-f", "dangling=true", "-q"])
        .output()
        .map(|o| {
            String::from_utf8_lossy(&o.stdout)
                .lines()
                .filter(|l| !l.is_empty())
                .count()
        })
        .unwrap_or(0);

    if cat.count > 0 && dangling > 0 {
        cat.reclaimable = cat.size * dangling as u64 / cat.count as u64;
    }

    cat
}

/// Get Docker build cache information
fn get_build_cache_info(df: &str) -> DockerCategory {
    let mut cat = DockerCategory::empty("Build Cache");
    cat.size = df_size(df, "Build Cache");
    cat.reclaimable = cat.size;
    cat
}

/// Raw `docker system df` output (slow, so it's fetched once).
fn docker_df() -> String {
    run_docker_command(&[
        "system",
        "df",
        "--format",
        "{{.Type}}\t{{.Size}}\t{{.Reclaimable}}",
    ])
    .unwrap_or_default()
}

/// Size of one row (`Images`, `Containers`…) of `docker system df`.
fn df_size(df: &str, type_name: &str) -> u64 {
    df.lines()
        .filter_map(|line| line.split_once('\t'))
        .find(|(name, _)| *name == type_name)
        .and_then(|(_, rest)| rest.split('\t').next())
        .map(parse_size_string)
        .unwrap_or(0)
}

/// Parse Docker size strings like "2.5GB", "150MB", "1.2kB" (decimal units)
fn parse_size_string(s: &str) -> u64 {
    let s = s.trim();
    if s == "0B" || s.is_empty() {
        return 0;
    }

    // Split numeric part from unit
    let mut num_end = 0;
    for (i, c) in s.chars().enumerate() {
        if c.is_ascii_digit() || c == '.' {
            num_end = i + 1;
        } else {
            break;
        }
    }

    let num: f64 = s[..num_end].parse().unwrap_or(0.0);
    let unit = &s[num_end..].trim().to_uppercase();

    match unit.as_str() {
        "B" => num as u64,
        "KB" => (num * 1e3) as u64,
        "MB" => (num * 1e6) as u64,
        "GB" => (num * 1e9) as u64,
        "TB" => (num * 1e12) as u64,
        _ => num as u64,
    }
}

/// Result of a Docker prune operation
#[derive(Debug, serde::Serialize)]
pub struct DockerPruneReport {
    pub images_removed: usize,
    pub containers_removed: usize,
    pub volumes_removed: usize,
    pub build_cache_cleared: bool,
    pub bytes_freed: u64,
    pub errors: Vec<String>,
}

/// Remove stopped containers, dangling images and dangling build cache.
///
/// Unused volumes are removed only when `include_volumes` is set: they can hold
/// databases, and older Docker versions prune *named* volumes too.
pub fn prune(include_volumes: bool) -> Result<DockerPruneReport> {
    if !is_docker_running() {
        anyhow::bail!("Docker is not running");
    }

    let mut report = DockerPruneReport {
        images_removed: 0,
        containers_removed: 0,
        volumes_removed: 0,
        build_cache_cleared: false,
        bytes_freed: 0,
        errors: Vec::new(),
    };

    match run_docker_command(&["container", "prune", "-f"]) {
        Ok(out) => {
            report.containers_removed = listed_items(&out);
            report.bytes_freed += reclaimed_bytes(&out);
        }
        Err(e) => report.errors.push(format!("Container prune: {}", e)),
    }
    match run_docker_command(&["image", "prune", "-f"]) {
        Ok(out) => {
            report.images_removed = out.lines().filter(|l| l.starts_with("deleted:")).count();
            report.bytes_freed += reclaimed_bytes(&out);
        }
        Err(e) => report.errors.push(format!("Image prune: {}", e)),
    }
    if include_volumes {
        match run_docker_command(&["volume", "prune", "-f"]) {
            Ok(out) => {
                report.volumes_removed = listed_items(&out);
                report.bytes_freed += reclaimed_bytes(&out);
            }
            Err(e) => report.errors.push(format!("Volume prune: {}", e)),
        }
    }
    match run_docker_command(&["builder", "prune", "-f"]) {
        Ok(out) => {
            report.build_cache_cleared = true;
            report.bytes_freed += reclaimed_bytes(&out);
        }
        Err(e) => report.errors.push(format!("Builder prune: {}", e)),
    }

    Ok(report)
}

/// Items listed one per line between the `Deleted …:` heading and the total.
fn listed_items(output: &str) -> usize {
    output
        .lines()
        .filter(|l| !l.trim().is_empty() && !l.starts_with("Total") && !l.starts_with("Deleted"))
        .count()
}

/// The amount on the `Total reclaimed space: 1.2GB` (or `Total:`) line.
fn reclaimed_bytes(output: &str) -> u64 {
    output
        .lines()
        .filter(|l| l.starts_with("Total"))
        .filter_map(|l| l.split_once(':'))
        .map(|(_, size)| parse_size_string(size))
        .sum()
}

/// Run a docker command and return stdout
fn run_docker_command(args: &[&str]) -> Result<String> {
    let output = crate::common::sys::tool_command("docker")
        .args(args)
        .output()
        .context("Failed to run docker command")?;

    if output.status.success() {
        Ok(String::from_utf8_lossy(&output.stdout).to_string())
    } else {
        let stderr = String::from_utf8_lossy(&output.stderr);
        anyhow::bail!("docker {} failed: {}", args.join(" "), stderr)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_parse_size_string() {
        assert_eq!(parse_size_string("0B"), 0);
        assert_eq!(parse_size_string("100B"), 100);
        assert_eq!(parse_size_string("1kB"), 1000);
        assert_eq!(parse_size_string("1MB"), 1_000_000);
        assert_eq!(parse_size_string("1.5GB"), 1_500_000_000);
        assert_eq!(parse_size_string("2.5MB"), 2_500_000);
        assert_eq!(parse_size_string(""), 0);
    }

    #[test]
    fn parses_df_and_prune_output() {
        let df = "Images\t2.5GB\t1GB (40%)\nLocal Volumes\t10MB\t0B (0%)\nBuild Cache\t0B\t0B\n";
        assert_eq!(df_size(df, "Images"), 2_500_000_000);
        assert_eq!(df_size(df, "Local Volumes"), 10_000_000);
        assert_eq!(df_size(df, "Containers"), 0);

        let out = "Deleted Containers:\nabc123\ndef456\n\nTotal reclaimed space: 1.5MB\n";
        assert_eq!(listed_items(out), 2);
        assert_eq!(reclaimed_bytes(out), 1_500_000);
        assert_eq!(reclaimed_bytes("Total:\t3kB\n"), 3_000);
    }

    #[test]
    fn test_docker_unavailable() {
        let usage = DockerUsage::unavailable();
        assert!(!usage.installed);
        assert!(!usage.running);
        assert_eq!(usage.total_size, 0);
    }
}
