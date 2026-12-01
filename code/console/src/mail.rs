//! Outgoing email (Claude's file; BJ, Nov 30 2026): the one-time sign-in link. One small HTTP call to the mail service.
//! Off until BJ sets, in .env.live (deploy passes them to the app):
//!   NALA_EMAIL_PROVIDER = resend | postmark
//!   NALA_EMAIL_KEY      = the service's API key (a secret)
//!   NALA_EMAIL_FROM     = the sender, e.g. "Pedigreed Yacht Guide <signin@yachtpedigree.com>" (its domain verified at the service)
//! With them unset the site keeps saying sign-in opens soon (or, on staging, shows the link on the page).

use anyhow::{Result, bail};

pub fn configured() -> bool {
    ["NALA_EMAIL_PROVIDER", "NALA_EMAIL_KEY", "NALA_EMAIL_FROM"].iter().all(|k| std::env::var(k).map(|v| !v.trim().is_empty()).unwrap_or(false))
}

/// Send one email (plain text and simple HTML)
pub async fn send(to: &str, subject: &str, text: &str, html: &str) -> Result<()> {
    send_reply_to(to, None, subject, text, html).await
}

/// The JSON body for the provider; Reply-To only when given
fn payload(provider: &str, from: &str, to: &str, reply_to: Option<&str>, subject: &str, text: &str, html: &str) -> Option<serde_json::Value> {
    let mut v = match provider {
        "resend" => serde_json::json!({ "from": from, "to": [to], "subject": subject, "text": text, "html": html }),
        "postmark" => serde_json::json!({ "From": from, "To": to, "Subject": subject, "TextBody": text, "HtmlBody": html, "MessageStream": "outbound" }),
        _ => return None,
    };
    if let Some(r) = reply_to.map(str::trim).filter(|r| !r.is_empty()) {
        if provider == "resend" { v["reply_to"] = serde_json::json!([r]); } else { v["ReplyTo"] = serde_json::json!(r); }
    }
    Some(v)
}

/// Send one email with an optional Reply-To (e.g. the visitor who wrote an inquiry)
pub async fn send_reply_to(to: &str, reply_to: Option<&str>, subject: &str, text: &str, html: &str) -> Result<()> {
    let provider = std::env::var("NALA_EMAIL_PROVIDER").unwrap_or_default();
    let key = std::env::var("NALA_EMAIL_KEY").unwrap_or_default();
    let from = std::env::var("NALA_EMAIL_FROM").unwrap_or_default();
    let client = reqwest::Client::builder().timeout(std::time::Duration::from_secs(15)).build()?;
    let provider = provider.trim().to_lowercase();
    let Some(body) = payload(&provider, &from, to, reply_to, subject, text, html) else {
        bail!("NALA_EMAIL_PROVIDER '{provider}' is not resend or postmark")
    };
    let resp = if provider == "resend" {
        client.post("https://api.resend.com/emails").bearer_auth(key.trim()).json(&body).send().await?
    } else {
        client.post("https://api.postmarkapp.com/email").header("X-Postmark-Server-Token", key.trim())
            .header("Accept", "application/json").json(&body).send().await?
    };
    if !resp.status().is_success() {
        let status = resp.status();
        let body: String = resp.text().await.unwrap_or_default().chars().take(300).collect();
        bail!("mail service said {status}: {body}");
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    #[test]
    fn reply_to_in_payload() {
        let r = super::payload("resend", "f", "t", Some("a@b.com"), "s", "x", "h").unwrap();
        assert_eq!(r["reply_to"][0], "a@b.com");
        let p = super::payload("postmark", "f", "t", Some("a@b.com"), "s", "x", "h").unwrap();
        assert_eq!(p["ReplyTo"], "a@b.com");
        assert!(super::payload("resend", "f", "t", None, "s", "x", "h").unwrap().get("reply_to").is_none());
        assert!(super::payload("postmark", "f", "t", Some(" "), "s", "x", "h").unwrap().get("ReplyTo").is_none());
        assert!(super::payload("other", "f", "t", None, "s", "x", "h").is_none());
    }
}
