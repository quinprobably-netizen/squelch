//! `~/.config/squelch/config.toml` and the Pi-hole app password in the keyring.

use std::net::{IpAddr, Ipv4Addr};
use std::path::Path;
use std::time::Duration;

use serde::Deserialize;
use zeroize::Zeroizing;

use crate::net::{RuntimeDns, RuntimeDnsServer};
use crate::util;

pub const DEFAULT_CANARY: &str = "doubleclick.net";

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Fallback {
    Router,
    Quad9,
    Cloudflare,
}

impl Fallback {
    pub fn as_str(self) -> &'static str {
        match self {
            Fallback::Router => "router",
            Fallback::Quad9 => "quad9",
            Fallback::Cloudflare => "cloudflare",
        }
    }

    /// Whether this fallback uses strict authenticated DNS-over-TLS.
    pub fn is_encrypted(self) -> bool {
        matches!(self, Fallback::Quad9 | Fallback::Cloudflare)
    }

    /// IPv4 servers to run while failed over. `router` needs the gateway.
    pub fn servers(self, gateway: Option<Ipv4Addr>) -> Vec<Ipv4Addr> {
        match self {
            Fallback::Router => gateway.into_iter().collect(),
            Fallback::Quad9 => vec![Ipv4Addr::new(9, 9, 9, 9), Ipv4Addr::new(149, 112, 112, 112)],
            Fallback::Cloudflare => vec![Ipv4Addr::new(1, 1, 1, 1), Ipv4Addr::new(1, 0, 0, 1)],
        }
    }

    /// Runtime DNS specification for failover. Quad9 and Cloudflare enforce
    /// strict authenticated DNS-over-TLS (SNI + cert verification, no
    /// plaintext downgrade). Router DNS is unauthenticated and opt-in only.
    pub fn runtime_dns(self, gateway: Option<Ipv4Addr>) -> RuntimeDns {
        match self {
            Fallback::Quad9 => RuntimeDns {
                servers: vec![
                    RuntimeDnsServer::dot(Ipv4Addr::new(9, 9, 9, 9), "dns.quad9.net"),
                    RuntimeDnsServer::dot(Ipv4Addr::new(149, 112, 112, 112), "dns.quad9.net"),
                ],
                dns_over_tls: true,
            },
            Fallback::Cloudflare => RuntimeDns {
                servers: vec![
                    RuntimeDnsServer::dot(Ipv4Addr::new(1, 1, 1, 1), "cloudflare-dns.com"),
                    RuntimeDnsServer::dot(Ipv4Addr::new(1, 0, 0, 1), "cloudflare-dns.com"),
                ],
                dns_over_tls: true,
            },
            Fallback::Router => RuntimeDns::plain(&self.servers(gateway)),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PiholeCfg {
    pub address: IpAddr,
    pub tls_sha256: [u8; 32],
    pub canary: String,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct FailoverCfg {
    pub enabled: bool,
    pub fallback: Fallback,
    /// Explicit user opt-in required before unauthenticated `router` DNS
    /// failover is permitted. False by default so legacy configs with
    /// `fallback = "router"` (or defaults) always use authenticated DoT.
    pub allow_unauthenticated_router: bool,
}

impl FailoverCfg {
    /// The fallback that will actually be armed: unconsented `router` is
    /// upgraded to authenticated Quad9 DoT.
    pub fn effective_fallback(self) -> Fallback {
        if self.fallback == Fallback::Router && !self.allow_unauthenticated_router {
            Fallback::Quad9
        } else {
            self.fallback
        }
    }
}

impl Default for FailoverCfg {
    fn default() -> Self {
        Self {
            enabled: true,
            fallback: Fallback::Quad9,
            allow_unauthenticated_router: false,
        }
    }
}

#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Config {
    pub pihole: Option<PiholeCfg>,
    pub failover: FailoverCfg,
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct RawConfig {
    pihole: Option<RawPihole>,
    failover: Option<RawFailover>,
}

#[derive(Deserialize)]
struct RawPihole {
    address: String,
    tls_sha256: String,
    canary: Option<String>,
}

#[derive(Deserialize)]
struct RawFailover {
    enabled: Option<bool>,
    fallback: Option<String>,
    allow_unauthenticated_router: Option<bool>,
}

pub fn parse(text: &str) -> Result<Config, String> {
    let raw: RawConfig =
        toml::from_str(text).map_err(|e| format!("config.toml: {}", e.message()))?;
    let pihole = match raw.pihole {
        None => None,
        Some(p) => {
            let address: IpAddr = p
                .address
                .trim()
                .parse()
                .map_err(|_| "config.toml: pihole.address must be an IP address".to_string())?;
            let tls_sha256 = util::parse_fingerprint(&p.tls_sha256).ok_or_else(|| {
                "config.toml: pihole.tls_sha256 must be a SHA-256 fingerprint".to_string()
            })?;
            let canary = p.canary.unwrap_or_else(|| DEFAULT_CANARY.to_string());
            if !util::valid_dns_name(&canary) {
                return Err("config.toml: pihole.canary is not a valid host name".into());
            }
            Some(PiholeCfg {
                address,
                tls_sha256,
                canary,
            })
        }
    };
    let mut failover = FailoverCfg::default();
    if let Some(f) = raw.failover {
        if let Some(e) = f.enabled {
            failover.enabled = e;
        }
        if let Some(fb) = f.fallback {
            failover.fallback = match fb.as_str() {
                "router" => Fallback::Router,
                "quad9" => Fallback::Quad9,
                "cloudflare" => Fallback::Cloudflare,
                _ => {
                    return Err(
                        "config.toml: failover.fallback must be router, quad9 or cloudflare".into(),
                    )
                }
            };
        }
        if let Some(allow) = f.allow_unauthenticated_router {
            failover.allow_unauthenticated_router = allow;
        }
    }
    Ok(Config { pihole, failover })
}

/// Load the config. A missing file is the empty config, not an error.
pub fn load(path: &Path) -> Result<Config, String> {
    match std::fs::read_to_string(path) {
        Ok(t) => parse(&t),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(Config::default()),
        Err(e) => Err(format!("config.toml: {e}")),
    }
}

/// Write the `[pihole]` table, keeping everything else in the file. A fresh
/// file also gets the default `[failover]` table.
pub fn save_pihole(
    path: &Path,
    address: IpAddr,
    tls_sha256: &[u8; 32],
    canary: Option<&str>,
) -> Result<(), String> {
    let mut doc: toml::Table = match std::fs::read_to_string(path) {
        Ok(t) => t
            .parse()
            .map_err(|e: toml::de::Error| format!("config.toml: {}", e.message()))?,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => toml::Table::new(),
        Err(e) => return Err(format!("config.toml: {e}")),
    };
    let mut pi = match doc.remove("pihole") {
        Some(toml::Value::Table(t)) => t,
        _ => toml::Table::new(),
    };
    pi.insert("address".into(), toml::Value::String(address.to_string()));
    pi.insert(
        "tls_sha256".into(),
        toml::Value::String(util::format_fingerprint(tls_sha256)),
    );
    if !pi.contains_key("canary") {
        pi.insert(
            "canary".into(),
            toml::Value::String(canary.unwrap_or(DEFAULT_CANARY).to_string()),
        );
    }
    doc.insert("pihole".into(), toml::Value::Table(pi));
    if !doc.contains_key("failover") {
        let mut f = toml::Table::new();
        f.insert("enabled".into(), toml::Value::Boolean(true));
        f.insert("fallback".into(), toml::Value::String("quad9".into()));
        doc.insert("failover".into(), toml::Value::Table(f));
    }
    let text = toml::to_string_pretty(&doc).map_err(|e| e.to_string())?;
    util::atomic_write(path, text.as_bytes(), 0o600).map_err(|e| format!("config.toml: {e}"))
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum SecretError {
    /// Nothing stored in the keyring (`secret-tool lookup` exited 1 with empty stderr).
    Missing(String),
    Failed(String),
}

impl std::fmt::Display for SecretError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            SecretError::Missing(s) | SecretError::Failed(s) => write!(f, "{s}"),
        }
    }
}

const SECRET_TIMEOUT: Duration = Duration::from_secs(10);

/// Dev-only: read the web password from the file named by
/// `SQUELCH_DEV_PIHOLE_PASSWORD_FILE`. Compiled into debug builds only, so the
/// installed (release) binary cannot be pointed at a plaintext password.
#[cfg(debug_assertions)]
fn dev_password() -> Option<String> {
    let p = std::env::var_os("SQUELCH_DEV_PIHOLE_PASSWORD_FILE")?;
    let t = std::fs::read_to_string(p).ok()?;
    Some(t.trim_end_matches(['\n', '\r']).to_string())
}

#[cfg(not(debug_assertions))]
fn dev_password() -> Option<String> {
    None
}

/// The Pi-hole app password from the Secret Service. The secret comes back
/// on stdout; it is never passed on a command line. One stored by qnet (this
/// project's old name) is moved to the squelch entry the first time it is
/// read: stored under the new name, then cleared under the old one.
pub fn lookup_password(address: IpAddr) -> Result<Zeroizing<String>, SecretError> {
    if let Some(p) = dev_password() {
        return Ok(Zeroizing::new(p));
    }
    let addr = address.to_string();
    match lookup_secret("squelch", &addr) {
        Err(SecretError::Missing(m)) => match lookup_secret(crate::util::LEGACY_NAME, &addr) {
            Ok(old) => {
                if store_password(address, &old).is_ok() {
                    let _ = crate::proc::run(
                        "secret-tool",
                        &["clear", "service", crate::util::LEGACY_NAME, "pihole", &addr],
                        None,
                        SECRET_TIMEOUT,
                        4096,
                    );
                }
                Ok(old)
            }
            Err(SecretError::Missing(_)) => Err(SecretError::Missing(m)),
            Err(e) => Err(e),
        },
        other => other,
    }
}

fn stderr_summary(stderr: &[u8]) -> Option<String> {
    let text = String::from_utf8_lossy(stderr);
    text.lines()
        .map(str::trim)
        .find(|line| !line.is_empty())
        .map(|line| line.chars().take(200).collect())
}

/// Classify a `secret-tool lookup` command result.
///
/// `secret-tool` reports "no matching item" by exiting 1 with empty stderr.
/// Any non-empty stderr (locked keyring, D-Bus unavailable, permission error),
/// non-1 failure exit code, signal termination, timeout, or empty exit-0 stdout
/// is treated as `SecretError::Failed` with a bounded diagnostic so callers
/// never confuse a keyring outage with a genuinely empty slot.
pub(crate) fn parse_lookup_output(out: &crate::proc::Output) -> Result<Zeroizing<String>, SecretError> {
    if out.timed_out {
        return Err(SecretError::Failed("keyring did not answer".into()));
    }
    if out.code == Some(1) && out.stderr.iter().all(u8::is_ascii_whitespace) {
        return Err(SecretError::Missing(
            "no app password in the keyring".into(),
        ));
    }
    if !out.success() {
        let detail = match stderr_summary(&out.stderr) {
            Some(msg) => format!("keyring lookup failed: {msg}"),
            None => match out.code {
                Some(c) => format!("keyring lookup failed (exit {c})"),
                None => "keyring lookup terminated by signal".into(),
            },
        };
        return Err(SecretError::Failed(detail));
    }
    let s = std::str::from_utf8(&out.stdout)
        .map_err(|_| SecretError::Failed("secret is not UTF-8".into()))?;
    let trimmed = s.trim_end_matches(['\n', '\r']);
    if trimmed.is_empty() {
        return Err(SecretError::Failed(
            "keyring returned an empty secret".into(),
        ));
    }
    Ok(Zeroizing::new(trimmed.to_string()))
}

fn lookup_secret(service: &str, addr: &str) -> Result<Zeroizing<String>, SecretError> {
    let out = crate::proc::run(
        "secret-tool",
        &["lookup", "service", service, "pihole", addr],
        None,
        SECRET_TIMEOUT,
        4096,
    )
    .map_err(|e| SecretError::Failed(format!("secret-tool: {e}")))?;
    parse_lookup_output(&out)
}

const PENDING_SERVICE: &str = "squelch-pending";

fn store_secret(service: &str, label: &str, addr: &str, secret: &str) -> Result<(), SecretError> {
    let out = crate::proc::run(
        "secret-tool",
        &["store", "--label", label, "service", service, "pihole", addr],
        Some(secret.as_bytes()),
        SECRET_TIMEOUT,
        4096,
    )
    .map_err(|e| SecretError::Failed(format!("secret-tool: {e}")))?;
    if out.timed_out {
        return Err(SecretError::Failed("keyring did not answer".into()));
    }
    if out.success() {
        Ok(())
    } else {
        let msg = match stderr_summary(&out.stderr) {
            Some(s) => format!("could not store the secret in the keyring: {s}"),
            None => "could not store the secret in the keyring".into(),
        };
        Err(SecretError::Failed(msg))
    }
}

fn clear_secret(service: &str, addr: &str) -> Result<(), SecretError> {
    let out = crate::proc::run(
        "secret-tool",
        &["clear", "service", service, "pihole", addr],
        None,
        SECRET_TIMEOUT,
        4096,
    )
    .map_err(|e| SecretError::Failed(format!("secret-tool: {e}")))?;
    if out.timed_out {
        return Err(SecretError::Failed("keyring did not answer".into()));
    }
    if out.success() {
        Ok(())
    } else {
        let msg = match stderr_summary(&out.stderr) {
            Some(s) => format!("could not clear the secret in the keyring: {s}"),
            None => "could not clear the secret in the keyring".into(),
        };
        Err(SecretError::Failed(msg))
    }
}

/// Store the app password; the secret is written to `secret-tool` on stdin.
pub fn store_password(address: IpAddr, secret: &str) -> Result<(), SecretError> {
    let addr = address.to_string();
    let label = format!("squelch Pi-hole {addr}");
    store_secret("squelch", &label, &addr, secret)
}

/// Look up a pending app-password rotation candidate in the keyring.
/// Never reads the dev password file; strictly keyring-only.
pub fn lookup_pending_password(address: IpAddr) -> Result<Zeroizing<String>, SecretError> {
    let addr = address.to_string();
    lookup_secret(PENDING_SERVICE, &addr)
}

/// Save a pending app-password rotation candidate in the keyring before
/// sending `PATCH /api/config`, so a lost response or crash never loses a
/// committed credential and no plaintext secret ever hits disk.
pub fn store_pending_password(address: IpAddr, secret: &str) -> Result<(), SecretError> {
    let addr = address.to_string();
    let label = format!("squelch Pi-hole pending {addr}");
    store_secret(PENDING_SERVICE, &label, &addr, secret)
}

/// Delete the pending app-password rotation slot from the keyring after the
/// active credential has been verified.
pub fn clear_pending_password(address: IpAddr) -> Result<(), SecretError> {
    let addr = address.to_string();
    clear_secret(PENDING_SERVICE, &addr)
}

#[cfg(test)]
mod tests {
    use super::*;

    const FP: &str = "71:C7:1F:00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF:01:23:45:67:89:AB:CD:EF:10:32:54:76:F4";

    #[test]
    fn spec_example_parses() {
        let t = format!(
            "[pihole]\naddress = \"192.168.1.153\"\ntls_sha256 = \"{FP}\"\ncanary = \"doubleclick.net\"\n[failover]\nenabled = true\nfallback = \"quad9\"\n"
        );
        let c = parse(&t).unwrap();
        let p = c.pihole.unwrap();
        assert_eq!(p.address, "192.168.1.153".parse::<IpAddr>().unwrap());
        assert_eq!(p.canary, "doubleclick.net");
        assert_eq!(util::format_fingerprint(&p.tls_sha256), FP);
        assert_eq!(
            c.failover,
            FailoverCfg {
                enabled: true,
                fallback: Fallback::Quad9,
                allow_unauthenticated_router: false,
            }
        );
        assert_eq!(c.failover.effective_fallback(), Fallback::Quad9);

        // Legacy router fallback without explicit opt-in upgrades to quad9.
        let legacy = "[failover]\nenabled = true\nfallback = \"router\"\n";
        let lc = parse(legacy).unwrap();
        assert_eq!(lc.failover.fallback, Fallback::Router);
        assert!(!lc.failover.allow_unauthenticated_router);
        assert_eq!(lc.failover.effective_fallback(), Fallback::Quad9);

        // Explicit opt-in enables router fallback.
        let optin =
            "[failover]\nenabled = true\nfallback = \"router\"\nallow_unauthenticated_router = true\n";
        let oc = parse(optin).unwrap();
        assert!(oc.failover.allow_unauthenticated_router);
        assert_eq!(oc.failover.effective_fallback(), Fallback::Router);
    }

    #[test]
    fn defaults_and_missing_sections() {
        let def = Config::default();
        assert_eq!(def.failover.fallback, Fallback::Quad9);
        assert!(!def.failover.allow_unauthenticated_router);
        assert_eq!(parse("").unwrap(), def);
        let t = format!("[pihole]\naddress = \"10.0.0.2\"\ntls_sha256 = \"{FP}\"\n");
        let c = parse(&t).unwrap();
        assert_eq!(c.pihole.unwrap().canary, DEFAULT_CANARY);
        assert!(c.failover.enabled);
        assert_eq!(c.failover.fallback, Fallback::Quad9);
        let t = "[failover]\nenabled = false\nfallback = \"cloudflare\"\n";
        let c = parse(t).unwrap();
        assert!(!c.failover.enabled);
        assert_eq!(c.failover.fallback, Fallback::Cloudflare);
    }

    #[test]
    fn rejects_bad_values() {
        let bad_addr = format!("[pihole]\naddress = \"pi.hole\"\ntls_sha256 = \"{FP}\"\n");
        assert!(parse(&bad_addr).unwrap_err().contains("IP address"));
        let bad_fp = "[pihole]\naddress = \"10.0.0.2\"\ntls_sha256 = \"abc\"\n";
        assert!(parse(bad_fp).unwrap_err().contains("SHA-256"));
        let bad_canary =
            format!("[pihole]\naddress = \"10.0.0.2\"\ntls_sha256 = \"{FP}\"\ncanary = \"a b\"\n");
        assert!(parse(&bad_canary).unwrap_err().contains("canary"));
        assert!(parse("[failover]\nfallback = \"evil\"\n").is_err());
        assert!(parse("this is not toml").is_err());
    }

    #[test]
    fn fallback_servers() {
        let gw = Some(Ipv4Addr::new(192, 168, 1, 1));
        assert_eq!(
            Fallback::Router.servers(gw),
            vec![Ipv4Addr::new(192, 168, 1, 1)]
        );
        assert!(Fallback::Router.servers(None).is_empty());
        assert!(!Fallback::Router.is_encrypted());
        assert!(!Fallback::Router.runtime_dns(gw).dns_over_tls);

        assert_eq!(Fallback::Quad9.servers(None)[0], Ipv4Addr::new(9, 9, 9, 9));
        assert!(Fallback::Quad9.is_encrypted());
        let q9 = Fallback::Quad9.runtime_dns(None);
        assert!(q9.dns_over_tls);
        assert_eq!(
            q9.dns_data_entries(),
            vec!["9.9.9.9#dns.quad9.net", "149.112.112.112#dns.quad9.net"]
        );

        assert_eq!(
            Fallback::Cloudflare.servers(None)[0],
            Ipv4Addr::new(1, 1, 1, 1)
        );
        assert!(Fallback::Cloudflare.is_encrypted());
        let cf = Fallback::Cloudflare.runtime_dns(None);
        assert!(cf.dns_over_tls);
        assert_eq!(
            cf.dns_data_entries(),
            vec!["1.1.1.1#cloudflare-dns.com", "1.0.0.1#cloudflare-dns.com"]
        );
    }

    #[test]
    fn save_roundtrip_preserves_other_keys() {
        let dir = tempfile::tempdir().unwrap();
        let p = dir.path().join("squelch").join("config.toml");
        let fp = util::parse_fingerprint(FP).unwrap();
        save_pihole(&p, "192.168.1.153".parse().unwrap(), &fp, None).unwrap();
        let c = load(&p).unwrap();
        assert_eq!(c.pihole.as_ref().unwrap().canary, DEFAULT_CANARY);
        assert!(c.failover.enabled);
        assert_eq!(c.failover.fallback, Fallback::Quad9);

        // Hand-edit: custom canary + failover choice, then re-run setup.
        let mut text = std::fs::read_to_string(&p).unwrap();
        text = text
            .replace("doubleclick.net", "ads.example.com")
            .replace("quad9", "cloudflare");
        std::fs::write(&p, text).unwrap();
        let fp2 = [7u8; 32];
        save_pihole(&p, "192.168.1.200".parse().unwrap(), &fp2, None).unwrap();
        let c = load(&p).unwrap();
        let pi = c.pihole.unwrap();
        assert_eq!(pi.address, "192.168.1.200".parse::<IpAddr>().unwrap());
        assert_eq!(pi.tls_sha256, fp2);
        assert_eq!(pi.canary, "ads.example.com");
        assert_eq!(c.failover.fallback, Fallback::Cloudflare);
    }

    #[test]
    fn missing_file_is_default() {
        let dir = tempfile::tempdir().unwrap();
        assert_eq!(
            load(&dir.path().join("nope.toml")).unwrap(),
            Config::default()
        );
    }

    fn sim_out(code: Option<i32>, stdout: &[u8], stderr: &[u8], timed_out: bool) -> crate::proc::Output {
        crate::proc::Output {
            code,
            stdout: Zeroizing::new(stdout.to_vec()),
            stderr: Zeroizing::new(stderr.to_vec()),
            timed_out,
        }
    }

    #[test]
    fn lookup_output_distinguishes_missing_from_keyring_errors() {
        // Genuine miss: exit 1 with empty (or whitespace-only) stderr.
        assert!(matches!(
            parse_lookup_output(&sim_out(Some(1), b"", b"", false)),
            Err(SecretError::Missing(_))
        ));
        assert!(matches!(
            parse_lookup_output(&sim_out(Some(1), b"", b" \n\t ", false)),
            Err(SecretError::Missing(_))
        ));

        // Exit 1 with stderr (locked keyring / D-Bus failure) must be Failed, never Missing.
        let err = parse_lookup_output(&sim_out(
            Some(1),
            b"do-not-leak-me",
            b"secret-tool: Cannot autolaunch D-Bus without X11 $DISPLAY\n",
            false,
        ))
        .unwrap_err();
        match err {
            SecretError::Failed(msg) => {
                assert!(msg.contains("Cannot autolaunch D-Bus"), "{msg}");
                assert!(!msg.contains("do-not-leak-me"), "never leak stdout secret");
            }
            other => panic!("expected SecretError::Failed, got {other:?}"),
        }

        // Long stderr is bounded to a single trimmed line <= 200 chars.
        let huge = format!("  {}\nsecond line\n", "x".repeat(500));
        match parse_lookup_output(&sim_out(Some(1), b"", huge.as_bytes(), false)) {
            Err(SecretError::Failed(msg)) => {
                assert!(msg.len() <= 240, "bounded diagnostic, got len {}", msg.len());
                assert!(!msg.contains("second line"));
            }
            other => panic!("expected bounded Failed, got {other:?}"),
        }

        // Other non-zero exits, signal termination, timeout, and empty exit-0 stdout are Failed.
        assert!(matches!(
            parse_lookup_output(&sim_out(Some(2), b"", b"", false)),
            Err(SecretError::Failed(_))
        ));
        assert!(matches!(
            parse_lookup_output(&sim_out(None, b"", b"", false)),
            Err(SecretError::Failed(_))
        ));
        assert!(matches!(
            parse_lookup_output(&sim_out(Some(1), b"", b"", true)),
            Err(SecretError::Failed(_))
        ));
        assert!(matches!(
            parse_lookup_output(&sim_out(Some(0), b"", b"", false)),
            Err(SecretError::Failed(_))
        ));

        // Present secret trims trailing CR/LF.
        let ok = parse_lookup_output(&sim_out(Some(0), b"top-secret-pw\r\n", b"", false)).unwrap();
        assert_eq!(&*ok, "top-secret-pw");
    }
}
