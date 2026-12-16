//! Services pages on the public site (road to 3.0, BJ Dec 1 2026) and BJ's Inquiries tab in the console.
//!   /services                 the overview
//!   /services/research        a written pedigree report on one boat, done by BJ (paid, quoted first)
//!   /services/brokers         pedigree pages for brokers' classic listings
//!   /services/owners          a documented history for owners getting ready to sell
//!   /services/resources       finding a surveyor, insurance, transport (independent directories only)
//! Each offer page has one inquiry form (member.inquiry, migration 47). BJ answers by email himself; nothing is charged online.

use crate::esc;
use anyhow::Result;
use sqlx::{PgConnection, Row};

#[derive(serde::Deserialize, Default)]
pub struct InquiryForm {
    #[serde(default)] pub email: String,
    #[serde(default)] pub boat: String,
    #[serde(default)] pub message: String,
    /// honeypot: people never see it, form-filling robots fill it in
    #[serde(default)] pub website: String,
}

const OFFERS: &[(&str, &str)] = &[("research", "Research report"), ("brokers", "For brokers"), ("owners", "For owners")];

fn kind_of(slug: &str) -> Option<&'static str> {
    match slug { "research" => Some("research"), "brokers" => Some("broker"), "owners" => Some("owner"), _ => None }
}

fn article(body: &str) -> String { format!(r#"<article class="report">{body}</article>"#) }

fn tabs(current: &str) -> String {
    let mut t = String::from(r#"<p class="muted"><a href="/services">Yard Services</a> · <a href="/pricing">Pricing</a>"#);
    for (slug, name) in OFFERS {
        if *slug == current { t += &format!(" · <b>{name}</b>"); } else { t += &format!(r#" · <a href="/services/{slug}">{name}</a>"#); }
    }
    t + r#" · <a href="/services/resources">Surveyors &amp; insurance</a></p>"#
}

/// /services/yards: the curator's yard list (BJ Dec 15 2026: all on business/YARD_LIST.md except Oyster)
pub fn yards() -> String {
    article(&include_str!("../editorial/yards.html").replace("{TABS}", &tabs("yards")))
}

/// The builders under "Back to the builder" on /services, as they are named in the data
pub fn takes_boats_back(yard: &str) -> bool {
    ["Gozzard Yachts", "Hinckley", "Nautor's Swan", "Baltic Yachts", "Lyman-Morse", "Spirit Yachts"].contains(&yard) || yard.starts_with("Huckins")
}

/// The overview page
pub fn overview() -> String {
    article(&format!(r#"<p class="kicker">Services</p><h1>Know the boat before you buy her</h1>{}
<p>The Pedigreed Yacht Guide documents classic American sailing yachts hull by hull: who designed and built her, her Coast Guard
record, her sister ships and what her class sells for. Beyond the public pages and the $29 dossier, we offer three services.</p>
<h2><a href="/services/research">Research report on one boat</a></h2>
<p>You name the boat; we write up her pedigree and history, the class's known weak spots, and what to ask your surveyor.</p>
<h2><a href="/services/brokers">Pedigree pages for brokers</a></h2>
<p>A documented history page for your classic listing, to show buyers why she is worth her asking price.</p>
<h2><a href="/services/owners">For owners getting ready to sell</a></h2>
<p>Put your boat's documented history, refits and care in one place a buyer can trust.</p>
<p class="muted">Not a marine survey or appraisal: always have a boat surveyed before you buy her. See the <a href="/legal/disclaimer">Disclaimer</a>.</p>"#,
        tabs("")))
}

/// An offer page with its form; `msg` is shown above the form (a thank-you or what needs fixing)
pub fn offer(slug: &str, f: &InquiryForm, msg: &str) -> Option<(&'static str, String)> {
    let (title, intro, boat_label, ask) = match slug {
        "research" => ("Research report on one boat", r#"<h1>A research report on the boat you're looking at</h1>
<p>Before you make an offer on a classic yacht, we write you a report on that one boat, by hand. A person reads every source, not a script.</p>
<h2>What you get</h2><ul>
<li><b>Her pedigree:</b> designer, builder, hull number and where she sits in the class's history.</li>
<li><b>Her record:</b> Coast Guard documentation history (names, hailing ports, years), and every listing of her we can find, with asking prices.</li>
<li><b>Her class:</b> the known weak spots of the design (centerboard trunks, keel bolts, chainplates, deck core and the like), and what to have the surveyor look at.</li>
<li><b>The money:</b> what sister ships have asked, in today's dollars, and how she compares.</li>
<li><b>Questions to ask</b> the seller and the broker.</li></ul>
<h2>Price</h2><p><b>From $179.</b> Quoted before any work starts; boats with a long or tangled history may cost more.
Delivered by email, usually within a week.</p>"#,
            "Which boat? (name, model and year, or a link to the listing)", "Anything we should know? What worries you about her?"),
        "brokers" => ("For brokers", r#"<h1>Pedigree pages for your classic listings</h1>
<p>Buyers of classic yachts pay for provenance. A pedigree page shows them why your listing is worth her asking price:
her designer and builder, her Coast Guard record, her place in the class, and how she compares with her sister ships.</p>
<h2>What you get</h2><ul>
<li>A page for the boat on yachtpedigree.com, linked from her class page, that you can link from your listing.</li>
<li>Her documented history, checked against the sources and corrected when the record is wrong.</li>
<li>Class context: how many survive, what sister ships have asked.</li></ul>
<h2>Price</h2><p><b>Free for our founding brokers while we launch.</b> Tell us about the listing below and we'll be in touch.</p>"#,
            "Which listing? (boat, model and year, or a link)", "Your brokerage and anything we should know"),
        "owners" => ("For owners", r#"<h1>Getting ready to sell a classic?</h1>
<p>The best-kept boats lose money at sale because nobody can see the care that went into them. We put your boat's documented history
in one place a buyer can trust: her pedigree, her Coast Guard record, and the refits and upgrades you can document.</p>
<h2>What you get</h2><ul>
<li>A history page for your boat, linked from her class page.</li>
<li>Your refits and upgrades recorded with their dates (we never publish owners' names).</li>
<li>Her place in the class: how many survive, what sister ships have asked.</li></ul>
<h2>Does she qualify?</h2><p>Nala's general rule is at least $200,000 all in, counting the work she's had or still needs. A low asking price doesn't rule her out.
<a href="/guide/cheap-classic">Why the rule</a></p>
<h2>Price</h2><p><b>Free for founding owners while we launch.</b> Tell us about her below.</p>"#,
            "Which boat? (name, model and year)", "What has been done to her? Refits, repowers, new rig, sails..."),
        _ => return None,
    };
    let v = |s: &str| esc(s);
    Some((title, article(&format!(r#"<p class="kicker">Services</p>{}{intro}{msg}
<form method="post" action="/services/{slug}" class="buy">
<p><label>Your email<br><input type="email" name="email" value="{}" maxlength="200" required style="width:100%"></label></p>
<p><label>{boat_label}<br><input name="boat" value="{}" maxlength="300" style="width:100%"></label></p>
<p><label>{ask}<br><textarea name="message" rows="6" maxlength="4000" required style="width:100%">{}</textarea></label></p>
<p style="position:absolute;left:-9999px" aria-hidden="true"><label>Leave this empty<input name="website" tabindex="-1" autocomplete="off"></label></p>
<p class="muted">We use your email only to answer you (see <a href="/legal/privacy">Privacy</a>). Please don't send card numbers.</p>
<p><button class="ok">Send</button></p></form>
<p class="muted">Not a marine survey or appraisal: always have a boat surveyed before you buy her.</p>"#,
        tabs(slug), v(&f.email), v(&f.boat), v(&f.message)))))
}

/// Where new-inquiry notices go (BJ, Dec 1 2026)
const NOTICE_TO: &str = "nalayachtpedigree@gmail.com";

/// The notice email for a saved inquiry: (subject, text, html). Reply-To is the visitor, so BJ can just hit Reply.
fn notice(kind: &str, email: &str, boat: &str, msg: &str) -> (String, String, String) {
    let one_line = |s: &str| s.split_whitespace().collect::<Vec<_>>().join(" ");
    let boat = one_line(&boat.chars().take(300).collect::<String>());
    let about = if boat.is_empty() { String::new() } else { format!(" ({})", boat.chars().take(80).collect::<String>()) };
    let subject = format!("New {kind} inquiry from {email}{about}");
    let text = format!("New {kind} inquiry on yachtpedigree.com\n\nFrom: {email}\nBoat: {}\n\n{msg}\n\nReply to this email to answer. Mark it answered on the console's Inquiries tab.",
        if boat.is_empty() { "-" } else { &boat });
    let html = format!(r#"<p>New {kind} inquiry on yachtpedigree.com</p><p>From: {}<br>Boat: {}</p><p style="white-space:pre-wrap">{}</p><p>Reply to this email to answer. Mark it answered on the console's Inquiries tab.</p>"#,
        esc(email), if boat.is_empty() { "-".to_string() } else { esc(&boat) }, esc(msg));
    (subject, text, html)
}

/// Save an inquiry; Err(message to show) when something needs fixing. Robots (honeypot filled) get a quiet success.
pub async fn save(conn: &mut PgConnection, slug: &str, f: &InquiryForm) -> Result<std::result::Result<(), String>> {
    let Some(kind) = kind_of(slug) else { return Ok(Err("Unknown service.".into())) };
    if !f.website.is_empty() { return Ok(Ok(())); }
    let email = f.email.trim().to_lowercase();
    let at = email.find('@');
    if email.len() < 5 || email.len() > 200 || at.is_none() || !email[at.unwrap()..].contains('.') || email.contains(char::is_whitespace) {
        return Ok(Err("Please give an email address we can answer.".into()));
    }
    let msg = f.message.trim();
    if msg.chars().count() < 10 || msg.chars().count() > 4000 { return Ok(Err("Please write at least a sentence (up to 4,000 characters).".into())); }
    if msg.chars().filter(|c| c.is_ascii_digit()).count() >= 13
        && msg.split(|c: char| !(c.is_ascii_digit() || c == ' ' || c == '-')).any(|p| p.chars().filter(|c| c.is_ascii_digit()).count() >= 13) {
        return Ok(Err("Please don't send card numbers.".into()));
    }
    let recent: i64 = sqlx::query_scalar("SELECT count(*) FROM member.inquiry WHERE email = $1 AND created_at > now() - interval '1 hour'")
        .bind(&email).fetch_one(&mut *conn).await?;
    if recent >= 3 { return Ok(Err("Thank you, we already have your messages and will answer soon.".into())); }
    let boat = f.boat.trim();
    let r = sqlx::query("INSERT INTO member.inquiry (kind, email, boat, message) VALUES ($1, $2, NULLIF($3, ''), $4)")
        .bind(kind).bind(&email).bind(boat.chars().take(300).collect::<String>()).bind(msg).execute(&mut *conn).await;
    match r {
        Ok(_) => {
            // Notice to BJ in the background: the visitor's page never waits on, or fails because of, the mail service
            if crate::mail::configured() {
                let (subject, text, html) = notice(kind, &email, boat, msg);
                tokio::spawn(async move {
                    if let Err(e) = crate::mail::send_reply_to(NOTICE_TO, Some(&email), &subject, &text, &html).await {
                        eprintln!("inquiry notice email failed (inquiry is saved): {e}");
                    }
                });
            } else {
                println!("inquiry saved; no notice email (NALA_EMAIL_* not set)");
            }
            Ok(Ok(()))
        }
        Err(sqlx::Error::Database(e)) if e.code().as_deref() == Some("23514") => Ok(Err("Please check the form and try again.".into())),
        Err(e) => Err(e.into()),
    }
}

/// /services/resources: independent directories only (no paid placements, no referral deals yet)
pub fn resources() -> String {
    article(&format!(r#"<p class="kicker">Services</p><h1>Surveyors, insurance and transport</h1>{}
<p>We don't sell surveys, insurance or transport, and nobody pays to be listed here. These are the independent places to start.</p>
<h2>Marine surveyors</h2><ul>
<li><b>SAMS: Society of Accredited Marine Surveyors</b>: look for the letters AMS after a surveyor's name, and check the listing in SAMS's own member directory.</li>
<li><a href="https://www.namsglobal.org/" rel="noopener" target="_blank">NAMS: National Association of Marine Surveyors</a>: certified surveyors by region.</li></ul>
<p>For a classic, ask the surveyor how many boats of her type and age they have surveyed, and ask for a sample report.
On a centerboarder, see our <a href="/guide/centerboards">centerboard guide</a> first.</p>
<p>Before you make an offer, read <a href="/guide/insurance">Insuring a classic yacht</a>: what the underwriter will ask, and why to get a quote while the boat is still under offer.</p>
<p>Then read <a href="/guide/cheap-classic">What a cheap classic really costs</a>, the story of one low asking price.</p>
<p>And before you fall all the way in love: <a href="/guide/do-you-really-want-to">Do you really want to do this?</a> The bad cop goes first, then the good cop.</p>
<p>Then see <a href="/guide/where-dreams-meet-heartbreak">what happened to poor ZARIK</a>.</p>
<h2>Before you buy</h2><ul>
<li>Check her Coast Guard documentation yourself on the <a href="https://www.dco.uscg.mil/Our-Organization/Assistant-Commandant-for-Prevention-Policy-CG-5P/National-Vessel-Documentation-Center/" rel="noopener" target="_blank">National Vessel Documentation Center</a> (liens and ownership history are on the abstract of title).</li>
<li>Get insurance quotes before you close: some insurers want a recent survey for older boats, and some won't write boats past a certain age.</li></ul>
<p class="muted">Know a surveyor, yard or insurer who really knows classic yachts? <a href="/services/research">Tell us</a>.</p>"#,
        tabs("resources")))
}

/// Console: the Inquiries tab (new first, then the last 50 answered or closed)
pub async fn console_page(conn: &mut PgConnection) -> Result<String> {
    let rows = sqlx::query("(SELECT inquiry_id, kind, email, coalesce(boat, ''), message, to_char(created_at AT TIME ZONE 'America/New_York', 'Mon DD HH24:MI'), status, coalesce(note, '')
          FROM member.inquiry WHERE status = 'new' ORDER BY created_at)
        UNION ALL
        (SELECT inquiry_id, kind, email, coalesce(boat, ''), message, to_char(created_at AT TIME ZONE 'America/New_York', 'Mon DD HH24:MI'), status, coalesce(note, '')
          FROM member.inquiry WHERE status <> 'new' ORDER BY created_at DESC LIMIT 50)").fetch_all(&mut *conn).await?;
    let new = rows.iter().filter(|r| r.get::<String, _>(6) == "new").count();
    let mut h = format!(r#"<h2>Inquiries</h2><p class="muted">{new} new. From the services pages (research reports, brokers, owners).
Answer by email from your own mailbox, then mark it answered.</p>"#);
    if rows.is_empty() { return Ok(h + "<p>None yet.</p>"); }
    h += "<table><tr><th>When</th><th>What</th><th>From</th><th>Boat</th><th>Message</th><th></th></tr>";
    for r in &rows {
        let (id, kind, email, boat, msg, when, status, note): (i64, String, String, String, String, String, String, String) =
            (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4), r.get(5), r.get(6), r.get(7));
        let act = if status == "new" {
            format!(r##"<form hx-post="/inquiry/{id}/answered" hx-target="#detail" style="display:inline"><input name="note" placeholder="note (only you see it)"> <button class="ok">Answered</button></form>
<form hx-post="/inquiry/{id}/closed" hx-target="#detail" style="display:inline"><button>Close (spam / no reply)</button></form>"##)
        } else { format!("{}{}", esc(&status), if note.is_empty() { String::new() } else { format!(": {}", esc(&note)) }) };
        h += &format!(r#"<tr{}><td>{}</td><td>{}</td><td><a href="mailto:{}">{}</a></td><td>{}</td><td style="white-space:pre-wrap">{}</td><td>{act}</td></tr>"#,
            if status == "new" { "" } else { r#" class="done""# }, esc(&when), esc(&kind), esc(&email), esc(&email), esc(&boat), esc(&msg));
    }
    Ok(h + "</table>")
}

pub async fn decide(conn: &mut PgConnection, id: i64, status: &str, note: &str) -> Result<()> {
    anyhow::ensure!(matches!(status, "answered" | "closed"), "status must be answered or closed");
    sqlx::query("UPDATE member.inquiry SET status = $2, note = NULLIF(left($3, 2000), '') WHERE inquiry_id = $1")
        .bind(id).bind(status).bind(note.trim()).execute(&mut *conn).await?;
    Ok(())
}

#[cfg(test)]
mod tests {
    #[test]
    fn pages() {
        assert!(super::overview().contains("/services/research"));
        let f = super::InquiryForm::default();
        assert!(super::offer("research", &f, "").unwrap().1.contains(r#"name="website""#));
        assert!(super::offer("brokers", &f, "").is_some() && super::offer("owners", &f, "").is_some());
        assert!(super::offer("nope", &f, "").is_none());
        assert!(super::resources().contains("namsglobal.org"));
    }

    #[test]
    fn notice_email() {
        let (subj, text, html) = super::notice("research", "a@b.com", "Bermuda 40\nhull 12", "Is she <b>sound</b>?");
        assert_eq!(subj, "New research inquiry from a@b.com (Bermuda 40 hull 12)");
        assert!(text.contains("Is she <b>sound</b>?") && text.contains("Boat: Bermuda 40 hull 12"));
        assert!(html.contains("&lt;b&gt;sound") && !html.contains("<b>sound"));
        let (subj, text, _) = super::notice("owner", "a@b.com", "", "hello there");
        assert_eq!(subj, "New owner inquiry from a@b.com");
        assert!(text.contains("Boat: -"));
    }
}
