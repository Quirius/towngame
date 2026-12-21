---
schema_version: 1
project_id: "towngame"
plans:
  - id: "towngame-plan-001"
    title: "Design System 19E central workspace and deep management views"
    state: completed
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: null
    details: "System 19E and final System 19 consolidation are mostly settled at principle level. Overview keeps the town/map, and deep management uses a task-adaptive workspace. Exact layout remains prototype work."
    acceptance_criteria:
      - "The authoritative design document records an explicit System 19E resolution for the central workspace and deep management views."
      - "The design index and system status reflect that resolution."
    blocked_by: []
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "f63e24b9fafe0bd52788beaf3790bc90bae4d3c5"
        note: "Earlier continuation identified 19E as open, superseded by final System 19 at c05fd8a853baa56dd9c6902ef0a5df67cba51159."
  - id: "towngame-plan-002"
    title: "Resolve remaining System 19A navigation and planning workflow questions"
    state: completed
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: null
    details: "The final System 19 consolidation mostly settles seven top-level domains and the planning/navigation workflow; exact prototype refinements remain open."
    acceptance_criteria:
      - "The authoritative design document explicitly accepts or revises the navigation and workflow proposal."
      - "The System 19 status and design index distinguish the resulting accepted rules from remaining open questions."
    blocked_by:
      - "towngame-plan-001"
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "f63e24b9fafe0bd52788beaf3790bc90bae4d3c5"
        note: "Earlier 19A proposal was consolidated by final System 19 at c05fd8a853baa56dd9c6902ef0a5df67cba51159."
  - id: "towngame-plan-003"
    title: "Resolve the final collapse trigger"
    state: completed
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: null
    details: "System 07 monthly political overthrow accepted, with 50% cap, accessible estimated risk and a recovery opportunity. Exact curve tuning remains open."
    acceptance_criteria:
      - "The authoritative design document records an accepted final collapse trigger and its player warning behavior."
      - "The design index records the outcome of the reopened System 07 rule."
    blocked_by: []
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "f63e24b9fafe0bd52788beaf3790bc90bae4d3c5"
        note: "Final collapse trigger is explicitly reopened after System 18."
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "ff1acfcab909ca12fddd8fd72ecffa98c34e8613"
        note: "Accepted monthly collapse rule and updated locator."
      - path: "docs/DESIGN_INDEX.md"
        ref: "ff1acfcab909ca12fddd8fd72ecffa98c34e8613"
        note: "Updated system status and revision locator."
  - id: "towngame-plan-004"
    title: "Revisit Church–Lord control and legitimacy in System 18"
    state: completed
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: null
    details: "System 18 Church autonomy, finances, construction and political leverage settled at principle level; pilgrimage exclusive to Religious Centers."
    acceptance_criteria:
      - "The authoritative design document resolves the Church–Lord control and legitimacy model."
      - "The design index updates System 18 status to match the accepted design."
    blocked_by: []
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "f63e24b9fafe0bd52788beaf3790bc90bae4d3c5"
        note: "System 18 marks this model for a later revisit."
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "ff1acfcab909ca12fddd8fd72ecffa98c34e8613"
        note: "Accepted System 18A–18E consolidation."
      - path: "docs/DESIGN_INDEX.md"
        ref: "ff1acfcab909ca12fddd8fd72ecffa98c34e8613"
        note: "Updated system status and revision locator."
  - id: "towngame-plan-005"
    title: "Resolve System 22A warfare and territorial expansion scope"
    state: completed
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: null
    details: "System 22 mostly settled through 22K; strategic warfare with tributary relations, no second-town management, and definitive main-town defeat."
    acceptance_criteria:
      - "The owner chooses a warfare-control scope and whether optional limited territorial holdings belong in the design."
      - "The authoritative design and index record the accepted direction and remaining detailed questions."
    blocked_by: []
    evidence:
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "c05fd8a853baa56dd9c6902ef0a5df67cba51159"
        note: "System 22A continuation point leaves both scope decisions open."
      - path: "docs/TOWNGAME_DESIGN.md"
        ref: "ff1acfcab909ca12fddd8fd72ecffa98c34e8613"
        note: "Accepted System 22A–22K consolidation."
      - path: "docs/DESIGN_INDEX.md"
        ref: "ff1acfcab909ca12fddd8fd72ecffa98c34e8613"
        note: "Updated system status and revision locator."
  - id: "towngame-plan-006"
    title: "Review the proposed development milestone roadmap"
    state: "planned"
    window: "Backlog"
    priority: "medium"
    due_date: null
    completed_at: null
    details: "Review M0–M5, first playable scope and feature-packet workflow; select technology and initial delivery scope before implementation. This is a draft sequence, not a feature lock."
    acceptance_criteria:
      - "Owner reviews and approves or revises the milestone sequence and first playable scope."
      - "Technology and initial implementation scope are selected before building software."
    blocked_by: []
    evidence:
      - path: "docs/DEVELOPMENT_ROADMAP.md"
        ref: "ff1acfcab909ca12fddd8fd72ecffa98c34e8613"
        note: "Draft milestone and feature-detailing roadmap."
milestones: []
---

# TownGame roadmap

The front matter tracks the design work and owner review. [The living design](../docs/TOWNGAME_DESIGN.md) owns accepted rules; [the proposed development roadmap](../docs/DEVELOPMENT_ROADMAP.md) owns the draft milestone sequence. Systems 01–22 are mostly settled at principle level; System 23 is deferred. No software is implemented and no milestone schedule or deadline is implied.
