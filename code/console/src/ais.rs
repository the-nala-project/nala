//! Curator console: AIS tab (migration 50; infra/envs/live/load_ais.sh). MMSI / beam / draft proposed from the NOAA AIS vessel
//! list for the hulls it matched. ais:call_sign = the AIS call sign equals her USCG call sign (near certain);
//! ais:name+length = same name and a length within 15%, one-to-one (check the boat). Accepted MMSIs show on the boat's page.
//! Also FCC ship station licenses (tools/fcc_ships.py + load_fcc_mmsi.sh): fcc:ship_license = the license names her USCG
//! official number and an MMSI. Those that DIFFER from an accepted AIS MMSI come first: accepting one replaces the AIS value.

use anyhow::Result;
use sqlx::{PgConnection, Row};

use crate::esc;

pub async fn review(conn: &mut PgConnection) -> Result<String> {
    let rows = sqlx::query("SELECT c.claim_id, e.entity_id::text, e.label, c.attribute, c.value_text, c.asserted_by, coalesce(c.note, '')
           FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id AND e.entity_type = 'hull'
          WHERE (c.asserted_by LIKE 'ais:%' OR c.asserted_by LIKE 'fcc:%') AND c.status = 'proposed' AND c.recorded_to IS NULL
          ORDER BY coalesce(c.note, '') NOT LIKE 'DIFFERS%', c.asserted_by DESC, e.label, CASE c.attribute WHEN 'mmsi' THEN 0 ELSE 1 END, c.attribute LIMIT 5000")
        .fetch_all(&mut *conn).await?;
    let mut h = format!(r#"<h2>AIS and FCC</h2><p class="muted">{} facts proposed from the FCC ship station licenses and the NOAA AIS vessel
list (both public). <b>fcc:ship_license</b>: her FCC radio license names her USCG official number and this MMSI, near certain;
rows marked DIFFERS come first: the AIS name match you accepted is probably a different boat, and accepting the FCC value
replaces it. <b>ais:call_sign</b>: her AIS call sign equals her USCG call sign, near certain. <b>ais:name+length</b>: same name,
length within 15%, the only such pair: check that the boat looks right. Beam and draft are what her owner or installer typed into
her AIS set. Accepted MMSIs show on the boat's public page.</p><div id="aisq" data-scope>"#, rows.len());
    h += &crate::bulk_bar("aisq", &[
        ("Accept selected", "/ais-bulk/accepted".into(), "ok", ""),
        ("Reject selected", "/ais-bulk/rejected".into(), "no", "Reject the selected facts?"),
    ], "");
    h += "<table><tr><th></th><th>Boat</th><th>Fact</th><th>Value</th><th>How</th></tr>";
    for r in &rows {
        let (id, hull, label, a, v, by, note): (i64, String, String, String, String, String, String) =
            (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4), r.get(5), r.get(6));
        h += &format!(r#"<tr><td><input type="checkbox" class="pick" value="claim:{id}" onchange="nalaCount('#aisq')"></td><td><a href="/report/{hull}" target="_blank">{}</a></td><td>{}</td><td>{}<br><small class="muted">{}</small></td><td><small>{}</small></td></tr>"#,
            esc(&label), esc(&crate::friendly(&a)), esc(&v), esc(&note), esc(&by));
    }
    h += "</table></div>";
    Ok(h)
}
