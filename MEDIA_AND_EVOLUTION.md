# Media library and design evolution

## Part 1: multimedia
The catalog is a multimedia database: photos, video, plans, documents, audio. Each asset attaches at the right **level**, so general material is shared and specific material stays with its boat.

| Level | Examples | Shown on |
|---|---|---|
| **Hull** (unique) | Owner video tours, sailing footage, refit progress photos, survey photos, race photos of that boat | That hull's page, across all its names |
| **Variant / mark** | Mk-specific brochures, deck plans, interior layouts, "what changed" photos | Every hull of that mark |
| **Design / class** | Origin story of the Bermuda 40, Tripp design drawings, class histories, documentaries, owner-association films | Class page + every hull in the class |
| **Designer / builder / yard** | Designer biographies and interviews, yard tours, building-process footage, restoration project films | Their pages + linked hulls |
| **Event** | Newport–Bermuda race footage, regatta galleries, launch ceremonies | Event page + participating hulls |

One asset can link to several things (e.g. a regatta photo showing three Bermuda 40s → three hulls + the event).

### Asset record
- Type (photo / video / plan / document / audio), title, date taken, place.
- Linked hull(s), and **which name the boat had then** (a 1972 photo shows her original name).
- Creator / photographer, **rights**: owned by us, licensed, owner-contributed with permission, or third-party (link/embed only).
- Source and verification.
- For video: duration, chapters, transcript.

### Storage (keeps the free tier workable)
- **Files we own or are licensed:** Azure Blob Storage, referenced from PostgreSQL; thumbnails generated on upload.
- **Third-party video (YouTube, Vimeo, news sites):** **link/embed only, never copied.** Store URL + metadata + our own summary.
- **Metadata, links and search data:** Azure PostgreSQL (pgvector).

### AI on media (PostgreSQL + Azure AI showcase)
| Capability | How | Member use |
|---|---|---|
| Search inside videos | Azure AI Speech transcripts → text embeddings (pgvector) | "Find videos where someone discusses Bermuda 40 keel bolts" |
| Photo similarity | Image embeddings (Azure AI Vision) | "Show hulls that look like this one" (deckhouse, sheer, cove stripe) |
| Identify a hull in a photo | Sail numbers, transom names via OCR + similarity, human-confirmed | Tag old photos to the right hull |
| Read plans and brochures | OCR → text embeddings | Search specs and features across brochures |
| Auto-tagging | Model-suggested tags (rig, sail plan, interior shots), human-reviewed | Browse by feature |

### Rights and privacy rules
- No media shown without a known rights status.
- Owner-contributed media: owner sets visibility per asset (private / members / public), same as the maintenance log.
- Faces and people on board: members-only unless consent; removal on request.

## Part 2: design evolution (classes, marks, variants)
Designs evolve. The catalog models that explicitly instead of treating a class as one fixed thing.

```
Designer ─ Design (e.g. Tripp design for Hinckley, 1959)
             └─ Class (Bermuda 40)
                  ├─ Mark / variant (Mk I, Mk II, Mk III, ... verify)
                  │     ├─ Spec deltas vs previous mark
                  │     ├─ Rig options (sloop / yawl)
                  │     └─ Media at mark level
                  └─ Hulls (each linked to its mark, rig and options)
                         └─ Later changes via refits (spec_change)
```

### Per mark we record
- Years and hull-number range.
- What changed: hull, deck, rig, interior, engine, construction methods.
- Why it changed (designer/builder notes, period reviews).
- Spec table with deltas vs the previous mark.
- Known issues specific to that mark.
- Sources for every point.

### Bermuda 40 marks: to research
- Commonly referred to as Mk I, Mk II and Mk III, with sloop and yawl rigs and custom variations. **Exact count, years and differences to verify** with Hinckley records, the owners' association and period reviews before anything is published.
- This is the first research task for the class page; the "origins and evolution" story is a flagship piece of content for the demo and the product.

### Why it matters to buyers
- Price and value differ by mark. Mark-level comps are more accurate than class-wide ones.
- Known issues often belong to one mark or era, not the whole class.
- Restoration cost estimates use the mark's construction details.
- Collectors care: "a well-kept Mk I yawl" is a distinct thing to search for.

## Demo scope
- Bermuda 40 class page with origin story (text + a few licensed or linked media items).
- Mark table (once verified) and each demo hull linked to its mark.
- Transcript search over 2–3 linked public videos (with link-only rights) via pgvector.
