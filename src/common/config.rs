use anyhow::{Context, Result};
use serde::{Deserialize, Serialize};
use std::path::{Path, PathBuf};

/// Global TidyMac configuration
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Config {
    /// Configuration schema version
    #[serde(default = "default_config_version")]
    pub version: u32,

    /// Default clean mode
    #[serde(default = "default_clean_mode")]
    pub default_mode: CleanMode,

    /// Default profile name
    #[serde(default = "default_profile")]
    pub default_profile: String,

    /// Staging area retention in days
    #[serde(default = "default_retention_days")]
    pub staging_retention_days: u32,

    /// Large file threshold in MB
    #[serde(default = "default_large_file_mb")]
    pub large_file_threshold_mb: u64,

    /// Stale threshold in days (for node_modules, venvs, etc.)
    #[serde(default = "default_stale_days")]
    pub stale_days: u32,

    /// Use `stale_days` and `large_file_threshold_mb` above instead of each
    /// profile's own thresholds. Set automatically when either is changed.
    #[serde(default)]
    pub use_custom_thresholds: bool,

    /// Delete expired undo sessions when the app starts.
    #[serde(default = "default_auto_purge")]
    pub auto_purge_expired: bool,

    /// Paths to exclude from scanning
    #[serde(default)]
    pub exclude_paths: Vec<String>,

    /// Output format preference
    #[serde(default)]
    pub output_format: OutputFormat,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
#[serde(rename_all = "snake_case")]
pub enum CleanMode {
    DryRun,
    SoftDelete,
    HardDelete,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default, PartialEq)]
#[serde(rename_all = "snake_case")]
pub enum OutputFormat {
    #[default]
    Human,
    Json,
    Quiet,
}

fn default_clean_mode() -> CleanMode {
    CleanMode::DryRun
}
fn default_config_version() -> u32 {
    1
}
fn default_profile() -> String {
    "quick_sweep".to_string()
}
fn default_retention_days() -> u32 {
    7
}
fn default_large_file_mb() -> u64 {
    500
}
fn default_auto_purge() -> bool {
    true
}
fn default_stale_days() -> u32 {
    30
}

impl Default for Config {
    fn default() -> Self {
        Self {
            version: default_config_version(),
            default_mode: default_clean_mode(),
            default_profile: default_profile(),
            staging_retention_days: default_retention_days(),
            large_file_threshold_mb: default_large_file_mb(),
            stale_days: default_stale_days(),
            use_custom_thresholds: false,
            auto_purge_expired: default_auto_purge(),
            exclude_paths: Vec::new(),
            output_format: OutputFormat::Human,
        }
    }
}

impl Config {
    /// Get the TidyMac data directory (~/.tidymac)
    pub fn data_dir() -> PathBuf {
        dirs::home_dir()
            .unwrap_or_else(|| PathBuf::from("/tmp"))
            .join(".tidymac")
    }

    /// Get the config file path
    pub fn config_path() -> PathBuf {
        Self::data_dir().join("config.toml")
    }

    /// Get the staging directory
    pub fn staging_dir() -> PathBuf {
        Self::data_dir().join("staging")
    }

    /// Get the logs directory
    pub fn logs_dir() -> PathBuf {
        Self::data_dir().join("logs")
    }

    /// Get the profiles directory
    pub fn profiles_dir() -> PathBuf {
        Self::data_dir().join("profiles")
    }

    /// Load config from file, or create default if not exists
    pub fn load() -> Result<Self> {
        let path = Self::config_path();
        if path.exists() {
            let contents = std::fs::read_to_string(&path)
                .with_context(|| format!("Failed to read config: {}", path.display()))?;
            let mut config: Config = toml::from_str(&contents)
                .with_context(|| format!("Failed to parse config: {}", path.display()))?;

            if config.migrate() {
                // If migration happened, resave to disk silently
                let _ = config.save();
            }
            Ok(config)
        } else {
            Ok(Config::default())
        }
    }

    /// Migrate older configurations to current version
    fn migrate(&mut self) -> bool {
        let current_version = default_config_version();
        if self.version >= current_version {
            return false; // Up to date
        }

        let mut migrated = false;

        // Future migrations will look like:
        // if self.version == 1 { self.some_v2_field = xyz; self.version = 2; migrated = true; }
        // For now, if version is somehow 0, set to 1.
        if self.version == 0 {
            self.version = 1;
            migrated = true;
        }

        migrated
    }

    /// Save config to file
    pub fn save(&self) -> Result<()> {
        let path = Self::config_path();
        let dir = path.parent().unwrap();
        std::fs::create_dir_all(dir)
            .with_context(|| format!("Failed to create config dir: {}", dir.display()))?;
        let contents = toml::to_string_pretty(self).context("Failed to serialize config")?;
        // Atomic: a crash must not leave a half-written (unparsable) config.
        let tmp = path.with_extension("toml.tmp");
        std::fs::write(&tmp, contents)
            .and_then(|_| std::fs::rename(&tmp, &path))
            .with_context(|| format!("Failed to write config: {}", path.display()))?;
        Ok(())
    }

    /// Change one setting from its text form, validating it. Doesn't save.
    pub fn set(&mut self, key: &str, value: &str) -> Result<()> {
        fn ranged<T>(key: &str, value: &str, min: T, max: T) -> Result<T>
        where
            T: std::str::FromStr + PartialOrd + std::fmt::Display,
        {
            match value.trim().parse::<T>() {
                Ok(n) if n >= min && n <= max => Ok(n),
                _ => anyhow::bail!("{} must be a whole number from {} to {}", key, min, max),
            }
        }
        fn boolean(key: &str, value: &str) -> Result<bool> {
            value
                .trim()
                .parse()
                .map_err(|_| anyhow::anyhow!("{} must be true or false", key))
        }
        match key {
            "stale_days" => {
                self.stale_days = ranged(key, value, 1, 3650)?;
                self.use_custom_thresholds = true;
            }
            "large_file_threshold_mb" => {
                self.large_file_threshold_mb = ranged(key, value, 1, 1_000_000)?;
                self.use_custom_thresholds = true;
            }
            "use_custom_thresholds" => self.use_custom_thresholds = boolean(key, value)?,
            "auto_purge_expired" => self.auto_purge_expired = boolean(key, value)?,
            "staging_retention_days" => self.staging_retention_days = ranged(key, value, 1, 365)?,
            "default_profile" => {
                crate::profiles::loader::Profile::load(value)?;
                self.default_profile = value.to_string();
            }
            "exclude_paths" => self.set_exclude_paths(value.split(',')),
            _ => anyhow::bail!("Unknown config key: {}", key),
        }
        Ok(())
    }

    /// Replace the exclusion list, dropping blanks and duplicates.
    pub fn set_exclude_paths<'a>(&mut self, paths: impl IntoIterator<Item = &'a str>) {
        self.exclude_paths.clear();
        for p in paths {
            let p = p.trim();
            if !p.is_empty() && !self.exclude_paths.iter().any(|x| x == p) {
                self.exclude_paths.push(p.to_string());
            }
        }
    }

    /// Initialize all TidyMac directories
    pub fn init_dirs() -> Result<()> {
        let dirs = [
            Self::data_dir(),
            Self::staging_dir(),
            Self::logs_dir(),
            Self::profiles_dir(),
        ];
        for dir in &dirs {
            std::fs::create_dir_all(dir)
                .with_context(|| format!("Failed to create directory: {}", dir.display()))?;
        }
        Ok(())
    }

    /// Get large file threshold in bytes
    pub fn large_file_threshold_bytes(&self) -> u64 {
        self.large_file_threshold_mb * 1024 * 1024
    }

    /// Check if a path should be excluded.
    ///
    /// Patterns starting with `/` or `~` are path prefixes; anything else must
    /// match a whole path component (so `node_modules` excludes
    /// `.../app/node_modules` but `mod` does not exclude `node_modules`).
    pub fn is_excluded(&self, path: &Path) -> bool {
        let home = dirs::home_dir().unwrap_or_default();
        let lower = path.to_string_lossy().to_lowercase();
        self.exclude_paths.iter().any(|pattern| {
            let pattern = pattern.trim();
            if pattern.is_empty() {
                return false;
            }
            if pattern.starts_with('/') || pattern.starts_with('~') {
                let expanded = if let Some(rest) = pattern.strip_prefix('~') {
                    format!("{}{}", home.display(), rest)
                } else {
                    pattern.to_string()
                };
                let prefix = expanded.trim_end_matches('/').to_lowercase();
                lower == prefix || lower.starts_with(&format!("{}/", prefix))
            } else {
                let pat = pattern.to_lowercase();
                path.components()
                    .any(|c| c.as_os_str().to_string_lossy().to_lowercase() == pat)
            }
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_config_serialization() {
        let config = Config::default();
        let toml_str = toml::to_string(&config).unwrap();
        let decoded: Config = toml::from_str(&toml_str).unwrap();
        assert_eq!(decoded.version, 1);
        assert_eq!(decoded.default_profile, "quick_sweep");
    }

    #[test]
    fn set_validates_and_enables_custom_thresholds() {
        let mut c = Config::default();
        assert!(c.set("staging_retention_days", "0").is_err());
        assert!(c.set("stale_days", "soon").is_err());
        assert!(c.set("default_profile", "no-such-profile").is_err());
        assert!(c.set("nope", "1").is_err());
        assert!(!c.use_custom_thresholds);
        c.set("stale_days", "45").unwrap();
        assert_eq!((c.stale_days, c.use_custom_thresholds), (45, true));
        c.set("exclude_paths", " ~/a, ,~/b,~/a").unwrap();
        assert_eq!(c.exclude_paths, vec!["~/a", "~/b"]);
    }

    #[test]
    fn old_config_files_still_load() {
        let c: Config = toml::from_str("version = 1\nstale_days = 10\n").unwrap();
        assert!(!c.use_custom_thresholds);
        assert!(c.auto_purge_expired);
    }

    #[test]
    fn test_config_migration() {
        let mut config = Config {
            version: 0,
            ..Default::default()
        };
        assert!(config.migrate());
        assert_eq!(config.version, 1);
    }
}
