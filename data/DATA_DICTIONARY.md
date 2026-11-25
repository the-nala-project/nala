# Data dictionary (draft, from OUTLINE §5)

| Table | Key columns | Notes |
|---|---|---|
| builder | id, name, country, active_from, active_to | |
| designer | id, name, firm, era, lineage | Person or firm |
| yard | id, name, location, specialties, max_loa | Builders and refit/service yards |
| design | id, designer_id, design_no, name, year, specs (JSON) | |
| design_class | id, design_id, builder_id, model_name | Many-to-many design ↔ builder |
| hull | id, hin, hull_no, build_year, builder_id, design_class_id, build_country, build_yard_id, originality_score, restoration_grade | PRC-built excluded |
| vessel_name | hull_id, name, from_date, to_date | |
| identifier | hull_id, type (HIN/USCG/MMSI/sail/IMO), value | |
| listing | hull_id, broker, ask_price, currency, listed_on, removed_on, sold_price | |
| refit | id, hull_id, yard_id, naval_architect_id, start_date, end_date, type, trigger, cost, cost_verification, incident_id | |
| refit_item | refit_id, component, old_value, new_value, make_model | |
| spec_change | refit_item_id, field, before, after | |
| event | hull_id, type (race/passage/incident/survey), event_date, details (JSON) | |
| class_issue | design_class_id, issue, severity | Must link sources |
| source | id, url, publisher, retrieved_at, content_hash | |
| fact_source | fact_table, fact_id, source_id, confidence | Every fact ↔ sources |
| document | id, hull_id, kind, verification_level, embedding (vector) | pgvector |

## Member-side tables (MEMBER_FLOWS.md)
| Table | Key columns | Notes |
|---|---|---|
| member | id, email, auth_provider, display_name, region, home_port, created_at | No card data stored (payment processor holds it) |
| subscription | member_id, tier, billing_period, status, started_on, renews_on, processor_ref | |
| privacy_setting | member_id, setting, value | Defaults = most private |
| buyer_profile | member_id, hard_filters (JSON), weights (JSON), updated_at | From questionnaire |
| owned_hull | member_id, hull_id, verified (Y/N), visibility (private/members/public), open_to_offers (Y/N) | |
| maintenance_entry | id, member_id, hull_id, entry_date, yard_id, job_type, scope (JSON), cost, cost_band, share_level (private/anon_benchmark/public) | Private by default; anon entries feed cost_observation via aggregate view only |
| watch | member_id, target_type (hull/class/designer/builder/yard/saved_search), target_id, created_at | |
| alert_pref | member_id, channel (email/app/sms), cadence (instant/weekly/monthly/quarterly) | |
| notification | id, member_id, event_id, sent_at, channel | Delivery log |
| audit_access | staff_id, table, row_id, accessed_at | Staff access to private rows |

## Media and design evolution (MEDIA_AND_EVOLUTION.md)
| Table | Key columns | Notes |
|---|---|---|
| design_variant | id, design_class_id, mark (e.g. Mk I), year_from, year_to, hull_no_from, hull_no_to, changes (JSON), rig_options | Marks / versions within a class |
| variant_spec_delta | variant_id, field, previous_value, new_value, source_id | What changed vs previous mark |
| hull (add) | design_variant_id, rig (sloop/yawl/ketch…) | Hull ↔ its mark |
| media_asset | id, type (photo/video/plan/document/audio), title, taken_on, place, storage (object_store/link), uri, thumbnail_uri, duration, creator, rights (owned/licensed/owner_permission/link_only), visibility, source_id | Files in Azure Blob Storage; third-party = link only |
| media_link | media_id, target_type (hull/variant/class/designer/builder/yard/event), target_id, name_at_time | One asset ↔ many targets |
| media_transcript | media_id, segment_start, segment_end, text, embedding (vector) | Search inside videos |
| media_embedding | media_id, model, embedding (vector) | Photo similarity |
| media_tag | media_id, tag, suggested_by (model/human), confirmed (Y/N) | |

## Specs and ratings (SPECS_AND_RATINGS.md)
| Table | Key columns | Notes |
|---|---|---|
| spec | id, target_type (variant/hull), target_id, basis (designed/as_built/measured/after_refit), loa, lod, lwl, beam, draft, draft_board_up, air_draft, displacement_lb, disp_basis (light/half_load), ballast_lb, ballast_type, sail_area_total, i, j, p, e, keel_type, rudder_type, hull_material, deck_material, core, gross_tons, net_tons, engine, fuel, water, holding, berths, headroom, source_id, effective_from | Typed columns replace specs JSON |
| spec (virtual cols) | hull_speed, d_l, sa_d, ballast_ratio, csf, comfort_ratio, lwl_loa | Generated columns in PostgreSQL |
| stability | target_type, target_id, avs_deg, source_id | From ORC certificates / designer data |
| rating | id, target_type (class/variant/hull), target_id, rule (PHRF/ORC/ORR/IRC/CCA/MORC), value, region_fleet, configuration, cert_no, issued_on, source_id | History over time |
