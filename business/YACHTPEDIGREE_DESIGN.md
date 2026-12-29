# Yacht Pedigree

## Design

```mermaid
flowchart TB
  SRC["Sources<br/>brokers, NOAA AIS,<br/>Coast Guard, Canada, FCC"]
  OPS["Owner's Mac<br/>loaders, Terraform,<br/>release scripts"]
  V["Visitors and<br/>members"]
  C["Curators"]
  GH["GitHub Actions<br/>builds images"]
  subgraph azure["Azure"]
    subgraph aca["Container Apps"]
      J["Scraper job<br/>Rust, wakes every 30 min"]
      W["Public site<br/>Rust, axum"]
      K["Curators app<br/>Microsoft sign-in"]
    end
    L["Log Analytics"]
    BL[("Blob Storage<br/>raw pages")]
    subgraph pg["PostgreSQL Flexible Server 16"]
      B[("bronze<br/>sources, runs")]
      R[("ref<br/>lookups, schedule")]
      CO[("core<br/>boats, JSONB facts,<br/>change log")]
      G[("gold<br/>page views")]
      M[("member<br/>accounts, purchases")]
    end
  end
  EXT["Stripe payments<br/>Resend email"]
  aca -. "logs" .-> L
  SRC --> J
  SRC -- "by hand" --> OPS
  OPS -- "push" --> GH
  GH -- "images" --> aca
  OPS -- "loads, migrations" --> B
  V --> W
  C --> K
  J --> BL
  J --> B
  B --> CO
  R --> CO
  CO --> G
  W -- "reads" --> G
  W --> M
  W --> EXT
  K -- "review" --> CO
  classDef app fill:#dbe8f7,stroke:#193C66,color:#0e0e0e
  classDef data fill:#e3f1e6,stroke:#2f6b3d,color:#0e0e0e
  classDef ext fill:#f6efdf,stroke:#8a6d2f,color:#0e0e0e
  class W,K,J,L app
  class B,CO,G,R,M,BL data
  class EXT,SRC,OPS,GH,V,C ext
```

## Process flow: source to page

```mermaid
flowchart TB
    S1["Schedule says a source is due"] --> S2{"Site policy<br/>allows it?"}
    S2 -- "no" --> S3["Not fetched"]
    S2 -- "yes" --> S4["Polite fetch"]
    S4 --> S5["Keep raw page in Blob Storage"]
    S5 --> S6["Rust loaders pull out facts,<br/>each tied to its source"]
    S6 --> S7["Facts wait as proposed"]
    S7 --> S8{"Curator<br/>accepts?"}
    S8 -- "unsure" --> S7
    S8 -- "no" --> S9["Rejected, off the pages"]
    S8 -- "yes" --> S10["Accepted fact,<br/>written to the change log"]
    S10 --> S11["Gold views"] --> S12["Public page<br/>with sources shown"]
    S12 --> S13["Member signs in,<br/>buys with Stripe"]
  classDef s fill:#dbe8f7,stroke:#193C66,color:#0e0e0e
  classDef q fill:#f6efdf,stroke:#8a6d2f,color:#0e0e0e
  classDef g fill:#e3f1e6,stroke:#2f6b3d,color:#0e0e0e
  classDef x fill:#f7dede,stroke:#8f2f2f,color:#0e0e0e
  class S1,S4,S5,S6,S7,S11,S13 s
  class S2,S8 q
  class S10,S12 g
  class S3,S9 x
```

## Process flow: change to live

```mermaid
flowchart TB
    R1["Change built and tested"] --> R2{"Owner<br/>says go?"}
    R2 -- "no" --> R3["Stays local"]
    R2 -- "yes" --> R4{"Rehearsal and<br/>page check pass?"}
    R4 -- "no" --> R5["Stop, live untouched"]
    R4 -- "yes" --> R6["Complete backup before"]
    R6 --> R7["Push, build images"]
    R7 --> R8["Migrations, then deploy"]
    R8 --> R9["Compare every public page"]
    R9 --> R10["Complete backup after"]
  classDef s fill:#dbe8f7,stroke:#193C66,color:#0e0e0e
  classDef q fill:#f6efdf,stroke:#8a6d2f,color:#0e0e0e
  classDef g fill:#e3f1e6,stroke:#2f6b3d,color:#0e0e0e
  classDef x fill:#f7dede,stroke:#8f2f2f,color:#0e0e0e
  class R1,R7,R8,R9 s
  class R2,R4 q
  class R6,R10 g
  class R3,R5 x
```
