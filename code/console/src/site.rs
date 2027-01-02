//! Public site pages added for the 1.0 roll-out (business/PLATFORM_REVIEW.md §2, §3 gaps 1, 4 and 8):
//!   /pricing                 what can be bought today, and what comes with member sign-in
//!   /legal/<page>            Terms, Privacy, Refunds, Disclaimer, Credits, Corrections (final Nov 30 2026; operator, contact and law in the consts below)
//!   /robots.txt, /sitemap.xml   for search engines (gap 8)
//! Gap 4: until member sign-in exists, only products in PUBLIC_PRODUCTS may be bought on the public site, and only for
//! one chosen boat, because the return link is the buyer's only key to what they bought.

use anyhow::Result;
use sqlx::{PgConnection, Row};

use crate::esc;

/// Products the public site may sell before sign-in exists (gap 4). The 3-pack and Owner membership stay off.
pub const PUBLIC_PRODUCTS: &[&str] = &["dossier_1", "market_1"];

/// Products that must be bought for one particular boat on the public site (the dossier opens on the return link)
pub fn needs_hull(product: &str) -> bool { product == "dossier_1" || product == "market_1" }

/// What a public visitor sees instead of the developer stub when a payment can't start
pub fn not_open() -> String {
    r#"<article class="report"><h1>Payments aren't open yet</h1><p>Hull Dossiers go on sale shortly. Nothing has been charged.</p>
<p><a href="/#classes">Back to the classes</a></p></article>"#.into()
}

/// Price of a Stripe price id, e.g. "$29" or "$3 a month"; None when Stripe isn't connected or doesn't answer quickly
async fn stripe_price(price_id: &str) -> Option<String> {
    let (key, _) = crate::stripe::key().ok()??;
    let v: serde_json::Value = reqwest::Client::new()
        .get(format!("https://api.stripe.com/v1/prices/{price_id}"))
        .basic_auth(key, None::<&str>)
        .timeout(std::time::Duration::from_secs(3))
        .send().await.ok()?.json().await.ok()?;
    let cents = v["unit_amount"].as_i64()?;
    let cur = v["currency"].as_str().unwrap_or("usd");
    let sym = if cur == "usd" { "$".to_string() } else { format!("{} ", cur.to_uppercase()) };
    let amount = if cents % 100 == 0 { format!("{sym}{}", cents / 100) } else { format!("{sym}{}.{:02}", cents / 100, cents % 100) };
    Some(match v["recurring"]["interval"].as_str() { Some(i) => format!("{amount} a {i}"), None => amount })
}

/// The Hull Dossier's price for boat pages ("$29"), asked of Stripe at most once an hour; None when Stripe doesn't answer
static DOSSIER_PRICE: std::sync::Mutex<Option<(std::time::Instant, String)>> = std::sync::Mutex::new(None);
pub async fn dossier_price(conn: &mut PgConnection) -> Result<Option<String>> {
    if let Some((at, p)) = DOSSIER_PRICE.lock().map(|g| g.clone()).unwrap_or(None) {
        if at.elapsed() < std::time::Duration::from_secs(3600) { return Ok(Some(p)) }
    }
    let id: Option<String> = sqlx::query_scalar::<_, Option<String>>(
        "SELECT stripe_price_id FROM member.product WHERE product = 'dossier_1' AND active").fetch_optional(&mut *conn).await?.flatten();
    let Some(id) = id else { return Ok(None) };
    let p = stripe_price(&id).await;
    if let (Some(p), Ok(mut g)) = (&p, DOSSIER_PRICE.lock()) { *g = Some((std::time::Instant::now(), p.clone())); }
    Ok(p)
}

/// The pricing page: live products with their Stripe price; the rest shown as "with member sign-in"
pub async fn pricing(conn: &mut PgConnection) -> Result<String> {
    let mut h = String::from(r#"<article class="report"><p class="kicker">Pricing</p><h1>What Nala offers</h1>
<p class="lede">The classes and their Class Profiles are free. A Hull Dossier is the full, sourced record of one boat.</p>
<div class="classes" style="grid-template-columns:repeat(auto-fill, minmax(260px, 1fr))">
<a href="/#classes"><b>Class Profiles</b><small>Free</small><small>Every class on file: production years, the hulls we know of, designer and builder, what owners have fitted.</small></a>"#);
    for r in sqlx::query("SELECT product, title, stripe_price_id FROM member.product WHERE active AND product = ANY($1) ORDER BY product")
        .bind(PUBLIC_PRODUCTS.iter().map(|s| s.to_string()).collect::<Vec<String>>()).fetch_all(&mut *conn).await? {
        let (code, title, price_id): (String, String, Option<String>) = (r.get(0), r.get(1), r.get(2));
        let price = match &price_id { Some(p) => stripe_price(p).await, None => None };
        if price_id.is_none() { continue }   // not on sale yet: not on the page
        let (price, how) = match (price_id.is_some(), price) {
            (true, Some(p)) => (p, "Choose a boat from any Class Profile, then buy its dossier from the boat's page."),
            (true, None) => ("Price shown at checkout".to_string(), "Choose a boat from any Class Profile, then buy its dossier from the boat's page."),
            (false, _) => ("Coming shortly".to_string(), "Preview any boat's dossier today from its Class Profile."),
        };
        let what = if code == "dossier_1" {
            " Lineage, specifications with their sources, sister ships, the market and survival record of one boat. Yours to keep. \
             You are never charged for a dossier with too little on file."
        } else { "" };
        h += &format!(r#"<a href="/#classes"><b>{}</b><small>{}</small><small>{}{}</small></a>"#, esc(&title), esc(&price), esc(how), esc(what));
    }
    if crate::public::SAMPLE_HULL.is_some() {
        h += r#"</div><p><a href="/sample"><b>See a sample Hull Dossier</b></a>: one whole dossier, free, so you know what you are buying.</p><div>"#;
    }
    // BJ Dec 30 2026: "get rid of the coming soon and planned not on sale yet stuff"; why a dossier costs anything, in his words
    h += r#"</div><h2>Why a dossier costs anything</h2>
<p>This site isn't run for profit, but it costs about $125 a month to keep up. Dossiers are the only way I ask for support.
There will never be any subscriptions, spam or adverts, and no mailing lists sold, either. <a href="/legal/privacy#never">The fine print →</a></p>
<p class="muted">Payments are handled by Stripe; Nala never sees or stores your card. See the <a href="/legal/refunds">refund policy</a>.</p></article>"#;
    Ok(h)
}

/// Who runs the site, how to reach us, which law governs, and the date of the current legal pages (BJ, Nov 30 2026)
pub const OPERATOR: &str = "Bernard Lachance, doing business as Pedigreed Yacht Guide";
pub const CONTACT: &str = "nalayachtpedigree@gmail.com";
pub const LAW: &str = "Florida";
pub const LEGAL_UPDATED: &str = "December 1, 2026";

/// The legal pages (PLATFORM_REVIEW §6). {OPERATOR}, {CONTACT}, {LAW} in the texts are filled from the consts above.
pub fn legal(page: &str) -> Option<(&'static str, String)> {
    let (title, body) = match page {
        "terms" => ("Terms of Service", r#"
<p>yachtpedigree.com, the Pedigreed Yacht Guide powered by Nala, is run by {OPERATOR} ("we", "us"). It publishes sourced information
about classic sailing yachts. By using this site or buying from it you agree to these terms. Questions: <a href="mailto:{CONTACT}">{CONTACT}</a>.</p>
<h2>What a Hull Dossier is</h2><p>A dossier gathers what public records, published sources and broker listings say about one boat, each fact with its
source. Facts a broker listing claims are marked as broker-claimed until verified. A dossier is research, not an inspection: it is
<b>not a marine survey, appraisal, title search, or legal, financial or insurance advice</b>. Have any boat surveyed before you buy it.</p>
<h2>Accuracy</h2><p>We work to get facts right and cite where each comes from, but sources can be wrong or out of date. We correct errors when
told (see <a href="/legal/corrections">Corrections</a>). We are not liable for decisions made on the strength of a dossier.</p>
<h2>Acceptable use</h2><p>A dossier you buy is for your own use. Do not resell it, republish it in bulk, or copy this site by automated
means (scraping, crawling beyond what our robots.txt allows).</p>
<h2>Member accounts and the class journal</h2><p>Members sign in with a one-time link sent to their email. In each
class's journal, members may share regattas and events, stories and cruises, and yard and service tips. By posting you confirm that what you
post is your own, true to the best of your knowledge, and that you may share it. You keep ownership of your post and give us a non-exclusive,
royalty-free licence to show it on this site. Posts appear under your display name, never your email, and only after we review them.
Do not name the owners of other boats, post anyone's personal details, or make claims about a business you cannot back with facts. We may
decline, edit for length, or remove any post, and close accounts that break these rules.</p>
<h2>Payments</h2><p>Payments are taken by Stripe. Prices are shown before you pay. See the <a href="/legal/refunds">refund policy</a>.</p>
<h2>No warranty</h2><p>The site and every dossier are provided "as is" and "as available", without warranties of any kind, express or
implied, including fitness for a particular purpose and accuracy, to the fullest extent the law allows.</p>
<h2>Limitation of liability</h2><p>To the fullest extent the law allows, we are not liable for any indirect, incidental or consequential loss,
and our total liability for any claim about a purchase is limited to the amount you paid for it.</p>
<h2>Governing law</h2><p>These terms are governed by the laws of the State of {LAW}, United States. Any dispute will be heard in the state or
federal courts located in {LAW}, unless the law where you live gives you the right to bring it there.</p>
<h2>Changes</h2><p>We may update these terms; the date of the current version is shown at the top of this page. The terms in force when you
bought something apply to that purchase.</p>"#),
        "privacy" => ("Privacy Policy", r#"
<p>We keep as little about you as we can.</p>
<h2>What we keep</h2><ul><li>Your email address, when you buy something or sign up, so we can deliver what you bought and send your receipt.</li>
<li>What you bought and when, with Stripe's payment reference.</li>
<li>If you become a member: your display name, the journal posts you send, and when you signed in.</li>
<li>If you write to us from a services page: your email, the boat you name and your message, so we can answer you.</li>
<li>Page views, so we know what is read: which page, when, your browser's family (Safari, Chrome...), whether it is a phone,
and the site that sent you. Not your IP address, and no cookie.</li></ul>
<h2>What we never keep</h2><ul><li>Card or bank details: Stripe takes the payment on its own page; we never see your card.</li>
<li>The names of private boat owners: they are never stored or published.</li></ul>
<h2>Cookies and tracking</h2><p>We set no advertising or tracking cookies. When you sign in we set one cookie that keeps you signed in
for 30 days; signing out removes it. Stripe sets its own cookies on its checkout page.</p>
<h2 id="never">No subscriptions, no spam, no adverts, no mailing lists</h2><p>Nothing on this site is sold by subscription and nothing renews or
charges you again: you pay once, for the dossier you choose. We send you only what you asked for: your receipt, your sign-in link, and an answer when you
write to us. We send no newsletters or marketing email, and your email address is never sold, rented, traded or lent to anyone. The site carries no
advertising and no advertising or tracking cookies.</p>
<h2>Who sees your data</h2><p>Stripe (payments) and our hosting provider, Microsoft Azure. We do not sell or share it with anyone else.</p>
<h2>Your choices</h2><p>Ask us to show you or delete what we hold about you by emailing <a href="mailto:{CONTACT}">{CONTACT}</a>. Purchase records we must keep for tax are kept
for as long as the law requires, and nothing more.</p>"#),
        "refunds" => ("Refund policy", r#"
<p>A Hull Dossier is digital and opens as soon as you have paid, so it is not refundable once opened, except as below.</p>
<ul><li><b>Never charged for a sparse dossier:</b> a dossier with too little on file cannot be bought; you are told before you pay.</li>
<li><b>Paid but it didn't open:</b> if a payment went through and the dossier did not open, email <a href="mailto:{CONTACT}">{CONTACT}</a> and we will open it or refund you.</li>
<li><b>Charged twice:</b> we refund the duplicate.</li>
<li><b>Errors:</b> if a dossier contains a factual error, we correct it (see <a href="/legal/corrections">Corrections</a>).</li></ul>"#),
        "disclaimer" => ("Disclaimer", r#"
<p>Nothing on this site is a marine survey, an appraisal or valuation, or legal, financial, tax or insurance advice. Asking prices and market
figures are what listings and records say, not a valuation of any boat. Always have a boat surveyed by a qualified marine surveyor, and take
professional advice, before you buy, insure or finance it.</p>"#),
        "credits" => ("Credits and sources", r#"
<p>Facts on this site come from public records and published sources, each cited where it is shown. Main sources:</p>
<ul><li>United States Coast Guard, Merchant Vessels of the United States (public information).</li>
<li>Transport Canada, Vessel Registration (Open Government Licence – Canada).</li>
<li>Yacht broker listings (marked broker-claimed until verified).</li>
<li>Published histories, class associations and archives, cited on the page where they are used.</li></ul>
<p>Images are credited where they appear when the author and licence are known. If a picture is yours and is not credited, tell us (see Corrections) and we will credit it or take it down. Video links go to their
publishers (for example Telltale Boats on YouTube).</p>"#),
        "corrections" => ("Corrections", r#"
<p>If something we publish about a boat is wrong, we want to know. Tell us what is wrong and, if you can, where the correct information is
published. We check every report against its source and correct the record; the correction is logged, never silently overwritten.</p>
<p>To report an error, email <a href="mailto:{CONTACT}">{CONTACT}</a>. We will not publish your name.</p>"#),
        _ => return None,
    };
    Some((title, format!(r#"<article class="report"><p class="kicker">Legal</p><h1>{title}</h1>
<p class="muted">Last updated {LEGAL_UPDATED}</p>{body}</article>"#,
        body = body.replace("{OPERATOR}", OPERATOR).replace("{CONTACT}", CONTACT).replace("{LAW}", LAW))))
}

pub const LEGAL_PAGES: &[(&str, &str)] = &[("terms", "Terms"), ("privacy", "Privacy"), ("refunds", "Refunds"),
    ("disclaimer", "Disclaimer"), ("credits", "Credits"), ("corrections", "Corrections")];

/// The curator's own story (BJ Dec 2)
pub const ABOUT: &str = include_str!("../editorial/about.html");

/// /kittery-point: BJ's own boyhood stories, worded and approved by him Dec 13 2026
pub fn kittery_point() -> String { include_str!("../editorial/kittery_point.html").replace("{CONTACT}", CONTACT) }
/// The curator's dad's boat, linked only from the Captain Nemo page (BJ Dec 13 2026)
pub const KITTERY_CELEBRITY: &str = include_str!("../editorial/kittery_celebrity.html");

/// /sail/vintage-customs (BJ Dec 13 2026): custom boats and small runs through 1965, by designer; Bud McIntosh's own group is on it
/// /luminaries and /west (BJ Dec 15 2026: "luninaries and west can go as staged")
pub fn luminaries() -> String { include_str!("../editorial/luminaries.html").replace("{CONTACT}", CONTACT) }
pub fn west() -> String { include_str!("../editorial/west.html").to_string() }
pub fn vintage_customs() -> String { crate::videos::fill_films(&include_str!("../editorial/vintage_customs.html").replace("{CONTACT}", CONTACT)).replace("bTuFU4qlcqU?autoplay=1&amp;rel=0", "bTuFU4qlcqU?autoplay=1&amp;rel=0&amp;start=568") }

/// Footer on every public page
pub fn footer() -> String {
    let links: Vec<String> = LEGAL_PAGES.iter().map(|(p, t)| format!(r#"<a href="/legal/{p}">{t}</a>"#)).collect();
    format!(r#"<footer style="padding:18px 28px;border-top:1px solid var(--line);font-size:13px;color:var(--muted);display:flex;gap:14px;flex-wrap:wrap">
<span>Pedigreed Yacht Guide · Powered by Nala</span><a href="/about">About</a><a href="/pricing">Pricing</a>{}{}</footer>"#, links.join(""), curators_link())
}

/// The discreet Curators link (BJ Dec 2): only once the curators app has an address
fn curators_link() -> String {
    std::env::var("NALA_CURATORS_URL").ok().filter(|u| u.starts_with("https://"))
        .map(|u| format!(r#"<a href="{}" rel="nofollow" style="margin-left:auto">Curators</a>"#, crate::esc(&u))).unwrap_or_default()
}

pub fn robots() -> String {
    format!("User-agent: *\nDisallow: /buy/\nDisallow: /stripe/\nDisallow: /thanks\nDisallow: /find\nSitemap: {}/sitemap.xml\n", crate::stripe::public_url())
}

/// Sitemap: the landing page, pricing, legal pages and every Class Profile
pub async fn sitemap(conn: &mut PgConnection) -> Result<String> {
    let base = crate::stripe::public_url();
    let mut urls = vec![format!("{base}/"), format!("{base}/about"), format!("{base}/story"), format!("{base}/kittery-point"), format!("{base}/voyages"), format!("{base}/pricing"), format!("{base}/builders"), format!("{base}/designers")];
    urls.extend(LEGAL_PAGES.iter().map(|(p, _)| format!("{base}/legal/{p}")));
    urls.push(format!("{base}/sail")); urls.push(format!("{base}/power")); urls.push(format!("{base}/sail/motor-sailors")); urls.push(format!("{base}/sail/far-east-built")); urls.push(format!("{base}/builders/great-lakes")); urls.push(format!("{base}/sail/vintage-customs")); urls.push(format!("{base}/luminaries")); urls.push(format!("{base}/west")); urls.push(format!("{base}/tall-sea-tales")); urls.push(format!("{base}/services/yards")); for (a, _) in crate::public::power_splits(&mut *conn).await? { urls.push(format!("{base}/power/{a}")); }
    urls.extend(crate::editorial::guide_slugs().map(|g| format!("{base}/guide/{g}")));
    urls.extend(["", "/research", "/brokers", "/owners", "/resources"].iter().map(|p| format!("{base}/services{p}")));
    for name in sqlx::query_scalar::<_, String>("SELECT design FROM gold.design_production WHERE hulls_on_file > 0")
        .fetch_all(&mut *conn).await? {
        urls.push(format!("{base}/class/{}", crate::public::slug(&name)));
    }
    // every boat whose dossier is for sale, at its one address (BJ Dec 9 2026: boats findable by name, to sell dossiers)
    // BJ Jan 2 2027 (Search Console: 3,598 "duplicate", 3,534 "crawled, not indexed", 10,482 "discovered, not indexed"): a boat file from one
    // source at 4-5 of 10 sections reads to Google as a copy of the next one, and 14,000 of them crowd out the class pages. Only files with
    // two or more sources, or 70% and up, are offered for crawling; the rest stay on the site as they are and join by themselves as they fill.
    for id in sqlx::query_scalar::<_, String>("WITH src AS (
            SELECT coalesce(r.to_entity, c.entity_id) AS hull, count(DISTINCT c.source_id) AS n FROM core.claim c
              LEFT JOIN core.relationship r ON r.from_entity = c.entity_id AND r.rel_type = 'listing_of' AND r.recorded_to IS NULL AND r.status <> 'rejected'
             WHERE c.recorded_to IS NULL AND c.status <> 'rejected' AND c.source_id IS NOT NULL GROUP BY 1),
          h AS (SELECT entity_id, gold.dossier_completeness(entity_id) AS pct FROM core.entity WHERE entity_type = 'hull')
        SELECT h.entity_id::text FROM h LEFT JOIN src ON src.hull = h.entity_id
         WHERE h.pct >= (SELECT value FROM member.setting WHERE name = 'min_dossier_pct') AND (coalesce(src.n, 0) >= 2 OR h.pct >= 70) ORDER BY 1")
        .fetch_all(&mut *conn).await? {
        urls.push(format!("{base}/dossier/{id}"));
    }
    if crate::public::SAMPLE_HULL.is_some() { urls.push(format!("{base}/sample")); }
    let mut x = String::from("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<urlset xmlns=\"http://www.sitemaps.org/schemas/sitemap/0.9\">\n");
    for u in urls { x += &format!("<url><loc>{}</loc></url>\n", esc(&u)); }
    Ok(x + "</urlset>\n")
}
