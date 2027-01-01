//! Rensth landing page — a tiny, fast Rust (axum) service that renders the
//! marketing page for the panel and reads live catalogue data from the same
//! MySQL database the Laravel panel uses. Results are cached in memory so a
//! page view costs one render and zero database queries most of the time.

use std::collections::BTreeMap;
use std::sync::Arc;
use std::time::{Duration, Instant};

use axum::{
    extract::State,
    http::{header, StatusCode},
    response::{Html, IntoResponse, Response},
    routing::get,
    Router,
};
use mysql::prelude::Queryable;
use mysql::Pool;
use tokio::sync::RwLock;

const TEMPLATE: &str = include_str!("landing.html");
const DDOS_TEMPLATE: &str = include_str!("ddos.html");
const CACHE_TTL: Duration = Duration::from_secs(20);

#[derive(Clone, Default)]
struct GameCard {
    name: String,
    nest: String,
    nest_id: i64,
    icon: String,
    slug: String,
    description: String,
    features: Vec<String>,
}

#[derive(Clone, Default)]
struct ProductCard {
    category: String,
    nest_id: i64,
    name: String,
    price: f64,
    yearly_price: Option<f64>,
    discount: f64,
    cpu: i64,
    memory: i64,
    disk: i64,
    description: String,
}

#[derive(Clone, Default)]
struct UpdateEntry {
    date: String,
    title: String,
    bullets: Vec<String>,
}

#[derive(Clone, Default)]
struct DdosAttack {
    id: i64,
    target: String,
    ip: String,
    vector: String,
    started_at: String,
    ended_at: Option<String>,
    duration_seconds: i64,
    peak_gbps: f64,
    peak_mpps: f64,
    mitigated: bool,
}

impl DdosAttack {
    fn is_running(&self) -> bool {
        self.ended_at.as_deref().map(|v| v.trim().is_empty()).unwrap_or(true)
    }

    fn date(&self) -> String {
        self.started_at.get(0..10).unwrap_or("").to_string()
    }
}

#[derive(Clone, Default)]
struct Snapshot {
    games: Vec<GameCard>,
    nests: Vec<String>,
    products: Vec<ProductCard>,
    updates: Vec<UpdateEntry>,
    ddos_attacks: Vec<DdosAttack>,
    today: String,
}

struct AppState {
    pool: Option<Pool>,
    cache: RwLock<(Option<Instant>, Snapshot)>,
    started: Instant,
}

fn env_or(key: &str, default: &str) -> String {
    std::env::var(key).unwrap_or_else(|_| default.to_string())
}

/// Minimal HTML escaping for anything that comes out of the database.
fn esc(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    for ch in input.chars() {
        match ch {
            '&' => out.push_str("&amp;"),
            '<' => out.push_str("&lt;"),
            '>' => out.push_str("&gt;"),
            '"' => out.push_str("&quot;"),
            '\'' => out.push_str("&#39;"),
            _ => out.push(ch),
        }
    }
    out
}

/// Format a Rupiah amount: 15000 -> "Rp 15.000".
fn rp(value: f64) -> String {
    let rounded = value.round() as i64;
    let digits = rounded.abs().to_string();
    let mut grouped = String::new();
    for (i, ch) in digits.chars().enumerate() {
        if i > 0 && (digits.len() - i) % 3 == 0 {
            grouped.push('.');
        }
        grouped.push(ch);
    }
    if rounded < 0 {
        format!("-Rp {}", grouped)
    } else {
        format!("Rp {}", grouped)
    }
}

fn limit_label(value: i64, unit: &str) -> String {
    if value <= 0 {
        "Unlimited".to_string()
    } else {
        format!("{}{}", value, unit)
    }
}

fn feature_label(raw: &str) -> String {
    match raw.trim() {
        "eula" => "Persetujuan EULA".to_string(),
        "java_version" => "Pilihan versi Java".to_string(),
        "pid_limit" => "Batas proses (PID)".to_string(),
        "steam_disk_space" => "Alokasi disk Steam".to_string(),
        "gsl_token" => "Token GSL".to_string(),
        other => other.replace('_', " "),
    }
}


fn nest_slug(nest: &str) -> String {
    let mut out = String::new();
    let mut last_dash = true;
    for ch in nest.to_lowercase().chars() {
        if ch.is_ascii_alphanumeric() {
            out.push(ch);
            last_dash = false;
        } else if !last_dash {
            out.push('-');
            last_dash = true;
        }
    }
    while out.ends_with('-') {
        out.pop();
    }
    if out.is_empty() { "game".to_string() } else { out }
}

fn game_icon(name: &str) -> &'static str {
    match name {
        "Paper" => "paper.png",
        "Bungeecord" => "bungeecord.png",
        "Sponge (SpongeVanilla)" => "sponge.png",
        "Forge Minecraft" => "forge.png",
        "Vanilla Minecraft" => "minecraft.png",
        "Custom Source Engine Game" => "source.png",
        "Counter-Strike: Global Offensive" => "csgo.png",
        "Insurgency" => "insurgency.png",
        "Team Fortress 2" => "tf2.png",
        "Ark: Survival Evolved" => "ark.png",
        "Garrys Mod" => "gmod.png",
        "Mumble Server" => "mumble.png",
        "Teamspeak3 Server" => "teamspeak.png",
        "Rust" => "rust.png",
        "Nginx Website" => "nginx.png",
        _ => "source.png",
    }
}

fn game_description(name: &str, fallback: &str) -> String {
    let text = match name {
        "Paper" => "Fork Spigot performa tinggi — optimasi gameplay dan mekanik agar server Minecraft makin lancar.",
        "Bungeecord" => "Proxy Minecraft klasik untuk menghubungkan banyak server dalam satu jaringan.",
        "Sponge (SpongeVanilla)" => "Implementasi SpongeAPI untuk Minecraft Vanilla, cocok untuk plugin dengan rasa vanilla.",
        "Forge Minecraft" => "Server Minecraft dengan mod Forge — dukungan mod luas untuk gameplay custom.",
        "Vanilla Minecraft" => "Minecraft Vanilla murni — tempat bermain dan berpetualang tanpa mod.",
        "Custom Source Engine Game" => "Jalankan game Source Engine custom dengan argumen startup dan konfigurasi sendiri.",
        "Counter-Strike: Global Offensive" => "Hosting server CS:GO untuk pertandingan seru bareng teman atau komunitas.",
        "Insurgency" => "Server Insurgency untuk pertempuran taktis jarak dekat yang intens.",
        "Team Fortress 2" => "Server TF2 untuk aksi tim klasik dengan dua tim bersaing.",
        "Ark: Survival Evolved" => "Server ARK: Survival Evolved — bertahan hidup, jinakkan dinosaurus, dan bangun basis bersama.",
        "Garrys Mod" => "Server Garry's Mod sandbox — bebas berkreasi dan main dengan mode custom.",
        "Mumble Server" => "Server voice chat Mumble yang ringan dan low-latency untuk tim.",
        "Teamspeak3 Server" => "Server VoIP TeamSpeak 3 dengan kualitas suara jernih dan aman.",
        "Rust" => "Server Rust — bertahan hidup, bangun, dan lawan pemain lain di dunia yang keras.",
        "Nginx Website" => "Hosting website statis dengan Nginx — upload file di folder public/ dan atur domain langsung dari panel.",
        _ => fallback,
    };
    text.to_string()
}

fn json_escape(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    for ch in input.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' | '\r' => out.push(' '),
            '<' => out.push_str("\\u003c"),
            '>' => out.push_str("\\u003e"),
            '&' => out.push_str("\\u0026"),
            c => out.push(c),
        }
    }
    out
}

fn fetch_snapshot(pool: &Pool) -> Snapshot {
    let mut snap = Snapshot::default();

    let mut conn = match pool.get_conn() {
        Ok(c) => c,
        Err(err) => {
            eprintln!("landing: database connection failed: {err}");
            return snap;
        }
    };

    let rows: Vec<(i64, String, String, Option<String>, Option<String>)> = conn
        .query(
            "SELECT n.id, n.name, e.name, e.description, e.features \
             FROM eggs e INNER JOIN nests n ON n.id = e.nest_id \
             ORDER BY n.id ASC, e.id ASC",
        )
        .unwrap_or_default();

    let mut nest_order: Vec<String> = Vec::new();
    for (nest_id, nest, name, description, features_raw) in rows {
        if !nest_order.contains(&nest) {
            nest_order.push(nest.clone());
        }
        let mut features: Vec<String> = Vec::new();
        if let Some(raw) = features_raw {
            if let Ok(list) = serde_json_lite::parse_string_array(&raw) {
                features = list.iter().map(|f| feature_label(f)).collect();
            }
        }
        let fallback_description = description
            .unwrap_or_default()
            .split_whitespace()
            .collect::<Vec<_>>()
            .join(" ");
        let description = game_description(&name, &fallback_description);
        snap.games.push(GameCard {
            icon: game_icon(&name).to_string(),
            slug: nest_slug(&nest),
            nest_id,
            name,
            nest,
            description,
            features,
        });
    }
    snap.nests = nest_order;

    let products: Vec<(i64, String, String, f64, Option<f64>, f64, i64, i64, i64, Option<String>)> = conn
        .query(
            "SELECT CAST(c.nest_id AS SIGNED), c.name, p.name, CAST(p.price AS DOUBLE), \
                    CAST(p.yearly_price AS DOUBLE), CAST(p.discount_percent AS DOUBLE), \
                    CAST(p.cpu_limit AS SIGNED), CAST(p.memory_limit AS SIGNED), \
                    CAST(p.disk_limit AS SIGNED), p.description \
             FROM products p INNER JOIN categories c ON c.uuid = p.category_uuid \
             WHERE p.visible = 1 AND c.visible = 1 \
             ORDER BY p.price ASC",
        )
        .unwrap_or_default();

    for (nest_id, category, name, price, yearly_price, discount, cpu, memory, disk, description) in products {
        snap.products.push(ProductCard {
            category,
            nest_id,
            name,
            price,
            yearly_price,
            discount,
            cpu,
            memory,
            disk,
            description: description.unwrap_or_default(),
        });
    }

    let ddos_rows: Vec<(
        i64,
        String,
        Option<String>,
        String,
        Option<String>,
        Option<String>,
        Option<i64>,
        f64,
        f64,
        i64,
    )> = match conn.query(
        "SELECT id, target, ip, `vector`, CAST(started_at AS CHAR), CAST(ended_at AS CHAR), \
                TIMESTAMPDIFF(SECOND, started_at, COALESCE(ended_at, NOW())), \
                CAST(peak_gbps AS DOUBLE), CAST(peak_mpps AS DOUBLE), mitigated \
         FROM ddos_attacks ORDER BY started_at DESC LIMIT 300",
    ) {
        Ok(rows) => rows,
        Err(err) => {
            eprintln!("rensth-landing: gagal memuat data ddos_attacks: {err}");
            Vec::new()
        }
    };

    for (id, target, ip, vector, started_at, ended_at, duration, peak_gbps, peak_mpps, mitigated) in ddos_rows {
        snap.ddos_attacks.push(DdosAttack {
            id,
            target,
            ip: ip.unwrap_or_default(),
            vector,
            started_at: started_at.unwrap_or_default(),
            ended_at: ended_at.filter(|v| !v.trim().is_empty()),
            duration_seconds: duration.unwrap_or(0).max(0),
            peak_gbps,
            peak_mpps,
            mitigated: mitigated != 0,
        });
    }

    snap.today = conn
        .query::<String, _>("SELECT CAST(CURDATE() AS CHAR)")
        .unwrap_or_default()
        .into_iter()
        .next()
        .unwrap_or_default();

    snap.updates = load_changelog();
    snap
}

fn load_changelog() -> Vec<UpdateEntry> {
    let path = env_or("LANDING_CHANGELOG", "/var/www/rensth/CHANGELOG.md");
    let content = match std::fs::read_to_string(path) {
        Ok(c) => c,
        Err(_) => return Vec::new(),
    };

    let mut entries: Vec<UpdateEntry> = Vec::new();
    let mut current: Option<UpdateEntry> = None;
    let mut in_code = false;

    for line in content.lines() {
        let trimmed = line.trim();
        if trimmed.starts_with("```") {
            in_code = !in_code;
            continue;
        }
        if in_code {
            continue;
        }
        if let Some(rest) = trimmed.strip_prefix("## ") {
            if let Some(entry) = current.take() {
                entries.push(entry);
            }
            if entries.len() >= 3 {
                break;
            }
            let (date, title) = match rest.split_once(" - ") {
                Some((d, t)) => (d.trim().to_string(), t.trim().to_string()),
                None => (String::new(), rest.trim().to_string()),
            };
            current = Some(UpdateEntry {
                date,
                title,
                bullets: Vec::new(),
            });
        } else if let Some(entry) = current.as_mut() {
            if entry.bullets.len() >= 4 {
                continue;
            }
            if let Some(rest) = trimmed.strip_prefix("- ") {
                let clean = rest.replace("**", "");
                let short: String = clean.chars().take(180).collect();
                entry.bullets.push(short);
            }
        }
    }
    if entries.len() < 3 {
        if let Some(entry) = current {
            entries.push(entry);
        }
    }
    entries.truncate(3);
    entries
}

/// Tiny helper to pull string arrays like `["eula","java_version"]` out of the
/// eggs.features column without pulling in a full JSON dependency.
mod serde_json_lite {
    pub fn parse_string_array(raw: &str) -> Result<Vec<String>, ()> {
        let trimmed = raw.trim();
        let inner = trimmed
            .strip_prefix('[')
            .and_then(|s| s.strip_suffix(']'))
            .ok_or(())?;
        let mut out = Vec::new();
        let mut chars = inner.chars().peekable();
        while let Some(c) = chars.next() {
            if c != '"' {
                continue;
            }
            let mut buf = String::new();
            while let Some(ch) = chars.next() {
                match ch {
                    '\\' => {
                        if let Some(next) = chars.next() {
                            buf.push(next);
                        }
                    }
                    '"' => break,
                    other => buf.push(other),
                }
            }
            out.push(buf);
        }
        Ok(out)
    }
}

async fn snapshot(state: &Arc<AppState>) -> Snapshot {
    {
        let guard = state.cache.read().await;
        if let (Some(at), snap) = &*guard {
            if at.elapsed() < CACHE_TTL {
                return snap.clone();
            }
        }
    }

    let pool = match &state.pool {
        Some(pool) => pool.clone(),
        None => return Snapshot::default(),
    };

    let fresh = tokio::task::spawn_blocking(move || fetch_snapshot(&pool))
        .await
        .unwrap_or_default();

    let mut guard = state.cache.write().await;
    *guard = (Some(Instant::now()), fresh.clone());
    fresh
}

fn render_games(snap: &Snapshot) -> String {
    if snap.games.is_empty() {
        return "<p class=\"muted\">Daftar game dimuat dari panel. <a href=\"/auth/login\">Masuk</a> untuk melihat semuanya.</p>".to_string();
    }
    let mut html = String::new();
    for (i, game) in snap.games.iter().enumerate() {
        let features_attr = esc(&game.features.join(", "));
        let desc_attr = esc(&game.description);
        html.push_str(&format!(
            "<article class=\"game-card\" data-reveal data-nest=\"{nest}\" data-name=\"{name_lc}\" style=\"--d:{delay}ms\">\
             <div class=\"game-top\"><span class=\"game-ico\"><img src=\"/landing/logos/{icon}\" alt=\"Logo {name}\" width=\"32\" height=\"32\" loading=\"lazy\" decoding=\"async\"></span><span class=\"game-nest\">{nest}</span></div>\
             <h3>{name}</h3><p>{desc}</p>\
             <div class=\"game-foot\"><button type=\"button\" class=\"link-btn\" data-game data-nest-id=\"{nest_id}\"\
               data-name=\"{name}\" data-nest=\"{nest}\" data-desc=\"{desc_attr}\" data-features=\"{features_attr}\">Lihat detail <span>→</span></button>\
             <a class=\"mini-cta\" href=\"/auth/login\">Deploy</a></div></article>",
            nest = esc(&game.nest),
            nest_id = game.nest_id,
            icon = esc(&game.icon),
            name = esc(&game.name),
            name_lc = esc(&game.name.to_lowercase()),
            desc = esc(&game.description),
            delay = (i % 8) * 45,
        ));
    }
    html
}

fn render_products(snap: &Snapshot) -> String {
    if snap.products.is_empty() {
        return "<div class=\"plans-empty\" data-reveal><div class=\"plans-empty-ico\">📦</div>\
             <h3>Paket sedang disiapkan</h3>\
             <p>Katalog paket dan harga terbaru tampil otomatis di sini begitu produk ditambahkan di panel billing. Sementara itu kamu tetap bisa melihat daftar game dan langsung pesan dari panel.</p>\
             <div class=\"plans-empty-cta\"><a class=\"btn\" href=\"/auth/login\">Masuk ke Panel</a>\
             <a class=\"btn ghost\" href=\"/account/billing/order\">Buka Toko</a></div></div>".to_string();
    }

    // Satu paket dengan nama/harga/spesifikasi sama dipakai untuk banyak kategori,
    // jadi tampilkan sekali saja dengan daftar kategori yang tercakup.
    let mut groups: Vec<(String, Vec<String>, &ProductCard)> = Vec::new();
    for p in snap.products.iter() {
        let key = format!(
            "{}|{:.2}|{}|{}|{}|{}|{:.2}|{}",
            p.name.trim().to_lowercase(),
            p.price,
            p.yearly_price.map(|y| format!("{y:.2}")).unwrap_or_default(),
            p.cpu,
            p.memory,
            p.disk,
            p.discount,
            p.description.trim().to_lowercase()
        );
        if let Some(group) = groups.iter_mut().find(|g| g.0 == key) {
            if !group.1.iter().any(|c| c == &p.category) {
                group.1.push(p.category.clone());
            }
        } else {
            groups.push((key, vec![p.category.clone()], p));
        }
    }

    let mut html = String::new();
    for (i, (_key, categories, p)) in groups.iter().enumerate() {
        let has_discount = p.discount > 0.0 && p.discount < 100.0;
        let monthly_final = if has_discount {
            p.price * (1.0 - p.discount / 100.0)
        } else {
            p.price
        };
        let yearly_final = p.yearly_price.map(|y| {
            if has_discount {
                y * (1.0 - p.discount / 100.0)
            } else {
                y
            }
        });
        let is_recommended = p.memory == 3072;
        let badge = if has_discount {
            format!("<span class=\"disc\">-{}%</span>", p.discount.round() as i64)
        } else {
            String::new()
        };
        let rec_badge = if is_recommended {
            "<span class=\"rec\">Rekomendasi</span>".to_string()
        } else {
            String::new()
        };
        let strike_monthly = if has_discount {
            format!("<s>{}</s>", rp(p.price))
        } else {
            String::new()
        };
        let desc = if p.description.trim().is_empty() {
            String::new()
        } else {
            format!("<p class=\"plan-desc\">{}</p>", esc(&p.description))
        };
        let yearly_attr = yearly_final
            .map(|y| format!(" data-yearly=\"{y:.2}\""))
            .unwrap_or_default();
        let cats: String = categories
            .iter()
            .map(|c| format!("<span class=\"plan-cat\">{}</span>", esc(c)))
            .collect();
        // Price text (monthly by default); JS swaps when "Tahunan" is chosen.
        html.push_str(&format!(
            "<article class=\"card plan{rec_cls}\" data-reveal style=\"--d:{delay}ms\" data-monthly=\"{monthly:.2}\" data-price-monthly=\"{monthly_txt}\" data-price-yearly=\"{yearly_txt}\"{yearly_attr}>\
             <div class=\"plan-top\"><div class=\"plan-cats\">{cats}</div><div class=\"plan-badges\">{rec_badge}{badge}</div></div>\
             <h3>{name}</h3>{desc}\
             <div class=\"price\" data-price><span class=\"price-num\">{monthly_txt}</span><small>/bln</small></div>\
             <div class=\"price-old\" data-old><span class=\"strike\">{strike}</span></div>\
             <ul class=\"specs\"><li><span>CPU</span><b>{cpu}</b></li><li><span>RAM</span><b>{mem}</b></li><li><span>Disk</span><b>{disk}</b></li></ul>\
             <a class=\"btn ghost\" href=\"/auth/login\">Pesan di panel →</a></article>",
            delay = (i % 6) * 50,
            cats = cats,
            rec_cls = if is_recommended { " plan--rec" } else { "" },
            rec_badge = rec_badge,
            name = esc(&p.name),
            monthly = monthly_final,
            monthly_txt = rp(monthly_final),
            yearly_txt = yearly_final.map(rp).unwrap_or_default(),
            strike = strike_monthly,
            cpu = limit_label(p.cpu, "%"),
            mem = limit_label(p.memory, " MB"),
            disk = limit_label(p.disk, " MB"),
        ));
    }
    html
}

fn render_updates(snap: &Snapshot) -> String {
    if snap.updates.is_empty() {
        return String::new();
    }
    let mut html = String::new();
    for (i, entry) in snap.updates.iter().enumerate() {
        let bullets: String = entry
            .bullets
            .iter()
            .map(|b| format!("<li>{}</li>", esc(b)))
            .collect();
        html.push_str(&format!(
            "<article class=\"update\" data-reveal style=\"--d:{delay}ms\">\
             <div class=\"update-meta\"><span class=\"update-dot\"></span><time>{date}</time></div>\
             <h3>{title}</h3><ul>{bullets}</ul></article>",
            delay = i * 80,
            date = esc(&entry.date),
            title = esc(&entry.title),
        ));
    }
    html
}

fn render_marquee(snap: &Snapshot) -> String {
    let mut html = String::new();
    for _ in 0..2 {
        for game in &snap.games {
            html.push_str(&format!(
                "<span class=\"mq-item\"><i></i>{}</span>",
                esc(&game.name)
            ));
        }
    }
    html
}

fn render_chips(snap: &Snapshot) -> String {
    let mut html = String::from(
        "<button type=\"button\" class=\"chip active\" data-filter=\"all\">Semua</button>",
    );
    for nest in &snap.nests {
        html.push_str(&format!(
            "<button type=\"button\" class=\"chip\" data-filter=\"{nest}\">{nest}</button>",
            nest = esc(nest),
        ));
    }
    html
}

fn render_products_json(snap: &Snapshot) -> String {
    let mut out = String::from("[");
    for (i, p) in snap.products.iter().enumerate() {
        if i > 0 {
            out.push(',');
        }
        let has_discount = p.discount > 0.0 && p.discount < 100.0;
        let monthly_final = if has_discount { p.price * (1.0 - p.discount / 100.0) } else { p.price };
        let yearly_final = p.yearly_price.map(|y| if has_discount { y * (1.0 - p.discount / 100.0) } else { y });
        out.push_str(&format!(
            "{{\"nest_id\":{},\"name\":\"{}\",\"category\":\"{}\",\"monthly\":{:.2},\"monthly_txt\":\"{}\",\"yearly_txt\":\"{}\",\"cpu\":\"{}\",\"memory\":\"{}\",\"disk\":\"{}\",\"desc\":\"{}\"}}",
            p.nest_id,
            json_escape(&p.name),
            json_escape(&p.category),
            monthly_final,
            json_escape(&rp(monthly_final)),
            json_escape(&yearly_final.map(rp).unwrap_or_default()),
            json_escape(&limit_label(p.cpu, "%")),
            json_escape(&limit_label(p.memory, " MB")),
            json_escape(&limit_label(p.disk, " MB")),
            json_escape(p.description.trim()),
        ));
    }
    out.push(']');
    out
}

fn fmt_decimal(value: f64) -> String {
    let rounded = (value * 100.0).round() / 100.0;
    if (rounded.fract()).abs() < f64::EPSILON {
        format!("{}", rounded as i64)
    } else {
        let s = format!("{:.2}", rounded);
        s.trim_end_matches('0').trim_end_matches('.').to_string()
    }
}

fn duration_label(seconds: i64) -> String {
    if seconds < 60 {
        format!("{} dtk", seconds)
    } else if seconds < 3600 {
        format!("{} mnt {} dtk", seconds / 60, seconds % 60)
    } else {
        format!("{} jam {} mnt", seconds / 3600, (seconds % 3600) / 60)
    }
}

fn render_ddos_summary(snap: &Snapshot) -> String {
    let running = snap.ddos_attacks.iter().filter(|a| a.is_running()).count();
    let finished = snap.ddos_attacks.iter().filter(|a| !a.is_running()).count();
    let total = snap.ddos_attacks.len();
    let peak = snap
        .ddos_attacks
        .iter()
        .map(|a| a.peak_gbps)
        .fold(0.0_f64, f64::max);

    format!(
        "<div class=\"stats\">\
         <div class=\"stat red\"><b>{running}</b><span>serangan berjalan</span></div>\
         <div class=\"stat green\"><b>{finished}</b><span>serangan selesai</span></div>\
         <div class=\"stat\"><b>{total}</b><span>total tercatat</span></div>\
         <div class=\"stat primary\"><b>{peak} Gbps</b><span>puncak tertinggi</span></div>\
         </div>",
        running = running,
        finished = finished,
        total = total,
        peak = esc(&fmt_decimal(peak)),
    )
}

fn days_from_civil(y: i64, m: i64, d: i64) -> i64 {
    let y = y - if m <= 2 { 1 } else { 0 };
    let era = if y >= 0 { y } else { y - 399 } / 400;
    let yoe = y - era * 400;
    let doy = (153 * (m + if m > 2 { -3 } else { 9 }) + 2) / 5 + d - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    era * 146097 + doe - 719468
}

fn civil_from_days(z: i64) -> (i64, i64, i64) {
    let z = z + 719468;
    let era = if z >= 0 { z } else { z - 146096 } / 146097;
    let doe = z - era * 146097;
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    let y = yoe + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = mp + if mp < 10 { 3 } else { -9 };
    (y + if m <= 2 { 1 } else { 0 }, m, d)
}

fn parse_date(date: &str) -> Option<(i64, i64, i64)> {
    let mut parts = date.split('-');
    let y: i64 = parts.next()?.parse().ok()?;
    let m: i64 = parts.next()?.parse().ok()?;
    let d: i64 = parts.next()?.parse().ok()?;
    Some((y, m, d))
}

fn render_ddos_chart(snap: &Snapshot) -> String {
    // 14 hari terakhir, dari paling lama ke terbaru. data selalu milik server
    // panel sehingga waktu database (CURDATE) dipakai sebagai acuan.
    let today = parse_date(&snap.today).unwrap_or_else(|| {
        let days = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| (d.as_secs() / 86400) as i64)
            .unwrap_or(0);
        civil_from_days(days)
    });
    let today_days = days_from_civil(today.0, today.1, today.2);
    let days: Vec<(i64, i64, i64)> = (0..14)
        .map(|offset| civil_from_days(today_days - (13 - offset)))
        .collect();

    let mut counts: Vec<usize> = vec![0; days.len()];
    let mut peaks: Vec<f64> = vec![0.0; days.len()];
    let mut peaks_all: BTreeMap<String, f64> = BTreeMap::new();
    let mut counts_all: BTreeMap<String, usize> = BTreeMap::new();
    for attack in &snap.ddos_attacks {
        if !attack.is_running() {
            *counts_all.entry(attack.date()).or_insert(0) += 1;
        }
        let peak = peaks_all.entry(attack.date()).or_insert(0.0);
        if attack.peak_gbps > *peak {
            *peak = attack.peak_gbps;
        }
    }
    for (i, (y, m, d)) in days.iter().enumerate() {
        let key = format!("{:04}-{:02}-{:02}", y, m, d);
        counts[i] = *counts_all.get(&key).unwrap_or(&0);
        peaks[i] = *peaks_all.get(&key).unwrap_or(&0.0);
    }

    let width = 620.0_f64;
    let height = 250.0_f64;
    let pad_l = 34.0_f64;
    let pad_r = 34.0_f64;
    let pad_t = 22.0_f64;
    let pad_b = 36.0_f64;
    let plot_w = width - pad_l - pad_r;
    let plot_h = height - pad_t - pad_b;
    let max_count = counts.iter().copied().max().unwrap_or(0).max(1) as f64;
    let max_peak = peaks.iter().copied().fold(0.0_f64, f64::max).max(1.0);
    let slot = plot_w / days.len() as f64;
    let bar_w = (slot * 0.52).max(6.0);

    let mut svg = format!(
        "<svg class=\"chart\" viewBox=\"0 0 {width} {height}\" role=\"img\" aria-label=\"Grafik serangan DDoS 14 hari terakhir\">\
         <defs><linearGradient id=\"ddosBar\" x1=\"0\" y1=\"0\" x2=\"0\" y2=\"1\">\
         <stop offset=\"0\" stop-color=\"#ef4444\"/><stop offset=\"1\" stop-color=\"#7f1d1d\"/></linearGradient></defs>",
        width = width,
        height = height
    );

    // grid lines + y axis (jumlah serangan)
    for step in 0..=4 {
        let y = pad_t + plot_h - (plot_h * step as f64 / 4.0);
        let val = (max_count * step as f64 / 4.0).round() as i64;
        svg.push_str(&format!(
            "<line x1=\"{x1:.1}\" y1=\"{y:.1}\" x2=\"{x2:.1}\" y2=\"{y:.1}\" stroke=\"rgba(255,255,255,.07)\" stroke-width=\"1\"/>\
             <text x=\"{tx:.1}\" y=\"{ty:.1}\" fill=\"#71717a\" font-size=\"10\" text-anchor=\"end\">{val}</text>",
            x1 = pad_l,
            x2 = width - pad_r,
            y = y,
            tx = pad_l - 6.0,
            ty = y + 3.0,
            val = val
        ));
    }

    // bars
    for (i, count) in counts.iter().enumerate() {
        let cx = pad_l + slot * (i as f64 + 0.5);
        let bar_h = plot_h * (*count as f64 / max_count);
        let y = pad_t + plot_h - bar_h;
        svg.push_str(&format!(
            "<rect x=\"{x:.1}\" y=\"{y:.1}\" width=\"{w:.1}\" height=\"{h:.1}\" rx=\"3\" fill=\"url(#ddosBar)\"/>",
            x = cx - bar_w / 2.0,
            y = y,
            w = bar_w,
            h = bar_h.max(if *count > 0 { 2.0 } else { 0.0 })
        ));
        if *count > 0 {
            svg.push_str(&format!(
                "<text x=\"{x:.1}\" y=\"{y:.1}\" fill=\"#fca5a5\" font-size=\"10\" text-anchor=\"middle\">{c}</text>",
                x = cx,
                y = (y - 4.0).max(pad_t - 6.0),
                c = count
            ));
        }
        let (_, m, d) = days[i];
        // label tanggal tiap 2 hari supaya tidak terlalu rapat
        if i % 2 == 0 {
            svg.push_str(&format!(
                "<text x=\"{x:.1}\" y=\"{y:.1}\" fill=\"#71717a\" font-size=\"9.5\" text-anchor=\"middle\">{d}/{m}</text>",
                x = cx,
                y = height - 14.0,
                d = d,
                m = m
            ));
        }
    }

    // line puncak Gbps (sumbu kanan)
    if max_peak > 0.0 && snap.ddos_attacks.iter().any(|a| a.peak_gbps > 0.0) {
        let points: Vec<String> = peaks
            .iter()
            .enumerate()
            .map(|(i, peak)| {
                let x = pad_l + slot * (i as f64 + 0.5);
                let y = pad_t + plot_h - plot_h * (*peak / max_peak);
                format!("{:.1},{:.1}", x, y)
            })
            .collect();
        svg.push_str(&format!(
            "<polyline points=\"{pts}\" fill=\"none\" stroke=\"#fbbf24\" stroke-width=\"2\" stroke-linejoin=\"round\" stroke-linecap=\"round\"/>",
            pts = points.join(" ")
        ));
        for (i, peak) in peaks.iter().enumerate() {
            if *peak > 0.0 {
                let x = pad_l + slot * (i as f64 + 0.5);
                let y = pad_t + plot_h - plot_h * (*peak / max_peak);
                svg.push_str(&format!(
                    "<circle cx=\"{x:.1}\" cy=\"{y:.1}\" r=\"3\" fill=\"#fbbf24\"/>",
                    x = x,
                    y = y
                ));
            }
        }
        svg.push_str(&format!(
            "<text x=\"{x:.1}\" y=\"{y:.1}\" fill=\"#fbbf24\" font-size=\"10\" text-anchor=\"start\">{p} Gbps</text>",
            x = width - pad_r + 4.0,
            y = pad_t + 4.0,
            p = fmt_decimal(max_peak)
        ));
    }

    // legend
    svg.push_str(
        "<rect x=\"44\" y=\"6\" width=\"10\" height=\"10\" rx=\"2\" fill=\"url(#ddosBar)\"/>\
         <text x=\"58\" y=\"15\" fill=\"#a1a1b0\" font-size=\"10\">Jumlah serangan</text>\
         <circle cx=\"166\" cy=\"11\" r=\"4\" fill=\"#fbbf24\"/>\
         <text x=\"176\" y=\"15\" fill=\"#a1a1b0\" font-size=\"10\">Puncak Gbps</text>",
    );

    svg.push_str("</svg>");
    svg
}

fn render_ddos(snap: &Snapshot, started: &Instant) -> String {
    let _ = started;
    let running: Vec<&DdosAttack> = snap.ddos_attacks.iter().filter(|a| a.is_running()).collect();
    let finished: Vec<&DdosAttack> = snap.ddos_attacks.iter().filter(|a| !a.is_running()).collect();

    let running_html = if running.is_empty() {
        "<div class=\"empty\">Tidak ada serangan yang sedang berjalan saat ini. 🎉</div>".to_string()
    } else {
        let mut html = String::from("<div class=\"attack-list\">");
        for a in &running {
            html.push_str(&format!(
                "<div class=\"attack\"><div class=\"attack-top\"><span class=\"attack-target\">{target}</span>\
                 <span class=\"pill running\"><i></i>Berjalan</span></div>\
                 <div class=\"attack-meta\">{vector} · mulai {started_at} · {peak} Gbps · {mpps} Mpps</div></div>",
                target = esc(&a.target),
                vector = esc(&a.vector),
                started_at = esc(&a.started_at),
                peak = esc(&fmt_decimal(a.peak_gbps)),
                mpps = esc(&fmt_decimal(a.peak_mpps)),
            ));
        }
        html.push_str("</div>");
        html
    };

    let finished_html = if finished.is_empty() {
        "<div class=\"empty\">Belum ada serangan selesai yang tercatat.</div>".to_string()
    } else {
        let mut html = String::from(
            "<div class=\"table-wrap\"><table><thead><tr><th>Target</th><th>Vektor</th><th>Mulai</th><th>Durasi</th><th>Puncak</th><th>Mitigasi</th></tr></thead><tbody>",
        );
        for a in finished.iter().take(40) {
            let mit = if a.mitigated {
                "<span class=\"pill finished\">Ditangani</span>"
            } else {
                "<span class=\"pill running\">Belum</span>"
            };
            html.push_str(&format!(
                "<tr><td><div class=\"attack-target\">{target}</div>{ip}</td>\
                 <td>{vector}</td>\
                 <td class=\"mono\">{started}</td>\
                 <td>{dur}</td>\
                 <td>{peak} Gbps <span class=\"muted\">· {mpps} Mpps</span></td>\
                 <td>{mit}</td></tr>",
                target = esc(&a.target),
                ip = if a.ip.trim().is_empty() {
                    String::new()
                } else {
                    format!("<div class=\"mono muted\">{}</div>", esc(&a.ip))
                },
                vector = esc(&a.vector),
                started = esc(&a.started_at),
                dur = esc(&duration_label(a.duration_seconds)),
                peak = esc(&fmt_decimal(a.peak_gbps)),
                mpps = esc(&fmt_decimal(a.peak_mpps)),
                mit = mit,
            ));
        }
        html.push_str("</tbody></table></div>");
        html
    };

    DDOS_TEMPLATE
        .replace("%%SUMMARY%%", &render_ddos_summary(snap))
        .replace("%%CHART%%", &render_ddos_chart(snap))
        .replace("%%RUNNING%%", &running_html)
        .replace("%%FINISHED%%", &finished_html)
}

fn render(snap: &Snapshot, started: &Instant) -> String {
    let uptime_secs = started.elapsed().as_secs();
    let uptime = if uptime_secs < 60 {
        format!("{} dtk", uptime_secs)
    } else if uptime_secs < 3600 {
        format!("{} mnt", uptime_secs / 60)
    } else if uptime_secs < 86400 {
        format!("{} jam", uptime_secs / 3600)
    } else {
        format!("{} hari", uptime_secs / 86400)
    };

    let min_price = snap
        .products
        .iter()
        .map(|p| {
            if p.discount > 0.0 && p.discount < 100.0 {
                p.price * (1.0 - p.discount / 100.0)
            } else {
                p.price
            }
        })
        .filter(|v| *v > 0.0)
        .fold(f64::INFINITY, f64::min);
    let min_price_txt = if min_price.is_finite() {
        rp(min_price)
    } else {
        "-".to_string()
    };

    TEMPLATE
        .replace("%%GAME_COUNT%%", &snap.games.len().to_string())
        .replace("%%NEST_COUNT%%", &snap.nests.len().to_string())
        .replace("%%GAMES%%", &render_games(snap))
        .replace("%%CHIPS%%", &render_chips(snap))
        .replace("%%PRODUCTS%%", &render_products(snap))
        .replace("%%PRODUCTS_JSON%%", &render_products_json(snap))
        .replace("%%UPDATES%%", &render_updates(snap))
        .replace("%%MARQUEE%%", &render_marquee(snap))
        .replace("%%UPTIME%%", &esc(&uptime))
        .replace("%%MIN_PRICE%%", &esc(&min_price_txt))
}

async fn page(State(state): State<Arc<AppState>>) -> Html<String> {
    let snap = snapshot(&state).await;
    Html(render(&snap, &state.started))
}

async fn ddos_page(State(state): State<Arc<AppState>>) -> Html<String> {
    let snap = snapshot(&state).await;
    Html(render_ddos(&snap, &state.started))
}

async fn health(State(state): State<Arc<AppState>>) -> impl IntoResponse {
    let snap = snapshot(&state).await;
    let body = format!(
        "{{\"status\":\"ok\",\"games\":{},\"products\":{}}}",
        snap.games.len(),
        snap.products.len()
    );
    (
        StatusCode::OK,
        [(header::CONTENT_TYPE, "application/json")],
        body,
    )
}

async fn robots() -> impl IntoResponse {
    (
        StatusCode::OK,
        [(header::CONTENT_TYPE, "text/plain")],
        "User-agent: *\nAllow: /\n",
    )
}

#[tokio::main]
async fn main() {
    let addr = env_or("LANDING_ADDR", "127.0.0.1:3100");
    let host = env_or("LANDING_DB_HOST", "127.0.0.1");
    let port = env_or("LANDING_DB_PORT", "3306");
    let user = env_or("LANDING_DB_USER", "rensth");
    let pass = env_or("LANDING_DB_PASS", "rensth");
    let name = env_or("LANDING_DB_NAME", "rensth");

    let url = format!("mysql://{user}:{pass}@{host}:{port}/{name}");
    let pool = match mysql::Opts::from_url(&url).map(Pool::new) {
        Ok(Ok(pool)) => Some(pool),
        other => {
            eprintln!("landing: could not open MySQL pool ({other:?}); serving without DB");
            None
        }
    };

    let state = Arc::new(AppState {
        pool,
        cache: RwLock::new((None, Snapshot::default())),
        started: Instant::now(),
    });

    // Warm the cache in the background so the first visitor is already fast.
    {
        let warm = state.clone();
        tokio::spawn(async move {
            let _ = snapshot(&warm).await;
        });
    }

    let app = Router::new()
        .route("/", get(page))
        .route("/landing", get(page))
        .route("/ddos", get(ddos_page))
        .route("/health", get(health))
        .route("/robots.txt", get(robots))
        .with_state(state);

    let listener = match tokio::net::TcpListener::bind(&addr).await {
        Ok(l) => l,
        Err(err) => {
            eprintln!("landing: failed to bind {addr}: {err}");
            std::process::exit(1);
        }
    };
    eprintln!("rensth-landing listening on http://{addr}");
    axum::serve(listener, app).await.unwrap();
}
