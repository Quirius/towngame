# Towngame — Game Design


> **AUTHORITATIVE CURRENT SNAPSHOT — through System 22; base-design review 2026-12-21**
>
> This file supersedes earlier Towngame rolling design snapshots.
> When older sections conflict with a later explicitly marked revision, the later revision wins.
>
> Current design status:
>
> | System | Topic | Status |
> |---|---|---|
> | 01 | Time & Run Structure | Mostly settled |
> | 02 | Player Role & Presentation | Mostly settled |
> | 03 | Player Actions / AP / Projects | Mostly settled |
> | 04 | Population & Workforce | Mostly settled |
> | 05 | Resources & Economy | Mostly settled |
> | 06 | Buildings & Infrastructure | Mostly settled |
> | 07 | Unrest, Legitimacy & Collapse | **Mostly settled — monthly political overthrow** |
> | 08 | Expectations, Difficulty & World Pressure | Mostly settled |
> | 09 | Events, Crises & Event Memory | Mostly settled |
> | 10 | Scoring, Milestones & Run Rewards | Mostly settled |
> | 11 | Meta Progression | Mostly settled |
> | 12 | Specialization & Run Identity | Mostly settled |
> | 13 | Policies, Laws & Ongoing Management | Mostly settled |
> | 14 | Research, Knowledge & Technology | Mostly settled |
> | 15 | Trade, External Economy & Regional World | Mostly settled |
> | 16 | Ambitions, Difficulty & Run Setup | Mostly settled |
> | 17 | Starting Geography, Regions & Settlement Conditions | Mostly settled |
> | 18 | Religion, Social Institutions & Cultural Life | **Mostly settled — autonomy, tithes and specialization** |
> | 19 | Map Table, UI & Information Architecture | **Mostly settled — structural UI decisions accepted** |
> | 20 | Town Visualization & Modular Presentation | **Mostly settled — passive, representative visual system** |
> | 21 | Banking, Credit & Monetary Control | **Mostly settled — optional strategic finance and institutions** |
> | 22 | Warfare, Armies & Regional Politics | **Mostly settled — strategic warfare and tributaries** |
>
> **Important superseding revisions**
>
> - System 07: the former instant-loss rule and intermediate planning-interruption proposal are superseded. Political overthrow resolves once on month commitment, after other effects; probability is capped at 50%. See the accepted revision in Decision 007.
> - System 16 supersedes the older Systems 10–11 LP-conversion direction: **Score → Legacy Points is now linear or near-linear**, while escalating challenge and increasingly expensive Legacy talents provide the long-term progression curve.
> - Full permanent meta progression is provisionally aimed at roughly **30–50 runs**, subject to actual run length and playtesting.
> - **System 19 final clarification (supersedes all earlier Seal placements):** the Global Header stays fixed throughout Map Table navigation; the **Lord's Seal is visible and usable ONLY on Overview's main town/map view**, where it is always displayed. Never show the Seal on deep management views; return to Overview to commit the month.
> - System 19A–19E, and System 19 overall, are **Mostly Settled at the architectural level**. Precise dimensions, artwork, timing, keyboard mappings, forecast thresholds and numerical balance remain for prototype testing.
> - System 19E supersedes the earlier fixed-shell requirement. Attention and forecasts remain accessible in deep views, but their positioning is task-adaptive. The compact header remains current-state-only; only forecast/consequence displays emphasize changing predictions.
> - System 19E-4 supersedes earlier example steppers: numerical management uses **one slider with an exact number field**; unassignable capacity is a red section of the same slider track.
> - System 20A–20H supersede the former System 20 placeholder: the town on Overview is a **passive, non-interactive, regionally varied, representative-scale visualization**, showing the **entire town** plus immediate countryside. It grows with the simulation, displays natural changes only at month boundaries, has subtle ambient animation and no artificial highlights or cinematics. Its exact 2D/3D rendering technology remains open.
> - System 21A–21F supersede the former System 21 placeholder: **credit is optional**, loans and political contracts have enforceable consequences but are **always breakable**, routine repayments are automatic with manual prioritization during shortages, bank independence/control can vary, and financial institutions may **fail completely**. No full currency-issuance/inflation simulator is accepted.
> - System 18: independent tithes, Lord-funded religious construction, open/covert control, political service withdrawal and Religious Center-exclusive pilgrimage are settled at principle level.
> - System 22: strategic, non-tactical warfare; regional influence through tributaries, not additional managed towns. Main-town loss ends the run. System 23 is deferred until the game is nearly finished.
> - Resource shortages: household needs have default priority with a deliberate override; projects have separate persistent material priorities.


> Living design document. This file records accepted design decisions and important unresolved ideas.

## 1. Game Concept

A roguelite medieval settlement strategy/simulation game in which the player, acting as a Lord, grows and manages a town for as long and as successfully as possible.

The physical town develops automatically rather than through manual building placement. The player's role is to manage systems, allocate people and resources, make major governing decisions, respond to events, and survive escalating pressures.

Each run becomes progressively more difficult and is expected to end in eventual collapse. Performance during the run produces score, achievements, unlocks, and restrained meta-progression for future runs.

Random positive and negative conditions should make different runs play differently.

### Core design principles

- Strategic management rather than manual building placement.
- No real-time waiting requirement.
- The player should spend time making decisions rather than waiting for resources.
- Growth should create new advantages and new problems.
- Larger settlements should become increasingly difficult to govern.
- The town itself should visually communicate progression and deterioration.
- Roguelite progression should favor new possibilities and restrained bonuses rather than runaway permanent power.
- First-person presentation should add immersion without making routine management tedious.

## 2. Accepted Decisions

### Decision 001 — Time and Run Structure

**Status: Accepted**

Time advances in discrete **monthly turns**.

Each month consists of:
1. Current events, crises, and visitors are presented.
2. A planning phase.
3. The player performs routine management and may spend Action Points on major interventions.
4. The player advances the month.
5. The simulation resolves immediately.
6. Consequences are applied and the next month begins.

There is **no real-time waiting requirement**.

Months belong to seasons. Seasons apply environmental and systemic modifiers, but individual seasons are dynamically variable. Two winters should not necessarily behave identically.

Examples include temperature severity, rainfall or snowfall, agricultural productivity, heating demand, disease pressure, travel and trade conditions, and seasonal events.

Years provide the larger timescale for long-term escalation, progression, scoring, and major historical changes.

### Decision 002 — Player Role and Presentation Frame

**Status: Accepted**

The player is a **Lord** governing a growing medieval settlement. The title remains Lord throughout the run.

The game is experienced from inside the Lord's **ruling chamber**.

The player can freely move around the chamber in first person and interact with physical objects and NPCs representing game systems.

The central **map table** is the primary management interface and should contain the densest strategic gameplay.

Potential room interfaces include a treasury ledger or treasurer, council area, architect or planning desk, military advisor, scholar, messenger, windows or balcony, and petition area.

First-person movement must add atmosphere and context without becoming repetitive busywork. Routine management should remain quick to access.

The simulation and presentation layers should remain separable so the core game can first be prototyped using a conventional interface.

A run ultimately ends when the Lord **loses control of the settlement**. Severe unrest may culminate in revolt, the ruling seat being stormed, and the Lord being overthrown, killed, exiled, or otherwise removed from power.

### Decision 003 — Monthly Planning and Action Points

**Status: Accepted**

Each month normally begins with **1 Action Point (AP)**.

Action Points represent the Lord's limited ability to personally initiate significant interventions during that specific month.

Unused AP **does not carry over** between months.

Routine management normally does **not** consume AP and is performed primarily from the map table.

Major interventions normally consume AP and should generally be initiated through relevant interactable objects or NPCs around the ruling chamber.

AP is an extremely powerful resource. Permanent or reliable increases must be awarded very conservatively.

Possible sources of additional or reduced AP may eventually include temporary events, administrative buildings, employed administrative workers, resource-dependent bureaucracy, settlement-development decisions, rare run modifiers, and meta-progression.

Events and crises are presented **at the beginning of the planning phase**, before the player commits the month's decisions.

Normal event responses do not consume AP. Particularly powerful event responses may optionally or explicitly consume AP as a premium intervention.

Meta-progression may provide carefully limited AP benefits, preferably through infrequent bonuses such as additional AP in specific months or seasons before offering any general monthly increase.

## 3. Projects, Construction, and Development

Major projects do not complete instantly. Examples may include buildings, infrastructure, research, administrative reforms, military preparation, and expeditions.

Projects progress over multiple monthly turns.

### Direct worker allocation

Active projects are handled **individually**.

During planning, the player directly assigns available workers to each project. Worker allocation determines expected monthly progress.

Allocations may be freely changed before the month resolves.

Assigning **0 workers** effectively pauses a project.

Projects may have maximum effective workforce limits and/or diminishing returns so unlimited labor cannot make every project instantaneous.

### Worker specialization

Early workers may be relatively flexible.

Later, specialized worker types may become more efficient or may be required for certain work.

Possible examples include laborers, builders, carpenters, masons, engineers, scholars, clerks, and craftsmen.

Specialization should provide benefits while reducing flexibility and potentially creating vulnerability during crises.

### Project resource model

Accepted model: **hybrid progressive consumption** (exact initial payment and consumption formula remain open).

A project requires:
1. an initial resource commitment to begin;
2. additional resources consumed progressively as work is completed.

Before advancing the month, the player should be able to see total project cost, resources already committed, expected resource use this month, expected progress this month, and expected combined consumption of all active projects.

### Resource shortages and project priority

Worker allocation determines desired project progress.

A separate priority system determines which projects receive scarce materials when the settlement cannot supply all planned work.

**Accepted 2026-12-21:** Each project has a persistent High / Normal / Low material priority independent of worker assignment. Basic household needs take priority by default; the Lord can deliberately override that priority, accepting the resulting hardship and political consequences. Remaining materials are allocated according to project priority. Forecasts should expose predictable shortages and stalls before commitment. Exact allocation and tie-breaking rules remain for feature detailing.

## 4. Important Design Ideas — Not Yet Accepted

### Administrative institutions

A staffed administrative building may generate additional AP while consuming significant resources and workers.

### Resource depth and settlement specialization

The economy may begin with simple resources and later introduce specialized goods such as Food, Wood, Stone, Coin, Iron, Tools, Cloth, Paper, Medicine, Weapons, and Luxury goods.

Different resource chains may allow settlements to develop different economic identities between runs.

Meta-progression may unlock new economic possibilities rather than only numerical bonuses.

### Research as a project system

Research may use the same general project structure as construction: assign scholars, consume monthly resources, generate progress, and complete after sufficient work.

### Town visual state

The city should visually communicate more than population size. Possible visual dimensions include prosperity, neglect, crowding, unrest, fire, abandonment, and seasonal conditions.

## 5. Open Questions

**Historical checklist, reviewed 2026-12-21.** The base principles are mostly settled. Remaining entries below are feature-detail or balancing work, not blockers to sequencing development. The hybrid payment model, direct worker assignment, resource-priority policy, layered early resources, research project structure, monthly collapse rule and passive town visualization are now established; do not reopen those choices.

- Exact number and progression of Action Points beyond the base 1 AP/month.
- Exact AP meta-progression structure.
- Exact project resource-payment formula.
- Exact project workforce efficiency formula.
- Exact resource-priority allocation algorithm.
- Exact worker professions and specialization system.
- Complete resource list.
- Exact construction categories.
- Exact research system.
- Exact event system.
- Exact overthrow probability formula and ending presentation (the monthly timing, 50% cap and recoverability are settled).
- Exact ruling chamber layout.
- Exact town visual-stage system.


## 5. Decision 005 — Resources and Economy

**Status: Accepted at system level; exact balance and later resources remain open.**

The economy uses a **layered strategic resource model**. Early gameplay begins with a small core set:

- Food
- Wood
- Stone
- Coin

Additional resources may unlock later, such as Iron, Tools, Cloth, Paper, Medicine, Weapons, and Luxury Goods. Resources should only be added when they create meaningful strategic decisions. Production chains should generally remain short.

### Food
Food remains **one abstract resource** for now. Grain, meat, preserved food, luxury food, and similar categories are not separately tracked unless later design work gives a strong reason to split them.

### Economic abstraction
The player directly manages the settlement's strategically relevant stockpiles. A detailed private household economy is not simulated.

The presentation may imply that households and private producers conduct ordinary production and consumption in the background. The quantities visible to the player can therefore be understood as the **net stockpile available to the Lord and settlement administration after ordinary household activity**.

This preserves the feeling of a wider economy without making household commerce a management burden.

### Stockpiles and capacities
Physical goods are generally stored as quantities. Systems such as Housing, Administration, Medical capability, and Security should generally be represented as capacities or system values rather than generic resources.

### Map-table forecasting
A central UI principle is:

> **Show predicted outcomes before commitment.**

Before advancing the month, the map table should show expected production, consumption, project demand, upkeep, shortages, and other major predictable changes resulting from the current plan. Random events do not need to be forecast.

### Shortages
Shortages normally do not block the player from advancing the month. Instead they create consequences such as stalled projects, insufficient heating, reduced production, delayed repairs, declining health, unrest, or famine.

### Trade and specialization
Trade should allow towns to compensate for local weaknesses and support different economic identities. Imports should remain costly or vulnerable enough that local production still matters.

Starting conditions, geography, run modifiers, and development choices may encourage specializations such as farming, forestry, mining, metalworking, trade, or administration.

## 6. Decision 004 — Population and Workforce

**Status: Accepted at system level; exact numerical balance remains open.**

Population is represented through **aggregate population groups rather than individually simulated citizens**.

The player-facing demographic model uses three groups:

- Children
- Working-age adults
- Elderly

Working-age adults form the normal workforce. Children and elderly people are normally dependents, though later policies may allow a limited percentage of either group to work with reduced efficiency and meaningful drawbacks.

Population changes through:

- births;
- immigration;
- deaths;
- emigration.

Individual households and families are not simulated.

Social classes are intentionally postponed for a later system.

### Aging

The visible model remains limited to the three age groups, but the simulation should keep enough hidden age/cohort information to prevent unrealistic transitions.

A newborn child must not be able to become an adult immediately simply because an aggregate annual transition roll occurs.

Preferred approach:

- population is stored internally in age or birth cohorts;
- the UI still shows only the three broad groups;
- members must reach an eligible age/window before they can transition to the next visible group;
- transitions may then use annual probabilities, potentially with a forced maximum age to prevent implausible long-term outliers;
- natural mortality probabilities may differ by age group or hidden cohort.

Exact ages and transition percentages are unresolved.

### Workforce model

General and specialized workers remain part of the same overall labor pool.

**General workers** are flexible and should operate at normal efficiency in most ordinary jobs.

**Specialists** gain a substantial efficiency bonus in their trained profession but can still be reassigned to other ordinary work at reduced efficiency.

Provisional conceptual example only:

- General worker in ordinary work: 100%
- Matching specialist in specialty: approximately 200%
- Specialist outside specialty: approximately 50%

Exact percentages are not accepted balance values yet.

This allows specialists to remain useful during emergencies while making their proper employment highly valuable.

### Qualified professions

Some advanced systems may require at least one appropriately trained specialist to perform their core function effectively.

Examples may include:

- physicians;
- researchers/scholars;
- priests or clergy;
- engineers;
- other advanced professions added later.

The preferred model is not a universal hard lock. Instead, advanced workplaces may contain a **qualified core function plus assistive labor**.

Examples:

- an infirmary can employ general workers as attendants, but advanced medical treatment or epidemic control requires a physician;
- a research institution can employ assistants, but meaningful research output requires a scholar/researcher;
- a religious institution may accept general labor for maintenance while specialist clergy provide its unique social/religious effects.

This preserves the possibility of catastrophic specialist shortages without making every non-specialist completely useless.

Specialist training, retraining, and exact profession rules are unresolved.

### Child and elderly labor

Future policies may allow part of the child or elderly population to enter the workforce.

Such labor should generally be less efficient than normal adult labor and create tradeoffs such as:

- increased injury or mortality;
- reduced health;
- reduced education or future specialist potential for children;
- increased medical burden;
- legitimacy, unrest, or social consequences where appropriate.

Exact policies and penalties are unresolved.


## Decision 006 — Buildings and Infrastructure

**Status: Accepted.**

Settlement development is divided into **organic development, functional buildings, and infrastructure**.

### Organic development

Ordinary homes and minor buildings develop automatically rather than being individually placed or commissioned. Housing is represented as settlement capacity.

Organic housing construction uses real settlement resources and labor in the background. The population effectively builds ordinary housing for itself when conditions permit. The player does not manually order individual houses.

During monthly planning, the map table should forecast the expected effect of this organic development, for example:

- Household construction: -28 Wood
- Household construction labor: 14 worker-equivalents
- Expected Housing: +14

Organic housing development may depend on population pressure, available materials, available labor, prosperity, infrastructure, policies, and other settlement conditions.

The Lord can influence housing indirectly through major actions and policies such as opening new residential land, subsidizing construction, or allowing denser development.

### Functional buildings

Functional buildings are deliberately commissioned projects. Individual functional buildings are tracked separately, may employ workers directly, consume resources and upkeep, and provide specific production or systemic functions.

Completed buildings normally begin unstaffed. The player assigns workers through the map table.

Buildings have practical workforce limits. General and specialized workers contribute according to their effective productivity.

Buildings may have a small number of meaningful upgrades, but endless numerical levels are avoided. Some buildings may instead be constructed multiple times, while major institutions may be unique.

### Infrastructure

Infrastructure such as roads, sanitation, water systems, walls, drainage, and similar town-wide networks is represented through settlement-wide developmental stages rather than manually placed segments.

Infrastructure stages should preferably use thematic names rather than generic numerical levels.

Infrastructure has capacity relative to settlement size. Population growth can outpace existing infrastructure, creating increasing penalties and pressure.

### Maintenance and damage

Important buildings and infrastructure require ongoing maintenance. Maintenance is part of the predicted monthly economy and should not require repetitive manual repair commands under normal conditions.

If upkeep cannot be supplied, condition gradually deteriorates and system performance worsens. Events may damage specific buildings, infrastructure, or organic housing capacity.

### Visual town development

The visible town should reflect its functional development, infrastructure, prosperity, condition, and population rather than population alone. Two settlements with similar population may therefore look substantially different.

### Design rule

> **Organic growth represents what the population builds for itself. Functional buildings represent deliberate institutions. Infrastructure represents settlement-wide systems the Lord must keep ahead of population growth.**

## 7. Next Design System

### System 07 — Needs, Stability, and Pressure

Topics to resolve:
- Which town needs matter continuously?
- Which values are direct resources versus derived conditions?
- How do food security, housing pressure, health, sanitation, safety, and legitimacy interact?
- Should happiness and unrest be separate systems?
- How do neglected problems escalate rather than immediately cause collapse?
- Which pressures scale naturally with population and town age?
- How do multiple weak systems combine into crises and eventual death spirals?


## Decision 007 — Unrest, Legitimacy, and Collapse Pressure

**Status: Accepted at system level; exact formulas and advanced endgame crisis mechanics remain open.**

### Unrest

**Unrest is the primary value indicating how close the settlement is to political collapse.**

Unrest is not a resource and should not be directly improved by talents, meta-progression, or permanent bonuses. It must always be **derived from other systems and conditions**.

Potential contributors include:

- food insecurity;
- housing shortages;
- disease;
- poor sanitation;
- high taxation;
- crime;
- unemployment or underemployment;
- infrastructure failure;
- prolonged hardship;
- unpopular decisions;
- failed events;
- unmet expectations;
- losses of legitimacy;
- other systemic pressures.

Unrest has **lagging inertia**. Fixing the immediate cause of anger should not instantly erase accumulated political pressure.

A town at 98% Unrest may remain in severe danger even after a major problem is solved. Recovery should take time, and at sufficiently high levels it may be practically impossible to reverse collapse before the next major shock.

### Final collapse trigger — reopened after System 18

**Historical proposal, superseded by the accepted revision immediately below.**

The earlier prototype rule that **100% Unrest immediately ends the run on month resolution is no longer locked**.

Current direction to explore:

- very high or 100% Unrest may place the settlement into an **imminent overthrow** state rather than resolving Game Over instantly;
- the player may begin the next planning phase while the run is already in terminal danger;
- a breach, revolt, guard defection, or palace assault may interrupt the player while they are making decisions;
- music, visual effects, NPC behavior, and chamber events can communicate that collapse is unfolding;
- the exact threshold, probability, warning fairness, timing, and possibility of recovery remain unresolved.

The core rule still stands: **Unrest is the main measure of collapse risk, and Legitimacy remains a separate long-term political variable.**

This point belonged to Needs Revisit at the time.

### Final collapse trigger — accepted monthly political overthrow

**Status: Mostly settled at principle level.** Owner decisions of October 2026 replace the automatic loss at 100% Unrest and the proposed unresolved mid-planning interruption.

- Unrest and Legitimacy remain separate, independently varying political conditions. Suppression can reduce visible Unrest without solving its causes; the pressure may undermine Legitimacy.
- At the Lord's Seal, commit the plan and resolve the month, then calculate political-overthrow probability from the resulting conditions. Perform **one** political overthrow roll, capped at **50% per month**, even at extreme conditions.
- The intended steep, nonlinear curve has illustrative balancing anchors: roughly 0.5% at 80% Unrest / 20% Legitimacy, roughly 30% at 99% Unrest / 0% Legitimacy, and at most 50% at 100% Unrest / 0% Legitimacy. These are targets, not a settled equation; neither measure is the inverse of the other.
- Numerical risk is accessible in detailed Governance/forecast information; the global header need not show it permanently. Predicted risk updates with the plan. Unforeseen consequences may change the resolved risk.
- Survival always permits another month and potential recovery. A roll resulting in overthrow schedules the scripted chamber ending for the next sequence; no unresolved roll or surprise defeat while the player is still planning. Save resolved outcomes and random state under the existing autosave rules.
- Popular revolt, military coup and institutional overthrow are possible political causes, not separate mandatory meters. Loss of the main town through military conquest is a distinct, definitive defeat (System 22); it is not subject to the 50% cap.

Exact risk calculation, cause selection and presentation assets remain later feature-detail work. A first provisional risk calculation is accepted for the P7 slice; see [the P7 revision](#accepted-revision--unrest-legitimacy-and-monthly-overthrow-p7).

### Legitimacy

**Legitimacy** is a separate long-term political value representing how willing the population is to accept the Lord's rule.

Unrest describes immediate anger and pressure.

Legitimacy describes the regime's accumulated political credibility.

The two values interact.

A highly legitimate Lord may withstand substantial hardship before unrest becomes revolutionary, while a Lord with weak legitimacy may face severe political danger from comparatively smaller crises.

Legitimacy may be affected by:

- past decisions;
- successful crisis management;
- broken promises;
- coercive measures;
- fair or unfair policies;
- prosperity;
- major achievements;
- event outcomes.

Exact formulas are unresolved.

### Political state

A separate numeric Stability resource is not used.

Instead, **Political State / Stability** is a derived descriptive state based primarily on Unrest, Legitimacy, and potentially other political conditions.

Examples:

- Stable
- Strained
- Unstable
- Volatile
- Near Collapse

### Cascading failure

Settlement problems should interact and create cascading failures rather than operate as isolated penalties.

Example chain:

Housing shortage
→ overcrowding
→ sanitation strain
→ disease
→ worker loss
→ lower production
→ food shortage
→ unrest
→ emigration
→ lower tax income
→ maintenance failure
→ infrastructure deterioration
→ further unrest

Collapse should often emerge from these interconnected systems.

### Growth and expectations

Population growth alone must not be the only source of pressure.

A player should not be encouraged to keep population artificially low while endlessly improving infrastructure in order to create a permanently stable town.

As the settlement becomes more advanced, **expectations and systemic requirements should rise as well**.

Potential drivers include:

- population;
- settlement age;
- prosperity;
- technological development;
- infrastructure level;
- unlocked institutions;
- social complexity;
- previous standards of living;
- historical milestones;
- run-specific difficulty modifiers.

A primitive village may tolerate conditions that an established town will no longer accept.

This means advancement itself creates new obligations.

### Difficulty escalation

The game requires an additional long-term escalation system beyond normal population pressure.

Its purpose is to ensure that even an exceptionally well-managed town faces increasingly difficult conditions and cannot survive forever by simply remaining small or overdeveloped.

This escalation should preferably operate through believable systems rather than arbitrary hidden penalties.

Possible mechanisms to explore later include:

- rising citizen expectations;
- increasingly severe weather variation;
- disease evolution;
- regional scarcity;
- trade disruption;
- administrative complexity;
- political faction pressure;
- aging infrastructure;
- reduced tolerance for poor conditions;
- increasingly difficult event pools;
- run-wide pressure that rises with time and development.

The exact model will be designed separately.

### War

War and external military defeat are preserved as a future expansion idea.

A lost war could eventually end a run through occupation, destruction of the settlement, or execution of the Lord.

Military systems are **not part of the initial core design** and may be better suited to a later major expansion or DLC-style system.


## Next Design System

### System 08 — Difficulty Escalation and Expectations

Topics to resolve:

- What guarantees that every run eventually becomes unsustainable?
- How much difficulty should come from time versus population versus development?
- How should citizen expectations rise?
- Should there be a visible global pressure level?
- How should event severity evolve?
- Can a highly developed but low-population settlement still face increasing pressure?
- How predictable should future difficulty be?
- Which escalation mechanics feel systemic rather than arbitrary?


## Decision 008 — Difficulty Escalation and Expectations

**Status: Accepted at system level; exact formulas and tier thresholds remain open.**

Every run contains three major sources of escalating difficulty:

1. **Time Pressure**
2. **Scale Pressure**
3. **Expectation Pressure**

These systems work together to ensure that no settlement can remain permanently safe simply by keeping population low or overbuilding infrastructure.

### Time Pressure

An irreversible world-pressure system increases as the settlement ages.

World Pressure does not directly add Unrest or universally reduce production. Instead, it changes what the world can throw at the player by increasing event severity, event complexity, overlapping crises, persistent regional problems, environmental volatility, trade disruption, disease pressure, and other external threats.

Broad future danger should be forecastable even though exact events remain uncertain.

### Scale Pressure

Population creates direct systemic demand.

Peak population may also influence certain long-term pressures so that a settlement that once supported a large population does not instantly become equivalent to a historically tiny village after population loss.

### Expectation Pressure

Citizen expectations rise with settlement development, prosperity, historical standards, population scale, and time.

Expectations are partly historical and should not immediately fall when the settlement loses infrastructure or prosperity.

Importantly, expectations may also run **slightly ahead of actual development**.

A growing town may begin expecting the effects of infrastructure before that infrastructure already exists. For example, water-access expectations may increase before an aqueduct is built, creating a proactive incentive to construct it rather than merely reacting after a hard requirement is exceeded.

This makes infrastructure useful for staying ahead of rising standards rather than merely crossing off requirements.

### Dynamic Challenge Tiers

The game uses descriptive **Challenge Tiers** to communicate overall run danger.

Example conceptual tiers:

- Frontier
- Established
- Strained
- Crisis Age
- Terminal

These names are provisional.

Challenge Tiers must be **dynamic rather than permanent fixed end stages**. The game is intended to support stronger future runs through meta-progression, so later runs should not spend most of their duration stuck in the same final tier.

Tier thresholds may shift with meta-progression, difficulty, run modifiers, or future progression systems. New higher tiers may eventually become reachable, and event pools may continue scaling beyond the prototype's original endgame.

### Tiered and Compound Events

Events are drawn from tiered pools.

Higher tiers unlock more dangerous events and combinations while lower-tier events may remain possible.

Late-game difficulty should increasingly come from multiple simultaneous pressures competing for limited labor, resources, specialists, and Action Points.

Persistent crises may last multiple months so late-game difficulty does not require constant popup spam.

### Meta-progression and World Pressure

Meta-progression should not simply reduce World Pressure by a permanent percentage.

However, **discrete delays to escalation are acceptable and potentially desirable**.

Examples:

- World Pressure begins increasing one season later.
- A tier threshold is delayed by one season.
- The first annual World Pressure increase occurs one year later.
- A specific escalation milestone is postponed.

This differs from a permanent multiplier such as `World Pressure growth -20%`.

A fixed delay gives the player more development time while preserving the long-term shape and inevitability of escalation. Such bonuses must still be balanced carefully because extra safe time compounds into significant economic advantage.

Meta-progression may also improve the player's ability to cope with pressure through stronger systems, new buildings, specialists, starting options, or rare AP improvements.

### Anti-stagnation principle

The player should not be able to survive indefinitely by freezing population growth, remaining deliberately primitive, overbuilding infrastructure, or lowering development to reset expectations.

### Design rule

> **Unrest measures collapse risk. World Pressure and Expectations create the conditions that make collapse increasingly likely.**

These systems remain conceptually separate.


## Next Design System

### System 09 — Events and Persistent Crises

Topics to resolve:

- How are monthly events selected?
- How many events can occur at once?
- Which events are one-off decisions versus multi-month conditions?
- How do event tiers interact with World Pressure and Challenge Tier?
- How are event choices presented through NPC visitors?
- Which event responses cost resources, legitimacy, workers, or Action Points?
- How much randomness should be visible in advance?
- How should compound crises form without feeling unfair?


## Decision 009 — Events and Persistent Crises

**Status: Accepted at system level; exact event tables, probabilities, and outcome-randomness rules remain open.**

Events are a core source of unpredictability, narrative, and pressure. They should emerge from the state of the settlement and the current Challenge Tier rather than behave as isolated random popups.

### Event timing

Events are generated and presented **at the beginning of the monthly planning phase**.

This allows the player to understand the month's immediate problems before allocating workers, changing policies, assigning resources, or spending Action Points.

Events should generally not appear after the player has already committed the month unless they are explicitly designed as consequences of the resolved simulation.

### Event presentation

Events should normally be represented diegetically through the ruling chamber.

Possible presentation methods include:

- messengers arriving near the chamber entrance;
- peasants or townspeople requesting aid;
- merchants;
- priests;
- guards;
- physicians;
- craftsmen;
- advisors;
- representatives of groups or institutions.

The event interface may appear when the player interacts with the arriving NPC.

The physical NPC is presentation. The underlying event system must remain independent of first-person movement so events can be tested and prototyped through conventional UI.

### Event categories

Events should be divided into several broad types.

#### Immediate events

Resolved through a decision during the current planning phase.

Examples:

- merchant dispute;
- minor fire;
- theft;
- local petition;
- injured workers;
- unexpected visitors.

These usually resolve immediately after the player chooses an option.

#### Persistent crises

Conditions that remain active for multiple months.

Examples:

- epidemic;
- drought;
- regional grain shortage;
- trade-route disruption;
- prolonged severe winter;
- crime wave;
- infrastructure failure.

Persistent crises modify the simulation each month until they expire, are resolved, or worsen.

#### Escalating crises

Persistent conditions that may develop through stages.

Example:

Local sickness
→ spreading outbreak
→ epidemic
→ severe epidemic

Player decisions and settlement preparation can influence whether the crisis improves or escalates.

#### Opportunity events

Not every event should be negative.

Examples:

- talented specialist arrives;
- merchant caravan offers favorable trade;
- unusually good harvest;
- refugee group offers valuable skills;
- temporary political support;
- discovery of useful resources.

Positive events should still create decisions rather than function only as free rewards.

### Event choices and costs

Normal event choices should not automatically consume Action Points.

Possible costs may include:

- Coin;
- resources;
- workers;
- specialists;
- Legitimacy;
- temporary production;
- long-term consequences;
- accepting risk;
- changing policy;
- refusing assistance.

Particularly powerful responses may spend Action Points as a premium option.

Events may also temporarily increase or reduce Action Point availability.

### Event generation

Events should be influenced by current settlement state.

Examples:

- poor sanitation increases disease-event weight;
- wood-heavy construction increases fire-related vulnerability;
- weak food reserves increase famine-related event severity;
- high trade dependence increases exposure to trade disruption;
- low Legitimacy increases political-event danger;
- poor infrastructure increases failure-event probability.

This makes events feel like consequences of the player's settlement rather than completely arbitrary punishment.

Purely external events may still occur, especially at higher World Pressure.

### Tiered event pools

Challenge Tier influences event availability and severity.

Higher tiers may:

- unlock more severe events;
- unlock longer persistent crises;
- increase the probability of escalation;
- allow multiple related crises to overlap;
- unlock compound events.

Lower-tier events may remain possible at high tiers.

Challenge Tier should shift with meta-progression according to Decision 008.

### Event frequency

The game should avoid overwhelming the player with too many separate event popups.

A useful target is for notable events to remain meaningful rather than becoming routine clutter.

Higher difficulty should increasingly come from:

- persistent conditions;
- overlapping pressures;
- escalating consequences;

rather than simply increasing the number of NPCs arriving every month.

Exact event frequency is unresolved.

### Compound crises

Late-game danger should increasingly come from interactions between active systems.

Examples:

Severe winter
+ regional grain shortage
+ damaged granary
→ famine risk

Epidemic
+ physician shortage
+ overcrowding
→ catastrophic mortality

Trade disruption
+ paper shortage
+ administrative bureaucracy
→ loss of governing capacity

Compound crises should normally arise from combinations of individually understandable conditions rather than opaque scripted punishment.

### Forecasting and fairness

The game should give the player enough information to prepare for broad categories of risk without revealing exact future events.

Possible forecasts include:

- severe winter expected;
- disease pressure high;
- trade instability rising;
- drought risk elevated.

Some events may have visible warning stages.

Examples:

Minor sickness
→ outbreak risk

Low rainfall
→ drought risk

Public complaints
→ protest risk

This creates strategic preparation while preserving uncertainty.

### Persistent crisis interaction

Persistent crises should appear as active conditions on the map-table interface.

For each active crisis, the player should be able to see:

- current effect;
- estimated or possible duration;
- escalation risk where appropriate;
- known mitigation methods;
- relevant assigned resources or workers.

Not every duration must be exactly predictable.

### Failure and recovery

Events should not normally create unavoidable instant defeat from a healthy settlement.

Severe events may be devastating, especially at high Challenge Tiers, but the player should usually be able to identify why the settlement was vulnerable.

At very high World Pressure, compound crises may become effectively impossible to manage, fulfilling the eventual-collapse goal.

### Event memory

Major event outcomes may leave lasting consequences.

Examples:

- surviving an epidemic changes Legitimacy;
- seizing merchant goods affects future trade;
- refusing refugees affects future population or political events;
- rebuilding after a major fire may unlock or create modifiers.

This allows individual runs to develop their own history.

Exact memory duration and event-chain systems are unresolved.

### Meta-progression and events

Meta-progression may influence events by:

- delaying specific Challenge Tier milestones;
- unlocking new positive or neutral events;
- providing new response options;
- unlocking institutions that mitigate event categories;
- improving preparation tools.

Meta-progression should generally not make broad event categories permanently harmless.



## Next Design System

### System 10 — Population Goals, Scoring, and Run Objectives

Topics to resolve:

- What is the player's explicit objective during a run?
- Are population milestones the main goals or one of several goal types?
- How are milestone rewards delivered during the run?
- How is final score calculated?
- Should survival time, peak population, prosperity, crisis survival, and difficulty all contribute?
- Which achievements grant immediate run rewards versus meta-progression rewards?
- How do objectives encourage growth without rewarding reckless population rushing?
- Should runs contain optional secondary goals?


### Event frequency and pacing

The default pacing target is approximately **one notable new event per season on average**.

This is not a fixed schedule. Event frequency may change due to Challenge Tier, World Pressure, settlement vulnerabilities, active crises, run modifiers, and specific event chains.

Difficulty should not primarily increase by spawning more and more separate events. Persistent crises, escalating conditions, and compound systemic pressure should carry much of the late-game difficulty.

### Event-driven death spirals

Because event weights respond to settlement conditions, the event system must be carefully balanced to avoid unfair positive feedback loops.

A weakened settlement may legitimately become more vulnerable to related events, but poor conditions should not automatically cause repeated punishment with no realistic chance to recover.

Useful safeguards may include diminishing repeated-event weighting, temporary cooldowns, active-crisis awareness, event-pressure budgeting, limits on redundant crisis categories, and warning states before severe escalation where appropriate.

The objective is to create understandable cascading failure, not arbitrary event spam.

### Event Pressure Budget

An invisible **Event Pressure Budget** is the preferred balancing model.

Challenge Tier, World Pressure, current settlement state, active crises, and other modifiers determine how much event pressure is available.

The event system then spends that pressure on suitable events or crisis escalation.

A high-pressure period may therefore produce one severe crisis, several smaller related problems, escalation of an existing crisis, or a compound event.

### Messenger and interaction rules

A new event may be introduced by a relevant NPC arriving near the ruling-chamber entrance.

The messenger is generally **one-off**.

If the event becomes persistent, its ongoing management moves primarily to the map table, relevant AP-spending stations, and relevant advisors or specialists.

The messenger may return when the event escalates, a major new decision becomes available, the crisis changes state, or the event concludes in a significant way.

Not every event response must be completed inside the initial dialogue. Most events should connect back into normal management systems.

### Action Points as premium event responses

Within events, Action Points act as a **premium intervention resource**.

Ordinary responses generally use normal resources, policies, workers, risk acceptance, or Legitimacy.

Spending AP may often solve the problem outright, prevent escalation, unlock the strongest outcome, greatly reduce losses, or create a special long-term benefit.

AP should not be mandatory for every serious event, but it should frequently represent the Lord personally devoting exceptional governing attention to the problem.

### Information transparency

Known consequences should normally be shown numerically.

The interface may later simplify or summarize values if excessive detail harms readability, but the simulation should retain explicit underlying numbers.

Uncertain outcomes should be clearly identified as uncertain.

### Event outcome randomness

The current preferred direction is **mostly deterministic event resolution**.

When the player chooses an option, the outcome should usually follow predictably from the chosen response, resources committed, workers or specialists assigned, relevant town conditions, and current modifiers.

Randomness should primarily determine which events occur, when they occur, external conditions, and crisis severity or starting state.

Some individual events may still use probabilistic outcomes where uncertainty is itself thematically or strategically valuable.

The exact boundary between deterministic and probabilistic event resolution remains open for later refinement.



## Decision 010 — Run Objectives, Milestones, Scoring, and Meta Rewards

**Status: Accepted at system level; exact formulas, reward values, and milestone thresholds remain open.**

### Primary run objective

The central objective of a run is:

> **Build and sustain the greatest settlement possible under increasingly difficult conditions before inevitable collapse.**

Population milestones remain the clearest headline objectives during a run, but the final measure of success is broader than population alone. Pure survival time is not the primary objective and should not be heavily rewarded by itself.

### Population milestones

Population milestones provide **immediate run-specific rewards**.

These rewards may steer the settlement toward different strategies or specializations later in the same run.

Possible reward categories include temporary production bonuses, new policies, specialist access, infrastructure acceleration, Legitimacy gains, special project options, economic specialization choices, and run-specific modifiers.

Population milestones may also permanently unlock new gameplay systems, buildings, statistics and records features, map-table functionality, event-interface conveniences, progression screens, credits or presentation features, and later Challenge Tier content.

Some interface or meta features may intentionally be hidden behind early milestones so the game itself unfolds as the player progresses.

### Monthly score accumulation

Score is primarily accumulated **every month**.

The guiding principle is:

> **How much civilization did you sustain, under how much pressure, and for how long?**

Monthly score should therefore depend on settlement scale and development, multiplied by externally imposed difficulty.

Conceptually:

- larger and more developed settlements produce more score;
- surviving in harder Challenge Tiers produces more score;
- sustaining a difficult settlement for multiple months produces more score than briefly touching a high milestone and immediately collapsing.

Exact formulas remain open.

### Anti-exploit scoring rule

The scoring system must not reward the player for intentionally creating bad internal conditions.

Self-inflicted problems such as food shortages, high Unrest, disease caused by neglect, housing collapse, or deliberately broken infrastructure must not directly increase the difficulty multiplier.

Difficulty-related score should be based primarily on **external or progression-based pressure**, such as Challenge Tier, World Pressure, active event severity, run modifiers, milestone difficulty, and other non-player-created challenge factors.

Good management should allow the player to earn more score by surviving difficult circumstances, not by manufacturing misery.

### Crisis scoring

Events and crises may grant score according to difficulty when successfully survived or resolved.

Crisis score should scale with event tier, severity, duration, escalation stage, and compound conditions where appropriate.

Event memory should help prevent farming identical easy crises.

Repeated versions of the same event may give reduced score, evolve into more severe forms, create greater Unrest or political consequences, reference earlier outcomes, or become part of longer story arcs.

### Ambitions

Optional run-specific goals are called **Ambitions**.

Ambitions encourage different strategic approaches and may include economic, demographic, infrastructure, specialist, or survival-related goals.

Ambitions should generally reward **Legacy Points** and may contribute to achievements or larger unlocks.

Completing all Ambitions in a set, category, or run may grant achievements, special unlocks, new content, cosmetic rewards, or larger meta-progression milestones.

### Score versus Legacy Points

**Score** measures the success of the current run.

**Legacy Points** are the most abundant repeatable meta-progression currency.

Legacy Points may be earned primarily from final score, Ambitions, selected thresholds, and significant accomplishments.

The exact conversion from score to Legacy Points is unresolved and should be tuned to discourage trivial farming.


### Legacy Point score conversion — revised by System 16

The earlier diminishing-conversion proposal is superseded.

Current direction: final Score converts to Legacy Points **linearly or near-linearly**.

The long-term progression sink should come primarily from:

- increasingly expensive Legacy talent ranks and keystones;
- increasing challenge needed to produce higher scores efficiently;
- difficulty multipliers;
- Ambition rewards and Challenge Bonuses;
- achievement and milestone gates.

Higher difficulty and deeper dynamic Challenge Tiers may both increase score/reward efficiency. Exact formulas remain open.

### Legacy talent progression

Legacy Points purchase relatively small, permanent cross-run bonuses.

Examples may include:

- +1% Wood production;
- +1% Food production;
- small construction efficiency bonuses;
- specialist training improvements;
- +1 AP in a specific month, such as March;
- delayed Challenge Tier or World Pressure milestones;
- other carefully bounded bonuses.

The cost of repeated or stronger talents should rise sharply, potentially close to exponentially, so progressively deeper optimization requires substantially more successful runs.

Extremely powerful bonuses such as additional Action Points require much stricter pricing than ordinary percentage improvements.

### Major unlocks

Large gameplay features should generally **not** be purchased simply by accumulating enough Legacy Points.

Instead, first-time milestones, achievements, records, Challenge Tier breakthroughs, and other meaningful accomplishments unlock major content.

This creates two distinct forms of meta progression:

1. **Legacy Points** provide frequent, granular permanent improvement.
2. **Achievements and first-time accomplishments** unlock broader gameplay possibilities.

### Personal records and statistics

The game should maintain a persistent statistics and records page.

Potential records include highest peak population, highest final score, highest Challenge Tier reached, longest successful maintenance of a major population threshold, largest monthly production values, most severe crisis survived, Ambitions completed, total runs, total population governed, and other notable run statistics.

### Survival as a goal

"Survive as long as possible" is not the primary normal-run objective.

Early in the player's experience, simple survival may naturally feel like the immediate goal.

Later, Ambitions, specialization, score optimization, milestone hunting, and Challenge Tier progression provide more specific objectives.

Only in the extreme endgame, once most other progression is exhausted, may maximum survival time become a meaningful ultimate challenge.



## Next Design System

### System 11 — Meta Progression Structure

Topics to resolve:

- How is the Legacy talent tree organized?
- Are talents linear, branching, seasonal, or category-based?
- How steeply should talent costs scale?
- Which bonuses are safe as repeatable percentage upgrades?
- Which bonuses must be capped?
- How are month-specific AP talents structured?
- How are milestone-delay upgrades represented?
- Which progression is purchased with Legacy Points versus unlocked through achievements?
- Should players be able to respec Legacy talents?
- How much permanent power should a fully progressed player have compared with a new player?



## System 11 — Meta Progression Structure

**Status: Accepted. See Decision 011 below for the authoritative structure.**

Topics to resolve:

- overall structure of the Legacy talent system;
- categories of permanent bonuses;
- caps and diminishing returns;
- month-specific Action Point talents;
- Challenge Tier and World Pressure delay talents;
- specialization-related meta unlocks;
- achievement-gated content;
- whether talents are freely selectable or branch-gated;
- respec rules;
- expected power difference between a new profile and a heavily progressed profile.


## Decision 011 — Meta Progression Structure

**Status: Accepted at system level; exact talent list, costs, caps, and pacing remain open.**

### Overall structure
Legacy progression uses an **open constellation with investment gates** rather than a rigid linear skill tree.

Talents are grouped into broad thematic domains, provisionally:
- Production
- Development
- Population
- Administration
- Preparedness
- Experience / Challenge

Within each domain, basic talents are relatively freely selectable. Deeper talents unlock after sufficient Legacy Point investment in that domain. Powerful nodes may additionally require achievements, milestones, or prior experience with the relevant system.

### Investment gates
Progression depth is controlled mainly through total investment thresholds rather than strict prerequisite chains.

### Cross-domain talents
A limited number of talents may sit between two domains and require investment in both. These should remain relatively rare and visually clear.

### Talent density and compaction
Most permanent bonuses should use **ranked talents** rather than separate nodes for every small increase. As new talents are designed, overlapping or overly narrow nodes should be merged where possible.

### Talent classes
Talents use three broad classes:

1. **Ranked incremental talents** — small repeatable bonuses with hard caps and rising costs.
2. **Single-rank utility talents** — one-time permanent conveniences or narrow systemic benefits.
3. **Keystone talents** — expensive, powerful, often achievement-gated upgrades such as month-specific AP bonuses or delayed escalation milestones.

### Permanent commitment
Normal positive Legacy Talents are **permanent once purchased**.

They cannot be refunded or respecced during ordinary play. A full hard reset may eventually exist as a separate save-level action, but ordinary progression is intentionally committed.

### Variant or tradeoff talents
Future talents that deliberately provide both advantages and disadvantages may be freely changed between runs because their purpose is to alter playstyle rather than provide unconditional power.

Likewise, if a future mutually-exclusive specialization system needs refundable positive choices, only those specific talents may be changed before the next run begins.

These are exceptions; the default rule is permanent commitment.

### No Legacy loadout system
There is currently **no talent activation capacity or loadout limit**.

Purchased permanent talents remain active in every future run.

The player is expected to eventually purchase every ordinary Legacy Talent and unlock every major feature.

### Completion pacing
Talent quantity, rank caps, rising costs, difficulty multipliers, Ambition rewards, achievement gates, and later unlock layers should be tuned so that full completion represents a substantial long-term goal.

The intended casual-player time to 100% progression remains open.

### Action Point progression
Month-specific AP bonuses remain expensive Administration keystones.

Each calendar month may initially have one permanent AP talent, such as `+1 AP every March`.

A second tier of month-specific AP bonuses may exist only in much deeper progression if balance permits.

A general permanent `+1 AP every month` should not be an early or ordinary talent.

### Difficulty-delay progression
Meta progression may delay **specific** World Pressure or Challenge Tier milestones rather than applying generic percentage reductions.

Many such talents should require the player to first encounter, reach, or survive the relevant threat.

### Legacy Point economy — revised by System 16
Final Score converts into Legacy Points **linearly or near-linearly**.

Difficulty settings, Challenge Bonuses, and Ambitions may increase reward efficiency. Increasingly expensive permanent talents provide the main long-term sink.

### Major unlocks remain separate
Legacy Points buy incremental permanent power.

Major gameplay systems and broader content are unlocked primarily through first-time milestones, achievements, records, Challenge Tier breakthroughs, Ambitions, and other meaningful accomplishments.

### Meta-progression design principle
> **Legacy progression is permanent accumulation, not a pre-run build system.**

The player gradually becomes stronger across every run until the full progression system is eventually completed.
# Later Design Systems

## Decision 012 — Specialization & Run Identity

**Status: Mostly settled; exact thresholds, content, hybrid options, and visual implementation remain open.**

Specialization should emerge from how the settlement is actually developed rather than being chosen as a rigid class at run start.

Inputs may include:

- workforce allocation;
- functional buildings and infrastructure;
- economic production;
- geography and resource potential;
- milestone choices;
- Ambitions;
- research;
- event history;
- long-term policy and investment.

### Primary Specialization

The first specialization affinity to cross a major recognition threshold becomes the settlement's **Primary Specialization** for that run.

Before the threshold locks, the game must clearly warn the player that a specialization is close to becoming Primary so accidental lock-in is avoidable.

The Primary Specialization may reach several tiers within the same run and can drive:

- achievements;
- run records;
- milestone weighting;
- unique content;
- meta-progression qualification;
- special institutions;
- visual identity.

### Secondary affinities

Other affinities continue to exist after the Primary Specialization locks.

They may influence:

- events;
- milestone rewards;
- hybrid opportunities;
- statistics;
- town visuals;
- available projects or research.

Hybrid development should produce interesting hybrid rewards/options **without endlessly multiplying official specialization classes**.

### Milestones and identity

Use two conceptual levels:

- many **minor milestones** providing tactical run rewards;
- a smaller number of **major milestones** capable of strongly defining settlement identity.

Limited rerolls may exist, primarily for minor milestone choices, and Legacy progression may expand reroll access.

### Downsides

Specialization should generally create disadvantages through **opportunity cost and natural vulnerability**, not mandatory paired penalties.

A mining settlement, for example, may become dependent on imported Food because labor and infrastructure are concentrated elsewhere rather than because the specialization button directly applies `Food -20%`.

### Initial Primary Specializations

Initial planned identities:

- Agricultural
- Trading-Crafting
- Mining
- Scholar-University
- Religious Centre

Religion remains present in ordinary settlements even when Religious Centre is not the Primary Specialization.

### Visual implication

A finite library of fully static town images is no longer suitable as the long-term presentation solution. Specialization, prosperity, infrastructure, season, damage, and population combinations require a modular/composable town visualization system.

---

## Decision 013 — Policies, Laws & Ongoing Management

**Status: Mostly settled; exact stances, formulas, reform catalogue, and timings remain open.**

### Routine policies

Routine policies are free management actions.

Most should be adjustable on a **seasonal cadence** rather than inviting monthly micromanagement.

Use readable **discrete stances**, not precision sliders.

Core policy families include:

- taxation;
- food and rationing;
- immigration;
- labor;
- public order;
- welfare / charity;
- religion.

### Policy history and transition shock

Consequences depend on both:

1. the current policy stance;
2. how quickly the settlement was moved toward that stance.

Rapid changes create additional transition shock, political pressure, and Unrest-generating conditions.

Example principle:

> Moving taxation from minimum to maximum in one year should be more destabilizing than reaching the same tax burden gradually over three years, even though the eventual high-tax stance is still burdensome.

Historical expectations matter.

Removing benefits, privileges, food support, low taxes, welfare, or other standards people have become accustomed to should hurt more than never providing them in the first place.

### Laws and reforms

Major laws/reforms normally require **AP** and may also require projects, institutions, resources, research, or specialists.

They should unlock gradually to prevent feature overload.

New reform categories may be unlocked through:

- meta progression;
- milestones;
- institutions;
- specialization;
- research.

### Emergency decrees

Emergency decrees use AP as premium governing authority for strong immediate responses.

They should solve or strongly mitigate problems while creating political, economic, institutional, or future consequences.

Policies should change the **underlying causes of Unrest**, not act as direct `Unrest +/-` controls.

---

## Decision 014 — Research, Knowledge & Technology

**Status: Mostly settled; exact catalogue, prerequisites, costs, institutions, and pacing remain open.**

Research uses selectable **multi-month projects**, not a giant static technology tree.

### Research Capacity

Scholars and research institutions generate monthly **Research Capacity**.

Unused capacity is not stored forever as abstract Research Points.

Research therefore competes for current scholars, institutions, Coin, and later resources such as Paper.

### Research Catalogue

Available discoveries appear in a contextual catalogue grouped into broad knowledge domains.

Research opportunities can be revealed by:

- settlement development;
- buildings;
- specialization;
- geography;
- events and crises;
- previous discoveries;
- institutions;
- specialist availability.

Once prerequisites are met, ordinary strategic research should generally be predictable rather than heavily RNG-gated.

### What research should do

Research primarily unlocks:

- capabilities;
- institutions;
- policies and laws;
- specialist functions;
- crisis responses;
- production chains;
- infrastructure solutions;
- strategic options.

Pure `+X%` technologies are secondary.

Basic survival mechanics should not require the player to re-research tedious foundational knowledge every run.

### Scholar-University identity

Ordinary settlements begin with limited research parallelism.

A Scholar-University settlement gains:

- greater breadth;
- deeper academic options;
- more parallel research;
- unique research institutions;
- rare discoveries and academic events.

Its identity should not reduce to a flat research-speed multiplier.

### Meta progression

Legacy progression normally unlocks **future research possibilities** rather than automatically completing discoveries every run.

Deep late-game Legacy upgrades may eventually allow selected foundational knowledge to begin already researched.

A normal settlement should not realistically complete the entire research catalogue in one run.

---

## Decision 015 — Trade, External Economy & Regional World

**Status: Mostly settled; exact price model, capacities, contracts, investment costs, and forecast precision remain open.**

The outside economy is represented initially by an abstract **Regional Market**, not fully simulated neighboring settlements.

### Routine trade

The player can establish standing import/export orders.

Routine trade is constrained by:

- finite Trade Capacity;
- market availability;
- transport access;
- geography;
- roads;
- markets;
- warehouses;
- merchant institutions.

Import dependence is intentionally viable, allowing highly specialized settlements, but creates natural vulnerability to:

- shortages;
- route disruption;
- price spikes;
- regional crises;
- political events.

### Information uncertainty

Market prices and availability may contain hidden uncertainty.

Forecasting improves through:

- Legacy progression;
- specialists;
- research;
- institutions;
- commercial infrastructure.

### Trade Contracts

Trade Contracts provide longer-term strategic commitments beyond routine standing orders.

Exact contract mechanics remain open.

### Trading-Crafting specialization

This specialization can deepen:

- contract access;
- market reach;
- finished-goods production;
- finance;
- rare commercial opportunities;
- Trade Capacity.

A nearly pure Trade City should be viable as an extreme specialization, but require exceptional geography and substantial investment in connections, prosperity, sellers, and buyers.

### Regional investment

The Lord may invest in abstract regional connections and infrastructure to improve:

- market depth;
- Trade Capacity;
- reliability;
- route resilience.

A detailed regional map is not initially required.

Banking and finance overlap this system but are reserved for a dedicated later design system.

---

## Decision 016 — Ambitions, Difficulty & Run Setup

**Status: Mostly settled; exact multipliers, Ambition tiers, slot unlocks, and progression pacing remain open.**

### Run setup order

Current preferred order:

1. Difficulty is selected from unlocked options.
2. A Region is randomly generated and revealed.
3. The player sees the Region's archetype, traits, resource potentials, and challenge information.
4. The player chooses Ambitions from the unlocked roster and selects available Ambition tiers.
5. The run begins.

Run setup should provide direction without becoming a full pre-run character/build configuration system.

### Difficulty and Challenge Tier

**Run Difficulty** and the in-run **dynamic Challenge Tier** are separate and may both increase score/reward efficiency.

This double reward is intentional:

- Difficulty rewards voluntarily choosing harsher rules.
- Challenge Tier rewards surviving far enough for the world to become harsher during the run.

### Ambitions

Ambitions are optional run-long commitments.

They have scalable tiers or harder variants.

Completing Ambitions that conflict with each other, or clash with the revealed geography, may provide a visible **Challenge Bonus**.

### Ambition slots

The UI uses visible Ambition slots.

Initially only one may be available, while later slots are visibly locked behind achievements, milestones, or meta progression.

For each unlocked slot, the player chooses:

- an Ambition;
- an available tier.

The catalogue should also show locked future Ambitions and their unlock requirements.

### Region selection

Random Region is the normal **full-reward** mode.

Later progression may unlock deliberate Region selection for challenge testing or record attempts.

Choosing the Region should reduce the score/Legacy reward multiplier enough that accepting randomness remains the optimal progression route.

### Score and Legacy progression — current revision

Score-to-Legacy conversion is **linear or near-linear**.

Increasingly difficult pressure makes high score harder to obtain, and rapidly increasing Legacy talent costs provide the long-term progression sink.

Permanent meta progression is provisionally targeted at approximately **30–50 runs**, potentially fewer if runs become long or successful runs advance progression substantially.

This target remains subject to testing.

### Progressive onboarding

Ambitions, difficulty levels, specializations, advanced Regions, and many deeper systems unlock gradually.

This supports a deliberately long onboarding curve and prevents the early game from presenting the entire eventual complexity at once.

---

## Decision 017 — Starting Geography, Regions & Settlement Conditions

**Status: Mostly settled; exact archetypes, traits, potentials, scaling, and challenge values remain open.**

Each Region is generated from:

> **Region Archetype + Geographic Traits + Resource Potentials**

Additional archetypes and traits can unlock through meta progression.

### Geography should influence, not dictate

Geography affects:

- production;
- trade;
- climate risk;
- infrastructure cost;
- resource access;
- settlement specialization incentives.

It should strongly encourage some strategies without making one path mandatory.

Initial implementation can use clear geographical buffs/debuffs and advancement modifiers.

Resource depletion is **not required initially**.

### Infrastructure and geography

Infrastructure can mitigate poor geography but never completely erase it.

Connection distance is abstract but strategically meaningful.

Examples:

- direct river access;
- a nearby river or river town;
- a distant major trade corridor.

These can alter connection project cost and Trade Capacity.

Terrain and distance both matter.

For example, highlands close to a river may require a few expensive links while flat plains far from navigable water may require long road development.

### Remnants

Occasional existing remnants can create opportunities, such as:

- old roads;
- ruined bridges;
- abandoned quarries;
- old wells;
- shrines;
- other inherited infrastructure.

### Challenge rewards and information

Harder Regions provide visible **Region Challenge Bonuses**.

The Region is revealed before Ambitions are chosen.

Meta progression and research may improve geographical and climate forecasting detail.

Random Region remains the full-reward/default option.

If manual Region selection is later unlocked, it receives a meaningful score/Legacy penalty.

Ambitions that conflict with geography may grant additional Challenge Bonuses.

---

## System 18 — Religion, Social Institutions & Cultural Life

**Status: Mostly settled at principle level (18A–18E).** The accepted revision below supersedes the older control possibilities; implementation details and balance remain open.

Religion exists in every settlement through:

- clergy;
- religious buildings;
- ceremonies;
- charity;
- burial;
- festivals;
- traditions;
- political influence.

There is **no generic Faith/Piety currency** planned.

### Semi-independent Church

Organized religion is semi-independent by default.

It may possess its own:

- wealth;
- legitimacy;
- expectations;
- political pressure;
- institutional interests.

A powerful Church can support the Lord, constrain the Lord, or become an alternative source of public legitimacy.

### Religious Centre specialization

A Religious Centre may emphasize:

- tithes;
- charity;
- pilgrimage economy;
- missionaries;
- major religious institutions;
- festivals;
- burial and funerary systems.

Holy warfare is deferred to the future Warfare / Regional Politics system.

### Church control possibilities

Historical possibilities, subsequently accepted at principle level as detailed in the revision below:

**Independent Church**
- maintains autonomy;
- may lend legitimacy to the Lord;
- may oppose or undermine the ruler.

**Overtly controlled/state Church**
- strongly directed by the Lord;
- still retains some separate institutional credibility;
- may absorb blame more effectively than a purely secular government arm.

**Subtly co-opted Church**
- remains publicly distinct;
- appointments, finances, and policy are gradually brought under the Lord's influence.

Under deep control, tithes may effectively become Lord-controlled revenue.

However, corruption, religious failure, or unpopular Church policy may increasingly rebound onto the Lord as control becomes obvious.

The exact balance between control, blame absorption, Church legitimacy, and Lord Legitimacy must be designed later.

### Accepted System 18A–18E consolidation

- A Church may be genuinely independent, openly controlled, or covertly controlled. Its support, opposition and credibility matter politically; covert control can be exposed. Exact control mechanics and effects are not fixed.
- The Church collects tithes independently; its income is distinct from the Lord's strategic treasury. Access to Church funds depends on cooperation or control, not automatic treasury ownership.
- Historical pre-P17 implementation: the Lord commissions and pays for religious buildings using ordinary projects, workers, resources and maintenance. Political demands from the Church may motivate development; ordinary Church construction is not an autonomous placement subsystem. The accepted P17 revision replaces conventional project and research queues with milestone cards; any future Church development must reconcile this historical implementation with P17 during its own scope review, not restore queues.
- The Church can withhold services or cooperation as political leverage at a possible cost to its own credibility. Religious opposition feeds existing political systems rather than requiring a separate rebellion mechanic.
- **Accepted 2026-12-21:** pilgrimage is exclusive to settlements whose primary identity is Religious Center. Other towns retain normal religious institutions and services without a pilgrimage economy. This is a specific specialization boundary; it does not abolish secondary affinities in System 12.
- No generic Faith/Piety resource. Missionary activity, institution catalogues, thresholds, fiscal amounts, pilgrimage economics and other advanced details remain for later design. They are not required early features.

### Later social/cultural mechanics

Burial is considered a strong future mechanic.

Festivals should become increasingly relevant as settlements grow.

Advanced religious systems should unlock gradually to avoid early-game feature bloat.

---

## System 19 — Map Table, UI & Information Architecture

**Status: MOSTLY SETTLED at the architectural level.** Systems 19A (Navigation), 19B (Tooltips), 19C (Customization), 19D (Attention/Forecast/Events), and 19E (Workspace/Controls/Commitment) are approved at principle level. Final sizes, colors, exact controls, transitions, accessibility and balancing remain to be tested in prototypes. The definitive Lord's Seal rule is **Overview/map view only, always visible there**; earlier references to an always-on Seal throughout all menus are superseded.

System 19 treats the interface as a **testable reference architecture**, not final pixel placement.

### Full-screen Map Table shell

The Map Table uses a common full-screen **reference layout**, especially on Overview, comprising:

1. **Global Status Header**
2. **Left Navigation Rail**
3. **Central Town / Map Workspace**
4. **Right Planning & Forecast Inspector**
5. **Bottom Commitment Bar**

Conceptual hierarchy (early schematic labels only; use the final seven domains below):

```text
┌──────────────── GLOBAL STATUS HEADER ────────────────┐
│ Date | AP | Pop | Food | Coin | Unrest | Legitimacy │
│                                      | Challenge Tier │
├───────────┬──────────────────────┬───────────────────┤
│           │                      │                   │
│ LEFT NAV  │   TOWN / MAP /       │ RIGHT INSPECTOR   │
│           │   ACTIVE WORKSPACE   │                   │
│ Overview  │                      │ Needs Attention   │
│ Economy   │                      │ Forecast          │
│ People    │                      │ Selected Effects  │
│ Projects  │                      │ Why? breakdown    │
│ etc.      │                      │                   │
├───────────┴──────────────────────┴───────────────────┤
│ Pending Changes | Undo | Reset | LORD'S SEAL / NEXT │
└──────────────────────────────────────────────────────┘
```

**Final System 19 clarification:** this diagram describes the **Overview/reference arrangement**, not a rule that each region remains fixed in every management screen. **Only the Global Header remains structurally fixed across all Map Table pages. The Lord's Seal is permanently present only while on Overview's main town/map view; it is absent from deep management screens.** Other parts may change position, size or presentation, while access to legitimately known information remains available.

### Global Status Header

Keep only universally important **current-state information** permanently visible. The header does not own next-month forecast deltas; forecasting belongs to tooltips and the Right Inspector.

Current hierarchy:

- **top-left anchor:** current date / month / season and AP, always visible;
- **central settlement strip:** Population and currently unlocked strategic resources such as Food, Wood, Coin, and later resources;
- **right political context:** Unrest and Legitimacy;
- **top-right external context:** Climate Outlook and Challenge Tier.

Resources appear only after their systems are unlocked and may later be grouped into categories if the roster becomes too dense.

Header values show current state only. They do not permanently display forecast `+/-` values and do not glow when planning changes alter projections.

Less universal information belongs in hover tooltips, contextual panels, the Live Forecast, or dedicated views.

The header must resist gradual clutter as new systems unlock.

### Left Navigation Rail

Use a small number of stable top-level domains.

Locked systems should **not appear before they are unlocked**.

As complexity expands, prefer subviews and contextual navigation over endlessly adding new top-level tabs.

The seven top-level domains are Mostly Settled; finer subpage names and future additions remain adaptable.

### Central Workspace

The central area preserves player orientation.

On Overview it displays the town/map presentation.

Other management domains may replace or overlay parts of this workspace while keeping spatial/contextual continuity where practical.

The town itself remains a major progress indicator and should eventually support contextual overlays.

### Right Inspector (Overview/reference position; adaptive placement in deep management)

The right inspector provides context for whatever the player is doing.

Core responsibilities:

- **Needs Attention**
- next-month forecast
- selected-item effects
- consequence explanations
- `Why?` breakdowns

Warnings should be actionable.

Selecting a warning should deep-link the player directly to the relevant control or management screen.

This is a major anti-friction principle.

### Event / Decision queue

Events and unresolved decisions remain visible during the planning phase.

The player can revisit/edit choices before commitment when the decision logically allows it.

Event decisions and AP interventions should immediately feed into the live forecast.

### Bottom Commitment Bar

On the Overview/reference layout the lower area groups:

- Pending Changes
- Undo
- Reset
- the Lord's Seal / Advance Month action

The player should always understand whether their current plan differs from the month's starting state before committing. **Final 19 clarification: the Seal is visible/usable only on Overview's main map view, not within other management pages.**

### Information depth

Use layered information with a strict interaction rule:

- **hover** shows a non-interactive tooltip for quick explanation;
- **clicking the underlying value/status** opens or deep-links to the relevant management view;
- dedicated views provide complex management, history, and exact calculations.

Tooltip contents themselves are not clickable and should never open nested hover panels.

The interface should allow players who want numbers to access exact math without forcing all detail onto the default screen.

### Monthly Outcomes and Chronicle

After resolution, **Monthly Outcomes** summarize what changed.

The outcome view is dismissible and can be reopened.

Historical outcomes, important decisions, events, and settlement history feed into the **Chronicle**.

### Forecast principle

The established rule remains:

> **Show predictable outcomes before commitment.**

The Map Table is the main implementation of that principle.

Predictable production, consumption, shortages, project progress, policy effects, AP consequences, and event choices should update live before the player seals the month.

Unpredictable events remain genuinely uncertain.

### Prototype telemetry

Prototype testing should measure interface friction, including:

- menu/domain visit frequency;
- missed warnings;
- use of Undo and Reset;
- time from opening planning to committing the month;
- frequently revisited information;
- unnecessary navigation.

System 19 should be revised based on observed player behavior rather than treated as final because a mock-up looks clean.

### Remaining prototype and implementation questions for System 19

The architecture is **Mostly Settled**; these are implementation and usability questions, not blockers to approving System 19:

- Exact component density, inspector dimensions and layout at different desktop resolutions; mobile is not an initial priority.
- Forecast promotion thresholds, risk severity thresholds and visual timing of changed forecast/consequence rows.
- Detailed animations, transitions, keyboard shortcuts, accessibility/rebinding, and tooltip styling.
- Exact appearance of Monthly Outcomes and direct entry into first-person chamber / Map Table.
- End-user settings defaults, discoverability and controlled visibility of contextual guidance.
- Detailed behavior of specific slider caps, edit commitment and warning colors.
- Numerical balance, resource definitions and other simulation formulas belong to their gameplay systems, not this UI architecture.

---


### System 19A — Navigation Domains & Core Planning Workflow

**Status: MOSTLY SETTLED.** The seven-domain proposal and normal monthly workflow were explicitly accepted in the final System 19 consolidation.

System 19 is being split into focused design subsections so individual UI decisions can be discussed and accepted without prematurely settling the entire interface architecture.

Accepted top-level navigation domains:

- Overview
- People
- Economy
- Development
- Governance
- Region
- Chronicle

These are conceptual management domains rather than one tab per simulation system. New mechanics should normally extend an existing domain through subviews or contextual controls instead of creating another permanent top-level tab.

Accepted domain roles (subject to new mechanics being added inside these domains):

- **Overview** — default strategic hub showing the town, important current conditions, unresolved decisions, live forecast highlights, and a restrained Needs Attention list.
- **People** — population, workforce, specialists, demographic pressures, and related settlement-capacity information.
- **Economy** — stockpiles, production, routine trade, treasury, and resource-flow analysis.
- **Development** — projects, functional buildings, infrastructure, research, repairs, and other forward investment.
- **Governance** — policies, laws/reforms, administration, religion, public-order institutions, and similar rule-setting systems.
- **Region** — regional market, geography, connections, regional conditions, and later external systems such as deeper trade networks, banking links, diplomacy, or warfare if those systems are added.
- **Chronicle** — historical outcomes, events, decisions, settlement history, later records, and other informational history views.

The normal monthly workflow does not require visiting every domain. The preferred loop is:

> **Monthly Outcomes → new events/visitors → Overview → investigate or change only what matters → review forecast → Lord's Seal / Advance Month.**

Needs Attention should act as **triage and navigation**, not as a mandatory checklist. Selecting a warning should deep-link to the relevant control, but the game should not imply that every imperfect statistic must be corrected before the month can advance.

Players must remain free to knowingly accept weaknesses, shortages, unused AP, risky specialization choices, or other non-optimal conditions.

Multiple views may expose the same underlying planning state when useful. For example, overall workforce allocation may be viewed from **People**, while workers assigned to a specific project may also be edited from **Development**. These are multiple views into one underlying plan, not duplicated independent state.

Warnings should identify problems rather than automatically prescribe the optimal solution.

**Final consolidation clarifications:** Economy owns routine taxation/treasury controls and trade orders; Governance owns broader laws/institutions; Region owns spatial and external connections/conditions rather than duplicating trade-order controls. The seven-domain navigation and this triage-based flow are **Mostly Settled**; exact subpage labels may evolve during prototyping.

---

### System 19B — Tooltips, Information Transparency & Commitment Safety

**Status: MOSTLY SETTLED at the principle level; exact tooltip content, warning thresholds, forecast precision, and visual treatment remain open.**

Tooltips are a primary explanatory layer of the Map Table rather than merely providing short labels.

The guiding principle is:

> **The default interface stays simple, while meaningful values and states can explain themselves immediately.**

A casual player with little prior knowledge should be able to discover what a number means, why it is changing, what an uncertain forecast represents, and whether missing information is intentionally unavailable without having to search through unnecessary submenus.

#### Tooltip versus management view

The accepted interaction distinction is:

> **Hover explains; click navigates; management views control.**

Tooltips appear on **hover only**. Their contents are informational and are not clickable. Clicking the underlying value, status, warning, or UI element should open or deep-link to the relevant management screen or contextual view where practical. This prevents nested tooltip chains and makes interaction behavior predictable.

A tooltip should often be sufficient when the player only wants to understand a value or state. Dedicated management screens remain useful when the player wants to change allocations, compare multiple producers, edit trade, inspect history, or perform deeper planning.

Example conceptual Food tooltip:

```text
FOOD
Current stockpile: 2,840

Expected this month
Production              +612
Population consumption  -560
Winter reserve           -80
Trade                    -60
Projects                 -24
Other                    -268
────────────────────────────
Expected change          -320

Projected stockpile: 2,520

At current consumption:
~4.1 months of food remaining

```

The tooltip itself contains no buttons or interactive links. Clicking the underlying Food value can open the relevant Economy / Food management view. All numbers are illustrative only.

#### Tooltips for derived values

Important derived values should explain their main causes rather than only define their name.

For example, an Unrest tooltip could show current direction and the largest contributing pressures. A Legitimacy tooltip could show important long-term positive and negative influences. Climate, market, or crisis-risk tooltips should explain their practical meaning and known consequences.

The first tooltip should answer the obvious question without forcing the player through chains of nested tooltips.

There are **no nested hover panels** and no clickable items inside tooltips. If deeper analysis is needed, the player clicks the underlying value/status to open the relevant dedicated view. The right inspector may also present deeper contextual information when that item is selected through normal interface interaction.

#### Known, estimated, and unavailable information

The interface should distinguish three broad information states:

1. **Known information** — precise or sufficiently reliable values can be shown directly.
2. **Estimated information** — the interface should communicate the forecast together with useful uncertainty/confidence information where relevant.
3. **Unavailable information** — the UI should explicitly state that the information is intentionally not known yet and, where appropriate, indicate how better information can later be unlocked.

Unknown information should never look like missing UI implementation.

Example conceptual climate tooltip:

```text
CLIMATE OUTLOOK

Severe winter conditions are considered likely.

Known effects may include:
Heating demand           Higher
Crop productivity        Lower
Travel disruption        Possible
Disease pressure         Higher

Forecast confidence: Moderate

Some information remains uncertain.

Better climate forecasting can be unlocked through:
• Research
• Regional knowledge
• Relevant specialists
• Legacy progression
```

Exact information quality, confidence scales, unlock sources, and numerical precision remain unresolved.

Improved forecasting should ideally feel like gaining genuinely better information rather than only receiving an abstract `Forecast Accuracy +X%` modifier.

A possible progression is conceptually:

```text
Unknown
→ broad qualitative warning
→ rough probability / confidence
→ estimated effect ranges
→ high-confidence detailed forecast
```

This progression remains illustrative rather than accepted balance/content.

#### Lord's Seal as non-blocking commitment safety

The **Lord's Seal / Advance Month** control should communicate how risky it is to commit the current plan without forcing confirmation dialogs on experienced players.

The Seal may change:

- color;
- glow;
- animation;
- surrounding effects;
- warning iconography;
- short nearby status indicators;

based on important current planning conditions.

Potential influences include:

- predicted catastrophic shortages;
- major avoidable crisis escalation;
- unresolved important decisions;
- remaining Action Points;
- other unusually consequential forecast conditions.

Different conditions should not all be treated equally. For example, unused AP may warrant a visible reminder but is not automatically a mistake, whereas a predicted Food stockpile collapse may justify a much stronger danger state.

When on Overview/map view, the base interaction keeps the Seal **directly pressable** so experienced players can commit a month immediately even when warnings remain.

However, optional confirmation behavior is controlled through the settings system described in System 19C. A first run may enable protective confirmations by default, while experienced players can disable them.

The purpose is to prevent accidental rapid advancement without permanently imposing friction on deliberate fast play.

Hovering the Seal may summarize remaining concerns, for example:

```text
BEFORE YOU ADVANCE

Critical
Food stockpile expected to reach 0

Warning
Flood risk elevated

Unresolved
Refugee petition

Unused
1 Action Point

You may advance the month at any time.
```

This information should remain concise and should not turn the Seal into another full management panel.

#### Casual-player discoverability

The same interface should serve inexperienced and experienced players without requiring separate basic and advanced UI modes.

A new player can hover or inspect unfamiliar information to understand it. An experienced player can ignore explanatory layers and interact quickly.

Whenever the simulation deliberately withholds information, the interface should make that explicit. A player should be able to distinguish:

> **“I do not know this because my settlement lacks the information”**

from:

> **“I do not know this because the interface failed to explain it.”**

This is proposed as a major System 19 information-architecture principle.

#### Tooltip anti-bloat rule

Tooltips should not become recursive mini-menus.

The initial tooltip should normally explain enough to answer the player's immediate question within a few seconds. More complex formulae, historical data, secondary contributors, or management controls belong in a pinned inspector or dedicated view.

#### Decision 019B — Self-Explaining Information & Commitment Safety

**Status: Mostly settled at the principle level.**

The Map Table uses tooltips as the primary explanatory layer for important resources, forecasts, statuses, modifiers, and derived values. Tooltips should explain what information means, why it is changing, its major consequences, and where relevant where it can be managed.

The UI explicitly distinguishes **known, estimated, and intentionally unavailable information**. Uncertainty should be communicated where strategically relevant, and intentionally hidden information should explain that it is unknown rather than appearing as unexplained missing data.

Better forecasting and information quality may unlock through research, institutions, specialists, regional knowledge, Legacy progression, and other suitable systems. Exact sources and precision remain open.

Tooltips are **hover-only and non-interactive**. There are no nested tooltip panels. Clicking the underlying value/status navigates to the relevant management or contextual view.

The Lord's Seal acts as a **commitment-risk indicator**. Its appearance and effects may react to important predicted danger, unresolved decisions, unused AP, and other consequential conditions. The base interaction remains immediate; optional confirmation behavior is governed by UI settings rather than hard-coded into the core interaction.

The goal is to make accidental commitment difficult while keeping deliberate fast play frictionless.

---

### System 19C — UI Customization, Guidance & Confirmations

**Status: Mostly settled at the principle level; exact implementation details and final per-option catalogue remain prototype work.**

Towngame will include an **extensive settings menu** that lets players customize how aggressively the interface surfaces guidance, warnings, confirmations, labels, animation, and explanatory information.

The purpose is to let the same underlying interface serve both a strongly guided first run and a fast, low-friction experienced-player workflow. UI settings change **presentation depth and interaction friction**, not the simulation rules or the amount of strategically available information.

#### Core information-preservation rule

A central UI-customization principle is:

> **Turning off or reducing an assistance feature moves information one presentation layer deeper rather than removing access to information the player is entitled to know.**

For example, disabling an event popup may leave only the Lord's Seal glow and the Seal tooltip. The event is therefore less intrusive but not concealed.

Likewise, hiding a warning from the most prominent presentation layer does not erase the underlying forecast, status, or explanation from the interface.

The exception is information that the **simulation itself intentionally withholds**. UI settings can never reveal exact climate, market, event, or other information that the settlement has not gained through its actual forecasting or knowledge capabilities.

This should be implemented conceptually as an **information-permission layer** beneath the UI: the simulation determines what the player is allowed to know, while interface settings determine how prominently that permitted information is presented.

#### Presets plus granular control

The settings interface may offer convenient presets such as:

- **Guided**
- **Standard**
- **Minimal**
- **Custom**

These are not separate game modes. A preset simply configures individual UI options. Changing an individual option can move the current configuration to `Custom`.

The exact preset defaults remain implementation details, but the broad philosophy is:

- **Guided** surfaces explanations, first-time teaching, and optional protective confirmations more aggressively.
- **Standard** retains normal warnings, detailed tooltips, and ordinary visual guidance with less interruption.
- **Minimal** reduces popups, explanatory prompts, and animation friction while preserving access to the same known information through hover, direct navigation, forecasts, and persistent visual language.

Certain **visual-only warning systems remain broadly consistent across presets** so the player learns one stable interface language. In particular, the Lord's Seal should still visibly react to unattended events or serious commitment risk even in a minimal configuration.

#### Settings categories

The settings menu should be organized into a manageable number of categories rather than one enormous flat list.

Current preferred categories include:

- **Guidance & Confirmations**
- **Alerts & Needs Attention**
- **Header / HUD**
- **Tooltips & Information**
- **Map Labels & Overlays**
- **Interface Motion & Pacing**

Additional categories may be added during implementation if testing demonstrates a clear need.

The player should have substantial freedom within these categories. Where useful, options may support levels such as:

- Hidden
- Subtle
- Normal
- Prominent

or contextual visibility such as:

- Always
- Contextual
- Hover only
- Hidden

The exact vocabulary should be chosen for clarity during implementation.

A settings search field is desirable if the eventual catalogue becomes large enough that navigation would otherwise become inconvenient.

#### Global header hierarchy

The global status header should use a stronger hierarchy than a uniform row of interchangeable values.

##### Top-left anchor — always visible

The top-left contains:

- **Date / Month / Season**
- **Action Points**

These remain separate from the ordinary resource strip and are always visible. They define the current temporal position and the Lord's remaining governing capacity for the planning phase.

##### Central settlement-value strip

Moving rightward from the top-left anchor, the header displays the settlement's most important currently unlocked values.

At the beginning of progression, the likely visible set is approximately:

- Population
- Food
- Wood
- Coin

Strategic resources show their **current amount only** in the persistent header. Predicted monthly change belongs to hover tooltips and the Right Inspector's Live Forecast rather than being duplicated in the header.

New values appear only when their underlying systems/resources are unlocked. The player should not begin a new profile staring at empty or locked resource slots for Paper, Iron, Medicine, or other later mechanics.

As the resource roster grows, values may be visually categorized to keep the strip ordered and compact. Conceptual categories might include Core, Materials, Manufactured Goods, or similar groupings, but the exact resource list and grouping should follow the final economy design rather than being fixed prematurely.

If the final number of strategically important resources becomes too large for permanent display, lower-priority resources may eventually require a compact category treatment. This should only be introduced if actual interface density demands it.

##### Right strategic-state area

The right side of the header retains the settlement's broad political and external-pressure context:

- Unrest
- Legitimacy
- Challenge Tier
- Climate Outlook

**Challenge Tier and Climate Outlook** should have a visual hierarchy comparable to Date/AP: they describe the broad external circumstances under which the current plan is being made.

Unrest and Legitimacy remain prominent political-state information adjacent to these contextual values.

This creates a conceptual left-to-right hierarchy:

> **Time & authority → settlement state → political state → external pressure**

Exact spacing and final visual composition remain prototype/layout work.

#### Tooltips and UI settings

Tooltips remain the normal detailed explanatory layer established in System 19B.

A separate stripped-down `Basic Tooltip` mode is **not currently required**. Detailed tooltips should be the normal design because they provide depth without permanently occupying screen space.

Tooltip-related settings should therefore remain relatively restrained and may include items such as:

- hover delay;
- first-time explanatory commentary;
- optional unlock hints;
- animation/fade behavior;
- other broad presentation preferences if testing proves them useful.

They should not become a resource-by-resource configuration matrix.

Tooltips remain hover-only and non-interactive. Clicking the underlying value/status opens its relevant management or contextual view.

#### Visual warnings remain part of the core language

The Lord's Seal and other important visual warning mechanisms are not purely beginner assistance.

Across ordinary presets, the Seal should continue to visually communicate conditions such as:

- unattended or unresolved events;
- important unresolved decisions;
- major predicted danger;
- critical commitment risk;
- remaining AP where useful.

Settings may change the strength of glow, pulse, animation, auxiliary popup, text reminder, or confirmation behavior, but should not make a dangerous or unresolved commitment state visually indistinguishable from an ordinary safe state.

For example:

- Guided may show Seal glow + Needs Attention entry + contextual explanation + optional confirmation.
- Standard may show Seal glow + normal warning presentation without extra teaching.
- Minimal may remove the popup and reduce animation, while the Seal still glows and its hover tooltip explains why.

The visual language therefore remains learnable and consistent across configurations.

#### First-time contextual teaching

First-time contextual guidance is the preferred tutorial model.

The first run remains a **real run**, using the normal simulation, scoring, collapse rules, and progression. There is no requirement for a separate invulnerable or scripted tutorial scenario.

The game may explain systems when the player first meaningfully encounters them, for example:

- first low-Food forecast;
- first unused AP at commitment;
- first infrastructure-capacity overload;
- first low-confidence climate prediction;
- first major Unrest increase;
- first project cancellation with resource/progress loss;
- first newly unlocked resource or management system.

These explanations can retire once seen so later runs are not repeatedly interrupted.

A settings option may allow the player to reset first-time guidance if they return after a long break or want to revisit explanations.

Some commentary such as unlock explanations may be suppressible in more minimal configurations, but the underlying unlocked value/system remains accessible normally.

#### Confirmation rules

Confirmations should **not** be attached to ordinary reversible planning actions.

Actions that can be freely changed before month commitment—such as worker reassignment, policy adjustment, routine trade changes, and ordinary AP allocation where it remains undoable—should rely on:

- live forecast changes;
- visible consequence summaries;
- tooltips;
- Undo;
- Reset;
- direct reversal or reassignment.

These actions therefore do **not** need routine confirmation dialogs.

Optional gameplay confirmations are primarily appropriate for actions such as:

- **Advance Month**, especially when major known risks or unresolved matters remain;
- **Cancel Project**, when cancellation destroys accumulated progress or committed resources;
- other future actions that are genuinely difficult or impossible to reverse within the planning phase.

The exact categories and default confirmation thresholds remain implementation tuning.

Destructive account/profile/save actions—such as deleting a profile or performing a permanent hard reset—remain separately protected and need not obey the same no-confirmation philosophy as ordinary strategic play.

#### Forecast-first safety

Towngame should prefer **visible predicted consequences over modal interruption**.

When a player changes a policy, AP allocation, workforce assignment, trade order, project setting, or similar plan, the interface should immediately update relevant forecasts and explanations.

A player should normally understand the cost or danger of a change because the interface shows the expected consequences, not because a confirmation box asks whether they are sure.

This reinforces the existing principle:

> **Show predictable outcomes before commitment.**

#### Animation and pacing controls

Animation pacing should be configurable because repeated monthly interaction makes unnecessary delay increasingly costly over long-term play.

Potential settings may cover:

- menu transitions;
- tooltip fades;
- map transitions;
- Monthly Outcomes presentation;
- Lord's Seal animation intensity;
- warning pulse intensity;
- camera movement;
- other repetitive interface motion.

Players should be able to substantially reduce or remove nonessential transition time.

Important information should never require waiting for an animation to finish before it becomes available.

#### Settings persistence

UI settings are **global at the player-profile level** by default.

A player's preferences for confirmations, warning intensity, tooltip behavior, animation pacing, guidance, and similar interface options should persist across runs rather than needing to be rebuilt for each settlement.

Temporary interface state is separate from settings. Examples may include:

- which resource category is currently expanded;
- which map overlay is currently active;
- which management subview was last open;
- temporary panel expansion/collapse state.

These may be remembered for convenience where appropriate, but they are not run rules and should not be treated as simulation state.

#### Decision 019C — Customizable, Information-Preserving Guidance Layer

**Status: Mostly settled at the principle level.**

Towngame uses an extensive but organized settings system built from convenient presets plus granular individual controls.

The same underlying UI supports a strongly guided first run and a streamlined experienced-player workflow.

The interface follows an **information-preservation rule**: reducing an assistance feature moves otherwise-known information to a deeper interaction layer rather than removing access to it. UI configuration never bypasses simulation-level uncertainty or reveals information the settlement has not earned.

The header uses a stable hierarchy:

- Date/Season and AP remain permanently visible at the top-left;
- Population and unlocked strategic resources extend rightward with compact current values only; next-month deltas belong to tooltips and the Live Forecast;
- resources appear only when unlocked and may later be categorized for density;
- Unrest and Legitimacy occupy the right-side political context;
- Climate Outlook and Challenge Tier form the major right-side external-context anchor.

Detailed hover tooltips remain the default explanatory mechanism; a separate Basic tooltip mode is not currently required.

Important visual warning language—especially the Lord's Seal reacting to unattended events or serious commitment risk—remains present across ordinary UI presets. Settings may reduce animation, popups, or confirmation friction without making dangerous states appear safe.

The first run is a genuine normal run. Contextual first-time teaching provides tutorial support as mechanics are encountered and can retire automatically afterward.

Reversible planning actions do not require confirmations. Their consequences are communicated through forecasts, tooltips, Undo, Reset, and direct reversal. Optional confirmations focus mainly on Advance Month, project cancellation where progress/resources would be lost, and future genuinely irreversible strategic actions.

Animation pacing is configurable, and no important information should require waiting for an animation to complete.

UI settings persist globally at the player-profile level. Temporary panel, overlay, and expansion states are remembered separately as interface state rather than simulation rules.

Exact option names, preset defaults, warning thresholds, animation timings, and final layout behavior remain implementation/prototype work.


---

### System 19D — Right Inspector, Forecasts, Events & Decision Presentation

**Status: Mostly settled at the principle level. Exact thresholds, dimensions, audiovisual severity treatment, forecast promotion rules, and final prototype tuning remain open.**

System 19D defines how the persistent Right Inspector prioritizes risk, explains current planning consequences, exposes forecasts, and keeps unresolved events accessible without turning the right side of the screen into a permanent vertical stack of unrelated panels.

#### Core inspector structure

The Right Inspector uses three conceptual layers:

> **Attention Strip → Context Body → Hybrid Live Forecast / Consequences**

The inspector is persistent, but the middle Context Body changes according to what the player is currently examining. The interface should remember outstanding problems without insisting on displaying every warning, forecast, selected object, and event simultaneously.

#### Attention Strip

The top of the inspector contains a compact **Attention Strip** that remains visible regardless of the current Context Body.

It summarizes important unresolved states through compact severity/category counts, for example:

```text
ATTENTION
🔴 1 Critical   ⚠ 2 Warnings   ◆ 2 Events
```

The strip answers:

> **Is there anything important that currently deserves attention?**

It should remain useful even while the player is inspecting a resource, project, building, policy, or other contextual subject.

Clicking the Attention Strip returns the Context Body to the default **Planning Overview**.

Visual severity should remain restrained enough that warnings preserve meaning. Routine opportunities and optimization suggestions should not inflate the warning count.

#### Needs Attention is risk triage, not optimization advice

Needs Attention primarily surfaces:

- **Critical conditions** — serious immediate or predicted failures, crisis escalation, or similarly urgent states;
- **Warnings** — strategically meaningful elevated risk or deterioration that is not yet immediate catastrophe;
- **unresolved Events**;
- other genuinely consequential unresolved decisions where appropriate.

Routine opportunities such as `Tax policy can be changed this season`, `New research is available`, or `A slightly more efficient worker assignment exists` should normally remain inside their relevant management domain rather than appearing as warnings.

The system must not train the player to clear notifications as if they were objectives.

A warning means:

> **This condition may deserve deliberate attention.**

It does not mean:

> **The game has identified the optimal action and expects you to fix this before advancing.**

Players may deliberately accept low reserves, import dependence, understaffing, high taxation, risky infrastructure, unused AP, or other weaknesses as part of a valid strategy.

#### Default Context Body — Planning Overview

When nothing else is selected, the Context Body defaults to a focused **Planning Overview** rather than another general settlement-statistics dashboard.

It expands the current Attention states into actionable entries, for example:

```text
PLANNING OVERVIEW

CRITICAL
South Levee failure likely

UNRESOLVED
Merchant Guild Complaint
Refugee Petition

WARNING
Quarry Expansion understaffed
Food reserve below winter target
```

Clicking an attention item routes directly to the appropriate management/context view or reopens its event dialogue.

Examples:

- Food warning → Economy / Food;
- Quarry warning → Development / Quarry Expansion;
- unresolved event → reopen that NPC event dialogue.

When no meaningful attention items exist, the Context Body should say so explicitly rather than inventing filler statistics, for example:

```text
No critical issues.
No unanswered events.
The settlement is ready to advance.
```

This is an **all-clear for warning criteria**, not a declaration that the current plan is optimal.

#### Context selection and return behavior

The Context Body displays one primary subject at a time.

Possible subjects include:

- Planning Overview;
- selected resource;
- selected building or project;
- selected political/system value;
- contextual explanation or `Why?` breakdown;
- other selected management subjects.

Selecting something on the map, header, or management interface changes the Context Body to that subject.

Closing or deselecting the subject returns the Context Body to Planning Overview.

Opening an event temporarily supersedes normal Map Table interaction with the event dialogue. Closing the event returns the player to the context they were inspecting before the event opened.

Clicking the Attention Strip always provides a predictable route back to Planning Overview.

#### Header interaction and forecast ownership

The global header owns **current state only**.

Header values do not permanently display forecast deltas and do not glow or animate when pending decisions alter predictions.

For a header value such as Food:

- **hover** shows the normal explanatory tooltip, including the most relevant forecast information;
- **Shift + hover** may expand the same tooltip into a deeper numerical breakdown;
- **click** immediately navigates to the relevant management screen;
- clicking never opens a tooltip.

The expanded-tooltip modifier should be discoverable in the normal tooltip and may later be rebindable.

This produces a clear ownership rule:

> **Header = current state. Live Forecast = future state. Consequences = why the future state changed.**

#### Hybrid Live Forecast

The Live Forecast uses a **hybrid compact + full model**.

The compact persistent forecast promotes only a small number of next-month predictions that are currently most useful.

Promotion priority is broadly:

1. **Critical threshold crossings or immediate predicted failures**;
2. **values affected by current pending decisions**;
3. **large or strategically meaningful changes**;
4. a small number of useful core values if space remains.

Example compact presentation:

```text
NEXT MONTH

Food       2,520    -320
Unrest       47%      +8
Coin       3,315     +65
Housing      96%      +6

+ 5 other projected changes
[Full Forecast]
```

The compact forecast may reorder promoted values because its purpose is prioritization.

A **Full Forecast** view exposes all strategically available projected information and groups it into stable categories, such as:

- Population;
- Resources;
- Capacity / Infrastructure;
- Political;
- External / Regional;
- other categories introduced by later systems.

Within the Full Forecast, ordering should remain stable enough for experienced players to scan quickly rather than reshuffling every time one value changes.

Only unlocked and legitimately known information appears. The Full Forecast does not bypass the information-permission layer established in Systems 19B–19C.

Automatic forecast prioritization may change **prominence**, never **access** to information the settlement is entitled to know.

#### Consequences and change feedback

Forecast and Consequences have different purposes:

- **Forecast:** what the town is predicted to look like next month;
- **Consequences:** how the player's current pending choices changed that prediction.

For example, increasing grain imports might produce:

```text
CONSEQUENCES

Grain Imports +80/month

Food projection     +210
Coin projection     -115
Trade Capacity        -8
```

Affected rows in the Forecast or Consequences presentation may briefly glow/highlight when a planning action changes them. This glow directs attention toward cause and effect before commitment.

The **header itself does not glow or display the forecast change**.

Persistent danger styling and temporary `you changed this` highlighting should use distinguishable visual language.

#### Unified modal event dialogue

All events use the same fundamental **modal NPC-dialogue framework**.

Event severity changes audiovisual emphasis rather than changing the interaction model. A severe epidemic, ordinary petition, religious dispute, or trade complaint should still feel like part of the same learned event system.

Severity may affect presentation through elements such as:

- warning trim;
- sound cue;
- NPC tone/presentation;
- chamber lighting/effects;
- Attention Strip severity;
- Lord's Seal warning strength.

It should not require an entirely different event UI.

The intended flow is:

> **NPC/event appears → event dialogue opens → player examines choices → choice becomes provisional → forecasts/consequences update → player may close dialogue and inspect the settlement → player may return and change the response → Advance Month commits the final response.**

The modal presentation gives the event focus when opened, but the player is not trapped into making an immediate irreversible choice before examining the town.

#### Event responses are provisional and reversible

Normal event responses remain **provisional during the planning phase**.

Selecting a response immediately updates predictable effects in the Live Forecast and Consequences layer.

The player may then:

- close the event;
- inspect resources, housing, workforce, policies, projects, or other systems;
- make other planning changes;
- reopen the event;
- select a different response.

The event response becomes committed when the player advances the month unless a future exceptional mechanic explicitly requires immediate resolution.

Event responses therefore participate naturally in the overall Pending Changes / Undo / Reset planning model.

#### Unresolved events and automatic Ignore / No Response

The Lord's Seal remains usable even when an event has not received an explicit response.

If the player advances the month with an unresolved event, the event automatically resolves through its predefined **Ignore / No Response** outcome.

The Ignore outcome must be visible before commitment through the event interface / hover explanation so the player is not surprised by a hidden default.

The Lord's Seal and Attention Strip continue to warn about unattended events across ordinary UI presets. Guided settings may optionally add an Advance Month confirmation, while experienced players may retain one-click commitment.

#### Subjective-worst Ignore rule

Ignoring an event should normally be the **worst outcome from the event's own subjective perspective**.

This does **not** mean Ignore must be mathematically worst for the settlement as a whole.

Examples:

- refugees may regard being ignored and turned away without audience as worse than an explicit refusal, even if refusing population growth is strategically useful to the town;
- merchants may regard having their petition ignored as worse than a formal rejection, even if retaining the current tariff policy benefits the treasury;
- an institution may suffer more from neglect than from a deliberate unfavorable ruling, even when the Lord benefits elsewhere.

The game should not calculate a global utility score and artificially ensure that Ignore has the worst total strategic value.

Instead:

> **Ignoring represents neglect. The affected person, group, institution, or immediate problem should generally fare worse than if the Lord deliberately engaged with it.**

Explicit refusal or inaction may therefore be slightly better for the event subject than being ignored.

There may be cases where Ignore and an explicit negative choice are effectively similar, but skipping event interaction should not systematically grant a special advantage simply because the player refused to engage.

#### Resolved events leave active UI

Once an event resolves, it should leave the active inspector/event queue and become part of the settlement's historical record through the Chronicle and Monthly Outcomes where appropriate.

The active inspector answers:

> **What matters now?**

The Chronicle answers:

> **What happened before?**

#### Decision 019D — Contextual Inspector, Hybrid Forecast & Unified Event Handling

**Status: Mostly settled at the principle level.**

The persistent Right Inspector is structured around a compact **Attention Strip**, a changing **Context Body**, and a **Hybrid Live Forecast / Consequences** layer.

The Attention Strip remains visible across contexts and summarizes Critical conditions, Warnings, and unresolved Events. Its default Planning Overview expands those meaningful items without duplicating general settlement statistics or turning routine opportunities into warning spam.

The header displays current state only. Hover explains, Shift + hover may expand the numerical explanation, and click directly navigates to the relevant management screen. Forecast deltas do not permanently occupy the header and planning changes do not make header values glow.

The Live Forecast owns projected next-month values. Its compact view automatically promotes critical, changed, or strategically important predictions, while an expandable Full Forecast exposes all legitimately known projected information in stable categories.

Consequences explain how current pending decisions changed the forecast. Changed forecast/consequence rows may briefly highlight to teach cause and effect before commitment.

All events use one consistent modal NPC-dialogue framework. Severity changes warning presentation and audiovisual emphasis rather than creating separate interaction systems.

Event choices are normally provisional and reversible during planning, immediately updating predictable forecasts and consequences. The player may close the event, inspect or alter the settlement, return, and change the response before committing the month.

Advancing the month with an unanswered event automatically applies that event's visible **Ignore / No Response** outcome. Ignore normally represents the worst treatment of the event **from the affected party/problem's subjective perspective**, regardless of whether that outcome may incidentally be strategically favorable for the wider settlement.

The Lord's Seal remains pressable with unresolved events while retaining strong visual warning language. Optional confirmation behavior remains a UI-setting concern rather than a universal blocker.

When nothing else is selected, the Context Body defaults to Planning Overview. Clicking the Attention Strip always returns there. When no significant warnings or unresolved events exist, the interface explicitly communicates the all-clear rather than filling the space with redundant statistics.

Exact inspector width, forecast row count, severity thresholds, change-highlight timing, event visual treatment, and final promotion algorithms remain prototype/implementation tuning.

---

### System 19E — Central Workspace, Navigation & Deep Management Views

**Status: MOSTLY SETTLED.** 19E-1 through 19E-5 and the final System 19 consolidation are accepted at principle level. Exact responsive layout, widget sizing, focus behavior and animation tuning remain prototype work. The seven top-level domains from 19A are also Mostly Settled.

#### Problem and design purpose

Overview should reward players by showing the settlement and its changing physical condition. Deep management, however, will increasingly need legible tables, controls, lists, comparisons and precise breakdowns. Keeping the town always on-screen could cripple those screens; removing every physical cue might turn the game into a generic spreadsheet UI.

The guiding direction is **a shared Map Table identity with a task-adaptive workspace**. Maintain orientation and quick access to current-state information without making dense management sacrifice space merely to preserve a decorative view of the town. **Monthly commitment is always accessed by returning to the Overview town/map view and using its persistent Lord's Seal.**

#### 19E-1 — Adaptive workspace and domain ownership (agreed direction)

- **Overview** is the default monthly strategic home, with the town/map serving as its primary visual content and as a navigation surface. It communicates settlement growth, geography, buildings, prosperity, damage, seasons and other visible conditions as later art systems permit.
- **Deep management domains** may partly or fully replace the visual town in the central workspace. A permanent mini-map is **not required** in deep views.
- Different domains may use task-suited surfaces: data tables, ledgers, project lists, architectural plans, cards, maps, diagrams, timelines or chronicle documents. They need a coherent overall look rather than an identical content template.
- Overview map objects are **contextual entry points**, not manual placement tools. Hover explains and click enters the relevant management screen. For example, clicking a Quarry can open its Development detail, and clicking a Food header value goes directly to Economy's Food management.
- Spatially meaningful domains may offer **Map / List** or suitable alternative views. Town overlays (e.g. housing, infrastructure, production, risk) should primarily **display information and route the player** rather than duplicate full management functionality.
- **One underlying planning state** must back every representation of an editable quantity: worker allocation shown in People and Development, for example, cannot become two separately synchronized versions of the same decision.

Illustrative domain surfaces, not an approved final catalogue:

| Domain | Illustrative central workspace |
|---|---|
| Overview | Town/map view, spatial labels and overlays |
| People | Census, demographics and workforce controls |
| Economy | Resources, production, trade and treasury tables/ledgers |
| Development | Project lists, plans, contextual town/map overlay |
| Governance | Policies, laws, decrees and institutional cards |
| Region | Geographic map, routes and market connections |
| Chronicle | Records, history, monthly outcomes and documents |

These seven domain names and groupings are **Mostly Settled under the final 19A consolidation**.

#### 19E-1 — What remains fixed (user refinement; supersedes earlier shell rigidity)

The **Global Status Header** is the only whole interface *region* guaranteed to preserve its structural position while navigating. It shows the established current-state hierarchy (Date/Season + AP; Population and unlocked resources; Unrest/Legitimacy; Climate Outlook and Challenge Tier). It shows **current state only** and does not glow or display changes when forecasts move.

The header may have an **optional expanded detailed current-status view** for secondary known resources or status information; its exact interaction control/layout remains to be designed. A click on a header resource still deep-links to management; it must not simply pop up a tooltip. Hover explains; Shift+hover can reveal an expanded non-interactive tooltip. Expanding the header should not create a competing forecast table.

**Lord's Seal (FINAL, superseding earlier 19E directions):** The Seal is **visible, hoverable and usable only on Overview's main town/map view**, where it is always displayed. It is **not visible in Economy, People, Development, Governance, Region, Chronicle, or other deep management views**. Players must return to Overview to advance the month. The header is therefore the only fixed element across management pages. The Seal retains its glow, risk priority and explanatory hover whenever Overview is shown.

Other regions—navigation, selected-item detail, Attention Strip, forecast/consequences, undo/reset/pending summaries—may **reorganize in size and placement** to suit the active management view. Their underlying known information and actions must remain accessible consistent with Systems 19B–19D. The Right Inspector's tripartite conceptual structure remains valid for its normal Overview presentation but is not required to occupy a fixed-width column on every dense management page.

Seal visual risk language carries across UI presets **when Overview/map is visible**. It can glow for unattended events, serious predictable danger, unused AP or other relevant risks; hovering explains the reason. One-click commitment remains available by default, subject only to optional player-configured confirmations. Unanswered events do not block the Seal; while a deep menu is open the player simply returns to the map to use it. If the player seals with unanswered events, the established visible Ignore outcomes apply.

#### 19E-1 — Left navigation and subpages

- The left side carries a small, stable set of top-level **domains** (names remain proposed under 19A).
- Clicking/entering a domain reveals its major subpages **beneath that domain in the left rail**.
- Prefer that only the active domain's subpages are expanded. Hide systems that have not yet unlocked.
- Keep the left rail **shallow**: domain → major subpage. Deeper context (specific resource, item, project, import order) appears **inside the central workspace**, not as indefinitely nested flyout navigation.
- Breadcrumbs clarify where the player is, especially after direct links from headers, warnings, map objects and cross-domain references. Several entry paths should lead to the **same canonical management page** rather than separate copies of Food or Quarry management.

Illustrative active navigation (domain groupings mostly settled):

```text
Overview
People
Economy                    ← active
    Overview
    Resources
    Production
    Trade
    Treasury
Development
Governance
Region
Chronicle
```

In Economy > Resources, Food/Wood/Stone/Coin may be central-workspace tabs, rows or selected detail instead of another permanently nested left-rail level. Exact presentation of deeper content remains open.

#### 19E-1 — Escape hierarchy and navigation reset

**Escape is a consistent 'move one level outward' command**, not merely a browser-style history button:

```text
Event / modal open   --Esc--> close modal without deciding (event remains accessible)
Detail open          --Esc--> parent subpage
Major subpage        --Esc--> domain landing view
Top-level domain     --Esc--> Overview town/map
Overview             --Esc--> exit Map Table into first-person ruling chamber
```

The exact behavior of minor selection panels/overlays will be specified during interaction design. Escape should not silently discard provisional planning decisions. A separate back control/history affordance may assist navigation, but Escape follows **semantic depth** rather than the precise trail of visited links.

**Initial behavior is reset-on-return.** If the player leaves Economy > Trade for Development and later re-enters Economy, Economy opens at its default landing view, rather than silently restoring Trade. Remembering the last subpage is **deferred, not rejected**; revisit after testing whether repeated cross-domain navigation becomes tedious. This resets navigation/view selection, **not** the simulation's current provisional planning changes.

#### 19E-2 — Fast thematic workspace transitions (agreed direction)

The Map Table should feel like a single physical place in which the Lord examines different representations, without imposing slow theatre on repeated management.

- **Ruling Chamber ↔ Map Table** may use an atmospheric physical move/zoom/interaction.
- **Overview ↔ top-level domain** may use a very short thematic fade, change of material, parchment/ledger transformation or comparable subdued cue.
- **Major subpage ↔ subpage** should be near-instant.
- **Item/detail navigation** should be instant in feeling.
- Animation length/pacing is a **settings** concern under 19C; reduced/instant modes must be supported.
- Transitions **must not block input**. Rapid clicks, subpage changes and keyboard actions should still be accepted while a decorative transition is finishing.

The intent is not to force everything into one parchment template. An Economy ledger, People census roll, Development plan, Governance decree, regional chart and Chronicle manuscript may look different while remaining consistent with the same visual language.

#### 19E-3 — Shared deep-management page grammar (agreed direction; implementation open)

Pages should share a **recognizable information and action hierarchy**, while selecting the right presentation for each domain:

```text
┌─────────────────────────────────────────────────────┐
│ PAGE HEADER / BREADCRUMB                            │
│ Economy > Resources > Food                          │
├─────────────────────────────────────────────────────┤
│ SMALL LOCAL SUMMARY                                │
│ Current | Capacity | Status | Main constraint      │
├──────────────────────────────┬──────────────────────┤
│ PRIMARY MANAGEMENT SURFACE   │ OPTIONAL LOCAL       │
│                              │ SELECTED-ITEM DETAIL │
│ tables / controls / list     │ item information     │
│ cards / maps / diagrams      │ relevant controls    │
│                              │ secondary actions    │
└──────────────────────────────┴──────────────────────┘
```

This is a **central-workspace grammar**, not a rule that its panes must occupy exactly those sizes or positions. The global status header remains outside local page content on every Map Table page. The Seal remains outside local page content **on Overview only**; it is absent from deep pages.

**Page header/breadcrumb:** clearly identifies domain, subpage and chosen detail, e.g. `Economy > Resources > Food` or `Development > Projects > South Levee`. Local view-mode switches may live here where useful, but avoid needless rows of nested tabs.

**Small local summary:** expose the handful of **system-specific** quantities that help make the immediate decision (illustrative aim ~4–6, not a hard requirement). Example Food: stockpile, storage capacity, months of reserves, status. Example workforce: available, assigned, unassigned and specialists. Example project: progress, workers, expected monthly material use, ETA. These summaries must not become duplicate general dashboards.

**Primary management surface:** should own the controls and comparative data that answer the subpage's one main management question. Choose tables for frequent row-by-row comparison; cards for discrete policy/research choices; maps where spatial distinctions matter; timelines when history matters; diagrams only when relationships benefit from visualization.

**Optional local selected-item detail:** selecting a row/project may reveal status, controls and actions within the central workspace, without navigating unnecessarily. This is a **local management detail**, **not** an additional global forecasting inspector.

Conceptual responsibility split:

> **Header = current settlement state. Central workspace = management. Local detail = manage this selected object. Forecast/Consequences = what may change and why.**

A forecast/attention surface may be integrated into the adaptive page rather than always occupying a right-hand column. The critical rule from 19D remains intact: forecast predictions and temporary changed-value glow belong to forecast/consequence presentations, **not** the persistent header.

#### 19E-3 — Controls, density and information depth

**Superseding note:** The `[-] / [+]` stepper examples below are historical wireframe examples of proximity of controls, **not the final approved input type**. System 19E-4 uses a single capped slider paired with an exact numeric input for numerical allocations.

- **Put frequently used controls next to the value or object they change.** Examples: Quarry workforce `[-] 11 [+]`, Grain import amount `[-] 80 [+]`, Tax stance `Low | Moderate | High`.
- Visually differentiate **status (read-only)**, **control (editable)** and **warning (risk)**. Do not require guesswork about whether a displayed number can be changed.
- Routine controls should be **directly visible** where practical rather than hidden in `...` overflow menus. Overflow remains appropriate for infrequent secondary actions.
- Use **progressive density**: show common values and primary actions first; use row expansion, deeper detail, Shift+hover explanation, and full forecasts for detail that does not belong on the main surface.
- One major subpage should answer **one primary management question**, rather than collecting five unrelated tools into a dashboard. Example: Economy > Resources explains stockpiles and drivers; Economy > Trade manages imports/exports; People > Workforce manages allocations; Development > Projects manages progress, staffing and priorities.
- Avoid decorative chart proliferation ('dashboarditis'). Charts should communicate meaningful change/trend (e.g. population history, prices, Unrest), not merely restate a handful of figures as pie charts.
- Illustrative default density: a few prominent local summary metrics, one principal task surface, an optional selected-detail pane, and access to forecast/consequence explanation. Exact numbers and layout remain for prototype testing.

Examples are **illustrative UI content, not adopted simulation balance**:

```text
Economy > Resources > Food
Stockpile 2,840 | Capacity 4,000 | Reserve 4.1 months

Production: Farms +480 | Foraging +72 | Other +60
Consumption: Population -560 | Winter -180 | Institutions -96
Trade: Imports +80 [-][+] | Exports -40 [-][+]

Selected Farms:
Workers 84/100 | Output +480 | Efficiency 91%
Primary constraint: Late-autumn productivity
```

```text
Development > Projects
[List] [Map]
South Levee       71% | High priority
Aqueduct          43% | Normal
Quarry Expansion  18% | Normal
Market Hall       Planned

Selected Quarry Expansion:
Workers 11/20 [-][+] | Priority Normal [v]
Progress 18% | Expected +7% this month | ETA ~8 months
[Pause] [Cancel Project]
```

```text
Governance > Policies
Taxation: current stance Moderate
[Low] [Moderate] [High]
Changes provisionally update the Live Forecast/Consequences;
no confirmation is required for an ordinarily reversible planning choice.
```

#### 19E safeguards and unresolved design

- The visible town should remain a meaningful monthly return point, not an ornamental screen ignored after onboarding. But visual persistence must not compromise functional management density.
- Multiple routes into a value must not cause multiple copies of its planning state, and cross-links must not strand the player in obscure navigation.
- Avoid over-nesting in the left rail. Use deep links, breadcrumbs and an Escape ladder; measure unexpected navigation churn in prototypes.
- Keep warning triage and consequential forecasting available in deep views even though fixed Right Inspector geometry is no longer compulsory.
- Do not confuse 'no critical issues' in Attention with 'optimal planning'.
- Exact typography, maximum page-summary metrics, pane sizing and stacking, narrow-window behavior, keyboard/mouse shortcuts, chart choices and whether particular views use list/map are **not yet locked**.
- UI settings should alter visibility and pace, not simulation knowledge. The header never becomes a forecast-delta strip.
- The Seal remains visible, warning-capable and hoverable **only on Overview's town/map view**. Undo, Pending Changes, Reset and forecast information remain available where appropriate during management, but only the map view allows month advancement.

#### 19E-4 — Numerical, discrete and repetitive controls (MOSTLY SETTLED)

**Default for numerical management: one slider + one exact editable number field**, not steppers or a second slider. This includes routine workforce assignments, trade quantities and other ordered numeric settings. Changes immediately alter the *provisional* plan and recalculate forecast/consequences; there is no Apply/Save button.

The full slider track represents possible **capacity**. The actual interactive handle cannot exceed the **currently assignable amount**. For example, a Quarry can hold 20 workers but only 15 are available: a single track shows the **left 75% green / assignable**, and the **right 25% red / unavailable**. The thumb stops at the green/red boundary; the field likewise enforces available workers and job capacity. This gives visual information without a second slider. Visual treatment and accessibility equivalents are for prototyping. No automatic reallocation of workers is implied.

A later optional **From → To workforce redistribution interface** may allow deliberate transfers without navigating to two separate job controls. This is a parked convenience, **not a committed initial feature**.

Use **directly clickable discrete options** for short sets (e.g. Low / Moderate / High taxation). Approximately **six** is a practical soft threshold; ordered or scalable choices with more stances can use a snapping slider (with exact label/position). Nonordered alternatives such as independent research projects use rows/cards/list selections rather than a misleading slider. A slider is a default for numerical and ordered dimensions, **not for unordered categories**.

Tables serve repetitive numerical editing and comparison, cards serve options requiring substantive context, maps serve spatial selection, and lists/timelines serve searchable objects or records. Common controls should be visible near the affected value/object, and distinguish editable state, read-only status, and warnings. Avoid gratuitous dashboard charts and hidden overflow for routine controls. UI component details and shortcut mappings remain implementation decisions.

**Worker hard limit:** the player may not assign more workers than are unassigned/available to allocate or more than the target can hold. In contrast, normal **resource shortages** can remain forecast consequences rather than hard turn blockers, consistent with System 05.

#### 19E-4 — Undo and reset semantics (MOSTLY SETTLED)

The planning phase supports three complementary mechanisms:

1. **Undo last action:** reverses the most recent meaningful provisional action across domains, including AP/resource changes. Undo can navigate to the affected page and give a *subtle* reversal highlight so the player sees what changed. One completed slider gesture/number edit should count as **one action**, not every intermediate value during dragging. Multi-value transactions (such as future worker transfers) undo atomically.
2. **Reset Subpage:** restores the **beginning-of-month values** of controls owned by the active subpage, not merely the values when the page was most recently opened. Forecasts recalculate; unrelated planning choices elsewhere do not get reset. This reset should itself be undoable during planning.
3. **Reset All:** restores **all provisional decisions** to the month-start baseline, including event choices and AP interventions; it should be safeguarded against accidental activation as appropriate, without requiring manual saving.

Optional control-specific revert/shortcut is deferred; **local revert never changes the approved beginning-of-month semantics of Reset Subpage**. Cross-page Undo does not permanently change the domain reset-on-reentry principle; navigation to reveal a reversed action is temporary feedback.

#### 19E-5 — Pending Changes and hybrid forecast as sufficient review (MOSTLY SETTLED)

**No separate Review Month screen**, compulsory or otherwise, is planned initially. **Pending Changes + Full Forecast** together give the player sufficient information to decide whether to seal. They must remain easy to reach from deep management views even though the Seal itself appears only on Overview.

Pending Changes represents the **net differences** between the current provisional plan and the saved beginning-of-month state, grouped by system; returning a control to its original value removes its pending-change row. Each row should link to the relevant management control or reopen the event. **Action/Undo history is separate** from this net-difference list; one slider drag can be one undoable action even if it produced many temporary values.

The Full Forecast exposes legitimately known projected next-month information, grouped in stable categories, with the 19D hybrid compact forecast highlighting critical/changed/relevant rows. The forecast owns future values; contextual Consequences explain how provisional actions changed them. Neither causes the main header to pulse or display forecast deltas.

**Commitment:** The Lord's Seal is **always displayed on the main town/map view (Overview)**, and **never on deep management pages**. To advance, return to Overview (including via Escape); hover the Seal to inspect unattended events, unused AP, serious risks and other relevant commitment information; its warning glow reacts to the strongest meaningful concern. The Seal remains usable even if there are unanswered events; these receive their visible **Ignore / No Response** results when advancing. Ordinary operation has no forced confirmation or review; player-configured optional confirmations may apply.

**Autosave/roguelite commitment:** planning edits are provisional and can be undone. Sealing commits the whole plan, resolves the month immediately, then atomically saves the **next month's start state** (including event and random state needed for consistent reloads). There is **no normal manual Save** and no rewind of a sealed month. Quitting the game during the planning phase discards uncommitted changes and resumes from the saved **start of the current month**. Exiting the Map Table to the first-person ruling chamber **does not** discard the pending plan; it is still the same live run. Where appropriate, quitting with pending changes warns that they will be lost. Monthly Outcomes summarize important results, can be dismissed/reopened, and feed Chronicle.

#### Decision 019E — Adaptive Workspace, Navigation, Controls & Commitment

**Status: MOSTLY SETTLED.**

The central workspace is task-adaptive: Overview presents the town/map as visual planning home, while management domains can replace the town with usable tools. The fixed global header shows **current state only**, can optionally expand to show additional current status, and always permits hover explanation / click navigation. The seven top-level domains are Mostly Settled; active domains show shallow left-rail subnavigation and deeper details in the central workspace. Escape moves outward through modal, detail, subpage, domain and Overview into the ruling chamber. Domain views initially reset their navigation state when revisited, without resetting their ongoing plan.

Management pages use breadcrumbs, small local summaries, purpose-built management surfaces, optional local selection detail, controls positioned near their variables and sparse informative charts. Numerical management typically uses **a single capacity-aware slider and an exact editable field**. Small discrete alternatives remain clickable, longer ordered selections may use snapping sliders. Undo, Reset Subpage and Reset All revert provisional planning state using the month-start baseline.

The Attention Strip, hybrid forecast, detailed Full Forecast and Pending Changes remain **accessible** within adaptive views; their *locations* may adjust. **Only the header is structurally fixed across management screens**. **The Lord's Seal appears only in Overview's main map view, always visible there**; this final placement supersedes every previous 'all screens' rule. It glows for significant concerns and gives hover details but does not require a mandatory review. Month advancement commits and resolves the state, and the next month starts with a consistent autosave. A manual save or undo after commitment is not allowed in normal roguelite gameplay.

#### Decision 019-FINAL — Consolidated Map Table & UI Architecture

**Status: SYSTEM 19 MOSTLY SETTLED (explicitly approved).** Systems 19A–19E are Mostly Settled at principle level; the UI remains subject to prototype usability tests rather than pixel-level lock-in.

- **19A:** Seven domains: Overview, People, Economy, Development, Governance, Region, Chronicle. Overview is default monthly hub; no forced checklist. Economy owns trade orders and routine taxation/treasury; Governance owns broader laws/institutions; Region owns geography, external connections/conditions and region investments. Each value has one canonical underlying planning state.
- **19B:** Hover-only non-interactive explanation, Shift+hover expanded detail when appropriate, click on underlying item navigates to management. Explicitly distinguish known, estimated and deliberately unavailable information. More advanced knowledge improves prediction and its visible presentation.
- **19C:** Configurable UI presets/categories; settings may push available information one level deeper but not delete legitimate known info or reveal locked facts. First encounter contextual tutorial in a normal scoring run; optional advance/cancellation confirmations; animation pacing settings. Profile-level settings and separate transient page state.
- **19D:** Compact Attention Strip / Planning Overview, contextual inspector, hybrid Live Forecast and expandable categorized Full Forecast, with temporary changed-row highlighting on forecast/consequences **never the header**. Consistent modal NPC event dialogues and provisional choices; unattended events receive subjective-worst Ignore outcome, not necessarily town-worst. Resolved events go to Chronicle.
- **19E:** Task-adaptive management views; shallow expanding left rail; breadcrumbs/Escape hierarchy; fast non-blocking transitions; one slider plus exact number input with limited/green-red capacity, direct discrete choices; Undo / Reset Subpage / Reset All; Pending Changes + Full Forecast rather than Review Month; irreversible Seal commitment followed by next-month autosave. **Seal ONLY on Overview's main town/map view**, always present there. Deep management pages do not display the Seal, but preserve access to attention, forecast and pending changes.

**Final interaction rules:**

> **Header = current state. Forecast = next-month predicted state. Consequences = why predictions changed. Central workspace = management. Attention = risk triage and unresolved governance. Overview's Lord's Seal = irreversible month commitment.**

**Still open only for prototype/tuning:** exact layout and spacing, accessibility, font/tooltip/animation treatment, forecast promotion/severity criteria, domain subpage naming, UI resolutions and performance. Systems 07 and 18 have since been settled at principle level (see their accepted revisions); System 20 visual principles are settled, but the exact rendering technology remains open.

---


## System 20 — Town Visualization & Modular Presentation

**Status: MOSTLY SETTLED at design-principle level (20A–20H).** Specific art style, technology, assets, resolution-dependent readability and generation algorithms remain for prototyping.

### Design role and relationship to System 19

The settlement is a visual consequence of the simulation, not a second management game. It appears within **Overview's main town/map view** on the physical Map Table. It reflects real settlement conditions and developments but does **not** expose building-by-building commands. The Lord's Seal is always visible on that Overview view, and only there (System 19 final). Menus, Attention, Pending Changes and Forecast remain the routes to management and decision information.

The player never needs to click or hover buildings, manually place ordinary houses or roads, rotate or pan the camera, or simulate individual households. No requirement to zoom or inspect structures. The wider geography and external regions belong in the Region interface. Presentation must remain decoupled from simulation rules; it reads established state, rather than inventing independent outcomes.

### 20A — Passive, modular visual foundation

**Status: MOSTLY SETTLED.** The town is a **passive living representation** with reusable modular components, rather than an interactive construction interface. A modular 3D miniature with a fixed/controlled camera was a preferred exploratory direction, but its rendering technology is **not** a settled constraint: layered 2D, pre-rendered 3D/districts, real-time 3D and hybrid implementations may be compared in prototypes. A low-cost content pipeline and deterministic consistency matter more than technical prestige.

> Final 20A correction: earlier System 19 sketches sometimes assumed buildings on the map could be clicked for deep links. That behavior is **superseded** for the visual town. Navigation remains available through established UI controls, not through individual town models.

### 20B — Hybrid growth

**Status: MOSTLY SETTLED.** Settlement appearance changes in two complementary ways:

- **Gradual organic growth:** population, development and economic conditions produce proportionate increases in residential density, roads, activity or productive landscape over many months.
- **Visible milestones:** major construction, infrastructure or institutional development can noticeably change architecture, skyline, functionality and district identity, without a mandated celebratory sequence.

Population, prosperity and commissioned development are independent inputs: two towns of identical population can look substantially different. Changes to actual settlement state are applied **at month resolution** and reflected when the next month begins; provisional planning does not pre-build houses or landmarks visually.

### 20C — Layered identity and regional variation

**Status: MOSTLY SETTLED.** Compose settlement visuals from seven broad, simulation-driven layers:

1. **Geography:** region archetype, terrain, waterways, hills, forests and usable land.
2. **Organic settlement:** housing and population represented by clusters, density and quality.
3. **Functional buildings:** visual traces of genuinely developed productive and institutional capacity.
4. **Infrastructure:** roads, bridges, sanitation/water systems, fortifications and similar projects when present.
5. **Specialization:** distinguish agriculture, mining, commerce, religion, scholarship and other accepted run identities through actual development.
6. **Prosperity and condition:** maintenance, affluence, neglect, disaster damage and recovery.
7. **Environment and activity:** season, weather, ambient activity, public order and related atmosphere.

A region archetype has **a few controlled starting layout templates**, not a single fixed map. Templates can vary river bends, settlement centers, routes and the relative positions of farming/woodland/extraction areas; controlled procedural details make runs distinct. These are **starting geography templates, not predetermined final towns**. Each run retains a persistent deterministic layout, so existing roads, town centers and major landmarks stay recognizable unless the simulation changes them. Repeated reloads must not rearrange the settlement.

Regional identity is broadly persistent (geography/materials/architectural character), whereas developed identity evolves from projects, economic activity, specialization, population, infrastructure and historical setbacks. Visual structures can show construction or damage states when economical, but there is no commitment to expensive multi-stage animation for every project.

### 20D — Representative scale and adaptive camera

**Status: MOSTLY SETTLED.** The visual town is **representative rather than one inhabitant or simulated home per rendered structure**. Growth is conveyed through outward expansion, increasing density and architectural transformation; these can overlap. Functional developments and major milestones influence the visible cityscape appropriately.

The camera uses a generally consistent view angle but **adapts framing gradually as needed to keep the entire developed town visible even in late game**. It is not a player-controlled inspection camera. More distant or less important small buildings may be visually simplified; prominent landmarks should remain recognizable. The surrounding countryside can be partially cropped to preserve whole-town readability. Development should not cause endless literal map expansion simply to represent each additional citizen.

### 20E — Ambient atmosphere and condition

**Status: MOSTLY SETTLED.** Prefer **subtle animation** rather than a continuously simulated population. Appropriate examples are chimney smoke, water flow, swaying vegetation, slow windmills, occasional ambient crowds/motion and seasonal/weather effects. Do not require routine citizen pathfinding, large numbers of moving agents or cart traffic. Animation intensity respects System 19 UI/motion preferences.

Distinguish **persistent state** (unrepaired damage, construction, infrastructure, neglect, established landmarks and districts) from **temporary atmosphere** (snow, rain, seasonal vegetation, incidental activity and context-appropriate unrest cues). Visual signs of crises must be grounded in actual game state: a fire is not portrayed unless relevant damage or an event warrants it; unrest appearance does not mechanically generate Unrest by itself. Ambient animations may run during viewing, while substantive town state changes occur at monthly boundaries.

### 20F — Natural presentation of monthly changes

**Status: MOSTLY SETTLED.** **No artificial highlights, camera-guided celebrations, forced cinematics, milestone callouts or special emphasis** around completed buildings, disasters or other visual changes. The town simply appears in its new state after month advancement. The player may notice an improvement immediately or discover it later, either is acceptable. Monthly Outcomes and Chronicle already document meaningful developments.

Automatic camera adaptation from 20D is for whole-town framing only, **not** for drawing attention to change. Natural ambient animation from 20E continues, with no transition that blocks input.

### 20G — Representative buildings and landmarks

**Status: MOSTLY SETTLED.** Use three visual classes:

- **Organic structures** (homes, sheds, small incidental shops): clusters represent housing and population; they do not need individual simulation records.
- **Ordinary functional buildings** (workshops, farms, extraction and production facilities): representative **groups or quarters** reflect actual developed capacity. For example, many simulated workshops can appear as one increasingly substantial artisan district. Exact visual building counts need not match simulated counts.
- **Major landmarks** (cathedrals, universities, exceptional public buildings, fortifications and similar projects): generally receive individually recognizable visual manifestations that affect the skyline or settlement identity.

The management system—not the drawing—is authoritative for exact capacities, workforce, building counts and condition. Representative compression is an intentional scalability feature, not an excuse to show non-existent facilities.

### 20H — Entire town and immediate productive surroundings

**Status: MOSTLY SETTLED.** The composition includes the **entire developed town** and enough of its **immediate surroundings** to convey agricultural fields, adjacent forest, river, quarry, approach roads and other locally relevant activity. It does **not** attempt to show the complete regional territory, satellite holdings or remote political geography. Nearby productive landscape changes in response to actual development and specialization; representative grouping applies outside the town as well.

### Decision 020 — Consolidated Town Visualization

**Status: SYSTEM 20 MOSTLY SETTLED.** Use a passive, compositionally modular, seeded and persistent town visualization with controlled regional templates and procedural variation. Build appearance from geography, population, developed structures, infrastructure, specialization, prosperity/condition and atmosphere. Grow organically with occasional meaningful architectural transformations, using a representative scale and an adaptive camera that always fits the complete town. Render ordinary functional capacity in grouped districts, with distinct major landmarks and immediate productive surroundings. Keep ambient animation subtle; show monthly state changes **naturally**, without artificial highlights or cinematics. Rendering technology is a later engineering/art decision. The simulation remains the sole authority over outcomes.

**Implementation/prototype questions only:** 2D/pre-rendered/real-time 3D/hybrid pipeline, asset kit sizes, generator rules and seeds, camera bounds, performance/LOD, regional art variety, weather effects, asset prioritization and exact thresholds for visible growth.

---

## System 21 — Banking, Credit & Monetary Control

**Status: MOSTLY SETTLED at design-principle level (21A–21F).** The exact loan amounts, interest structure/rates, schedules, credit formulas, institutional parameters and incident probabilities need balancing. This system extends the existing Economy, Governance, Events, AP and Region systems, not a separate financial simulator.

### 21A — Financial philosophy and scope

**Status: MOSTLY SETTLED.** Develop a **meaningful but optional** credit and financial-institution system. Successful runs must remain possible without loans or a bank. Borrowing can finance development, emergencies or temporary treasury shortfalls; larger and commercially sophisticated settlements may find it more useful, but should not be forced to borrow.

Favor a **developed financial system** (loans, lenders, reputation, institutions, political obligations and default) over either bare basic debt or a full monetary-policy simulation. **Currency issuance, inflation, complete private-deposit simulation and detailed money markets are not accepted as mandatory mechanics**. They may be reconsidered only through later explicit design. No mechanism should let the Lord create unrestricted Coin from controlled banks or repeated loan offers.

Debt is primarily the exchange of **current flexibility for future obligations and reduced freedom of choice**.

### 21B — Lenders, contracts and repayment

**Status: MOSTLY SETTLED.** Potential lender classes include private moneylenders (small, costly, early), merchant guilds (trade-linked larger credit), nobles/political patrons (finance with political influence), and banks/advanced institutions (structured loans and larger facilities). Additional institutional lenders such as religious bodies may be considered where justified by System 18; the base four classes do not require separate mechanical subsystems for every example.

Contracts clearly display:

- Borrowed principal and usable Coin received.
- Total repayment and cost, including the applicable interest/fees.
- Time to maturity and any monthly installment schedule.
- Collateral, privileges, policies, political concessions and special conditions if any.
- Consequences for lateness, default and voluntary early repayment where permitted.

Support **monthly installments** and **lump-sum repayment at maturity** as basic forms. Scheduled repayments are handled automatically at month resolution. Early repayment may be offered where the contract allows it. New credit depends on lender capacity, existing obligations, treasury conditions and the Lord's history/relationships. Default does not produce an immediate, arbitrary Game Over.

Illustrative examples (e.g. 1,000 Coin borrowed, 1,200 total, 12 monthly installments) **are not final balance values**.

### 21C — Political loans and breakable obligations

**Status: MOSTLY SETTLED.** Lenders may attach specified **political or economic concessions** to favorable financing: trade tariff exemptions, noble tax privileges, patronage, support commitments, charity funding, guaranteed market access or related policies. Such agreements have concrete disclosed terms, often lasting a stated duration, and are tracked through the established Economy/Governance systems rather than a separate politics minigame.

**Every contract may be broken deliberately.** The player is never hard-locked out of changing a policy simply because a lender required it. Instead, breaking the agreement can trigger contractual penalties, relationship loss, credit impairment, retaliation, Legitimacy/Unrest changes or events. A breach may be strategically justified but potentially disastrous.

Active obligations appear on Loans and their relevant canonical policy screens; tooltips, Pending Changes, Attention and Forecast expose the known direct costs and credible risks. Lender-specific credit limits and reputation constraints prevent infinite borrowing, but **no universal arbitrary debt ceiling** forbids a sufficiently risky special offer supported by actual lender interests. Optional refinancing and replacement credit can exist, with costs and risks.

### 21D — Creditworthiness, default, restructuring and hybrid payment priority

**Status: MOSTLY SETTLED.** Lenders respond gradually to worsening conditions: reliable repayment can improve terms; strained treasury and mounting exposure make new offers less attractive; missed obligations create penalties and lender pressure; repeated or serious nonpayment can result in default, restructuring demands, reduced access to credit and political/economic fallout. A wider financial crisis may follow multiple defaults, but no fixed 'three missed payments = defeat' rule is imposed.

Distinguish **general credit reputation** (repayment history, available funds, debt load, economic stability) and **relationships with specific lenders** (trust, patronage, betrayal and past dealings). Qualitative lender assessments such as *Trusted*, *Uncertain* or *High Risk*, supported by tooltips, are preferred to an obligatory prominent numerical credit score.

Players may seek refinancing, negotiated term extensions, higher-cost replacement debt, non-monetary political restructuring or voluntary default. Lenders need not agree to restructuring, and terms can become progressively less generous.

**Repayment is hybrid:** normal scheduled payments are automated in a predictable **configurable priority order**. When Coin is insufficient, players may intervene before month resolution to prioritize specific creditors or direct partial payments **where contracts allow**. Failing to intervene lets the known default order operate, and shortages generate their specified consequences. This must remain compatible with the month-start provisional plan, Pending Changes and Full Forecast rather than requiring a separate payment minigame each month.

### 21E — Financial institutions and variable political control

**Status: MOSTLY SETTLED.** Financial institutions emerge progressively with economic/commercial and institutional development, not only through raw population milestones. A Lord may charter, support, regulate, influence and, when conditions permit, effectively control a bank. Banks are **abstract independent or semi-independent institutions**, not player-operated teller desks or an individual depositor/transaction simulation.

Use **variable institutional control**, potentially changing during the run:

- **Independent bank:** stronger autonomy and potentially greater market/external creditor confidence; less automatically willing to support high-risk government projects.
- **Politically influenced bank:** can be steered toward preferred investments or negotiated favorable government financing, at some credibility or independence cost.
- **Lord-controlled bank:** greater direction over credit priorities, but concentrated financial risk, interference and potentially reduced market confidence.

Influence can develop through laws, appointments, ownership relationships, public assistance and other established governance methods, without requiring a fully separate management system. A bank may become a recognizable landmark (System 20). Banking can improve access to finance and broader commercial productivity/investment through transparent aggregate modifiers; **do not simulate private retail banking** in detail. Even controlled institutions face limited financing capacity and obligations; no free Coin creation.

### 21F — Financial crises, bailouts and complete bank failure

**Status: MOSTLY SETTLED.** Financial institutions may become strained from losses, excessive lending, poor conditions, political interference and events. Prefer readable underlying condition, confidence, political exposure and importance to the economy; no detailed account-by-account bank balance sheet is required.

Possible Lord responses include **financial support/bailout**, **guarantees** (potential future liabilities), **institutional reforms**, **increased control**, **negotiated restructuring** or **deliberate non-intervention**. These are expressed through existing decisions, events, policies, projects and AP as appropriate. Bailouts are **never mandatory**.

**Banks may fail completely and disappear as operating institutions.** Failure ends their financial services and can severely disrupt trade, credit supply, confidence, development and related political/economic conditions according to the bank's actual importance and the Lord's exposure. Failure is **not** an immediate automatic Game Over. Establishing a new bank later may be possible, but lost credibility and damage may persist for years. A settlement without a bank cannot suffer a fictitious bank failure merely because it reached a certain difficulty tier.

### Decision 021 — Consolidated Banking, Credit & Monetary Control

**Status: SYSTEM 21 MOSTLY SETTLED.** Banking and borrowing are optional strategic tools, not required milestones or a full monetary simulation. Lenders vary in interests and capacity; loans have transparent financial and sometimes political obligations, all voluntarily breakable for consequences. Missed payments and broken agreements cause escalating, context-specific reputational, fiscal and political problems rather than an arbitrary game-over threshold. Automatic scheduled repayments use a configurable priority, with optional manual redistribution/partial payments during shortages. General credit reputation and lender-specific relationships govern offers and restructuring. Institutions can be independent, influenced or controlled, and may enter crisis or **fail completely**; rescue is a strategic choice, not a forced obligation. Preserve integration with Economy, Governance, Attention, Forecast, Events, the monthly plan and the roguelite commitment rules.

**Balance/prototype questions:** specific loan sources and unlocks; rates, installment maths, penalties and interest compounding; lender lending-capacity model; interaction with insolvency and revenue; UI details; nonfinancial promises and breach severity; bank confidence and contagion model; rescue pricing and credit-recovery times. **Monetary issuance and inflation remain outside the accepted initial scope.**

---

# Parked Future Systems

Systems 20 and 21 have been designed and settled above. System 22 is mostly settled at principle level; System 23 remains deferred.

## System 22 — Warfare, Armies & Regional Politics

**Status: MOSTLY SETTLED at principle level (22A–22K).** The initial 22A alternatives are historical; the following records the later owner-approved boundaries. This does not commit every detailed proposal to implementation.

### Accepted System 22A–22K consolidation

- **22A — Scope:** Warfare is strategic, resolved in the monthly simulation rather than tactical battles. Peaceful development remains possible. Losing external influence is a setback; losing control of the main town definitively ends the run, with the defeat presented in the next chamber sequence.
- **22B — Workforce:** Two military categories: professional soldiers are trained specialists, more expensive, and cannot work other professions without retraining; militia are normal workers or other specialists assigned to combat, not a separate levy category. Both can participate in offensive and defensive operations; mobilized workers are unavailable for civilian work.
- **22C–D — Internal security and loyalty:** Military numbers matter during peace: continuous presence indirectly reduces crime/unrest and can provide emergency-response capacity. Active event responses may provide further outcomes without tactical micromanagement. Force does not solve underlying grievances; repression can undermine Legitimacy. Militia share public Unrest and are more susceptible to coups; professionals are more susceptible to desertion tied to pay and potentially Legitimacy.
- **22E–F — Armies and orders:** Multiple armies may operate concurrently. Assign objectives, not monthly movement steps; the simulation handles travel and logistics. Persistent retreat orders (cautious, balanced, hold at all costs) avoid micromanagement. Battle outcome, intelligence and exact logistics rules are development details.
- **22G — Defense:** Loss of the main town is absolute defeat. Fortifications reuse normal development projects; sieges may persist across months and interact with existing economy and supply. No forced minimum siege duration or tactical layer is established.
- **22H — Regional actors:** Neighboring powers may pursue wars, alliances and territorial changes independently through lightweight background politics, rather than individually simulated economies and armies.
- **22I–J — Tributaries:** Basic tributary relationships are sufficient; no additional managed town, annexation/vassal administration system or permanent occupation requirement. Lack of military presence increases rebellion risk. Tribute demands are adjustable and can trade income for loyalty; lower tribute demands can reduce incentives to rebel without guaranteeing obedience. Routine enforcement is abstract.
- **22K — Peace:** The Lord may propose peace at any point in war; acceptance is not guaranteed. Tribute, reparations, concessions or withdrawal of regional influence can preserve the main town. Losing the main town itself ends the run.

Exact unit catalogue, recruitment costs, combat and siege calculations, diplomatic simulation, tribute amounts and other detailed rules remain for later feature packets.

Potential topics include levies/professional forces, military upkeep, fortifications, raids, terrain, logistics, alliances, neighboring powers, tribute, sanctions and politically consequential warfare. Keep the Lord focused on governing a settlement; do not silently add a full tactical game or mandatory grand-strategy conquest.

## System 23 — Timed / Pressure Mode

**Status: DEFERRED.** The owner explicitly postponed evaluation until the game is nearly finished, when inclusion in the base game, an optional mode, or omission can be decided.

Optional future mode where months may advance automatically after a limited real-time planning window.

This would be separate from normal untimed play and only implemented if testing shows it is fun.

Potentially supports separate scoring, achievements, and records.


# Continuation Point

**Base-decision review complete at principle level through System 22.** The original 22A checkpoint is superseded by the accepted 22A–22K decisions, the later System 07 and 18 reviews, and the December 21 resource-allocation and pilgrimage choices. No playable build exists. System 23 is deferred.

Resume with [the approved development roadmap](DEVELOPMENT_ROADMAP.md). Detail only the features needed for the next approved milestone; treat all other catalogues, formulas, presentation assets and optional examples as backlog, not promises. Do not infer a technology stack or begin implementation without the appropriate scope decision.

Preserve final System 19 rules: fixed header with current state only; attention/forecast accessible in deep pages; **Lord's Seal only on Overview main map view**; hierarchical Escape; one slider with green available/red unavailable track and exact number input; Undo/Reset controls; no Review Month or manual Save; autosave next-month state after irreversible Seal and reload saved current-month beginning on quitting planning.

Preserve System 20's **noninteractive representative town** and natural no-highlight/no-cinematic growth presentation. The entire built-up town stays visible via adaptive camera; immediate surrounding fields, forests, roads, rivers and extraction areas may be represented, not the entire Region. Exact rendering technology remains open.

Preserve System 21's optional finance model: always-breakable loans/political contracts, hybrid payment priorities, lender reputation, banks with variable independence/control and possible complete failure. No full currency/inflation simulation is accepted.

**Trello roadmap is secondary and should be updated only when the user explicitly requests it.** The user requested an update at this System 21 checkpoint. Do not silently synchronize on later design turns.

This is the authoritative Towngame rolling document. Future snapshots should retain all earlier decisions, superseding revisions, statuses, unresolved issues and historical design context.

# Accepted Revisions After M1

## Accepted revision — Calendar, seasons and run pacing (P6)

**Status: Accepted (owner-approved P6 packet, 2026-12-24).** Refines Decision 001 without superseding it. Numbers are provisional; packet rules and fixtures live in [P6 seasonal survival](P6_SEASONAL_SURVIVAL.md).

- **Calendar.** Named Gregorian-style months January–December. Temperate European seasons: spring March–May, summer June–August, autumn September–November, winter December–February. The calendar year rolls at January. A normal run starts in **March 1250** and has no hard end date. The run's own month count stays independent of the date for all existing arithmetic, projects, objectives and save tokens.
- **Variable seasons.** Each month has a severity (`mild`, `normal`, `severe`) inside its season's outlook (`mild`, `typical`, `harsh`), so two winters need not behave identically. Seasons and severity change food produced per worker and heating demand, not the number of workers. Other systemic modifiers named in Decision 001 stay future work.
- **Information.** The current month's weather and effects are known exactly before planning and are part of the exact forecast. Planning, reloading and retrying never change them. Future months show only a broad outlook for the next season, never precise values. Later Legacy, research or specialist unlocks may tier even the broad outlook; that tiering is deferred and not yet designed.
- **Pacing targets for M2 full-run balancing (soft, not deadlines).** Novice 2–3 years (24–36 turns); experienced 4–6 years (48–72); maxed-Legacy expert 8–10 years (96–120); exceptional runs 12+ years.
- **Not yet included.** P6 has no automatic collapse, scoring, Legacy or progression. Decision 007, Decision 010 and System 16 remain the homes for those rules.

## Accepted revision — Unrest, Legitimacy and monthly overthrow (P7)

**Status: Accepted (owner-approved P7 packet, "Okay lets do p7", 2026-12-24 22:50:44 CET).** Gives Decision 007 a first provisional formula without superseding its principles. Every number is provisional and to be tuned in play. The packet rules, tables and fixtures are in [P7 political stability](P7_POLITICAL_STABILITY.md).

- **Two values.** Unrest and Legitimacy are separate integers from 0 to 100, not inverses. The political state (Stable, Strained, Unstable, Volatile, Near collapse) is a description derived from Unrest, not a third value. There is no Morale and there are no direct Unrest controls.
- **Proportional hardship.** The pressure target is weighted from the month's actual unmet fractions: food 100, heating 70, overcrowded housing 55. It is amplified by 15 % for each earlier consecutive hardship month, up to six; only a fully met month resets the streak. Unrest moves toward the target by at most +10 or −6 a month, so recovery is gradual and partial recovery is possible while some need is still unmet. Legitimacy does not raise the target.
- **Long-term trust.** Legitimacy +1 in a fully supplied month without diversion. Recurring hardship from its second month erodes 1–4 by severity. A deliberate override that actually diverts household supplies costs 3 at once; the flag alone costs nothing.
- **Overthrow.** After the month resolves, at Seal only: risk is exactly 0 whenever the resulting Unrest is below 80, regardless of Legitimacy. From 80, a steep piecewise-linear curve (59, 130, 350, 1 000, 1 700, 3 000 and 5 000 bp at Unrest 80, 85, 90, 95, 97, 99 and 100) is scaled by (400 − 3 × Legitimacy) / 400, capped at 50 %. The anchors are 0.50 % at 80/20, 30 % at 99/0 and 50 % at 100/0. Each actual Seal makes one unbiased roll from a separate, saved, simulation-owned stream, also at zero risk. Forecasts never draw, and there is no surprise during planning. The owner confirmed that a crisis carries an unavoidable chance of overthrow.
- **Challenge.** The Political crisis (Unrest 92, Legitimacy 25) asks for three consecutive safe (Unrest below 80), fully supplied months. Unsafe or short months reset the count; only an actual overthrow ends the attempt.
- **Not yet included.** Events, factions, causes of revolt, policies, taxation, suppression, scoring, Legacy and ending presentation remain with Decision 007, System 13 and System 16. The seed may vary with future Legacy runs; P7 uses one fixed provisional seed.

## Accepted revision — crises and gradual world pressure (P8)

Owner approved 2026-12-25: time pressure plus existing vulnerabilities, gradual monthly escalation, drought/storms/epidemic, response through existing mechanics, known active effects and approximate duration. World pressure does not directly cause Unrest or global production penalties. Events become known before planning, are deterministic and saved, and do not reroll on reopen. Stock reserves and ordinary reassignment remain meaningful. Detailed expectations, scale pressure, Legacy information tiers and expanded event catalogue remain later work. [P8 packet rules and provisional tuning](P8_CRISES_ESCALATION.md).

## Accepted revision — governing policies (P9)

**Status: Accepted (owner-approved P9 packet, 2026-12-25 02:10 CET).** Gives Decision 013's routine policies and policy history a first provisional form without superseding it. Every number is provisional. [P9 packet rules, fixture and routes](P9_GOVERNING_POLICIES.md).

- **Routine policies.** Three free, discrete families on a Governance tab: taxation (five stances), rationing (three) and immigration (three). Defaults are Normal, Full and Controlled. A change applies to the month it is sealed in and commits only at Seal. Each family has its own three-month cooldown, so several families may change together. The forecast is exact for the planned policies.
- **Effects through underlying causes.** Taxation sets the monthly Coin (1/2/3/5/7) and scales the household food and heating top-up need (80–120 %). Rationing caps food provision at 100/75/50 % of the true need; withheld food stays in store but counts as unmet in hardship, migration and politics. Immigration caps monthly newcomers at 0/3/6 into spare homes and leaves emigration unchanged. No policy is a direct Unrest or Legitimacy control.
- **Expectations and transition shock.** Taxes and food support keep separate expectations that adapt one twelfth of a stance step per month, so one step is absorbed in about a year. A worsening also adds a shock of 6 per step (capped at 24) that fades by 2 a month, and improvements remove it step by step. The grievance, gap/3 plus shock, raises the P7 pressure target alongside actual hardship (capped at 100). The P7 inertia, the zero risk below 80 and the single roll are unchanged. Immigration has no shock. Removing support people are used to therefore hurts more than never giving it, as Decision 013 requires.
- **Not yet included.** Laws and reforms (AP), emergency decrees, labor, public order, welfare and religion policies, factions, scoring and Legacy remain with Decision 013, System 16 and later packets.

## Accepted revision — Chronicle and monthly score (P10)

**Status: Accepted (owner-approved P10 packet, 2026-12-25 12:55 CET).** Gives Decision 010's monthly score and System 19's Chronicle a first provisional form without superseding them. The formula is provisional. [P10 packet rules, fixture and routes](P10_CHRONICLE_SCORING.md).

- **Monthly score.** Only sealed, survived months score: (opening residents + completed permanent job places from buildings) × the lowest of food, heating and homes coverage × (100 % + world pressure %, at most 2×). There is no Unrest, Legitimacy, crisis-severity or shortage multiplier, so misery is never rewarded, and real shortages lower the score. An overthrown month scores 0, and every earlier point is kept. The forecast shows a contingent estimate; nothing scores before the Seal.
- **Run end and records.** A Normal run has no end date and ends only by an actual overthrow, which records one immutable final summary. Voluntary abandonment needs explicit confirmation and earns no record or reward. Closing or Back never abandons. The fixed Score challenge (150 points in three months from the P9 Governance opening) is practice only and never enters the records.
- **Chronicle.** One saved row per sealed month of the current run, with its actual resources, needs, policies, crises, projects, people, politics and score; important events are highlighted, and the history stays readable after a run ends.
- **Not yet included.** Legacy Points and their spending, achievements, Ambitions, difficulty selection and Challenge Tiers, crisis scoring and 3D remain with Decision 010, Decision 011, Decision 016 and P11 or later.

## Accepted revision — Legacy Points and talents (P11)

**Status: Accepted (owner-approved P11 packet, 2026-12-25 16:20 CET).** Gives Decision 010's score-to-Legacy conversion, Decision 011's permanent talents and System 16's linear conversion with escalating prices a first, minimum form, completing the minimum M2 roguelite loop. It supersedes nothing. Numbers are provisional, not balance. [P11 packet rules, challenge and routes](P11_LEGACY_PROGRESSION.md).

- **Award.** An actual overthrow of a Normal run awards floor(final surviving score / 100) Legacy Points exactly once, zero included and with no minimum. Abandonment (explicit, confirmed) forfeits. Closing or Back never abandons. Earlier P10 records, archives and every scenario award nothing, and nothing is imported.
- **Talents.** Four permanent ranked talents with five ranks each, costing 5, 10, 20, 40 and 80 LP: Food, Wood and Stone production +1 % per rank, and Preparedness +5 starting Food per rank. Production bonuses apply only to the month's job output after season and crises, in exact fixed point with the remainder carried per resource and run. Background flows and household use are never scaled. Purchases happen only between runs and apply automatically to every later run. A running run keeps the ranks it started with. There is no refund, respec or loadout.
- **Profiles.** A fresh real profile starts at 0 LP. Practice has its own profile, records and award, purchase and start mechanics, and never touches the real profile.
- **Navigation.** One flat Challenges menu replaces the per-update archive chain as the player's way into every earlier challenge, and a flat Archive holds the earlier Normal settlements. Each opens directly in its unchanged scene and save, and Back returns to that menu.
- **Not yet included.** Ambitions, achievements, major unlocks, difficulty selection and Challenge Tiers, a deep talent constellation, keystones, AP or world-pressure talents, new art and progression balancing remain with Decision 010, Decision 011, Decision 016 and later packets.

## Accepted revision — balance pass (P12)

**Status: Accepted (owner-approved pre-M3 balance decisions 1–8, 2026-12-26).** A versioned rule set for new P12 runs only; every P1–P11 rule, save and challenge keeps its own rules. It supersedes, for P12 runs, the P9 flat tax Coin, the P3/P4 one-home vacancy target, the P8 crisis coefficients and the P10 monthly linear score (see the design index supersede log). Numbers are provisional and calibrated in play. [P12 packet rules, coefficients and calibration](P12_BALANCE.md).

- **Systemic pressure.** No arbitrary Unrest, escalation or timed end, no maintenance and no spoilage. Food, Stone and Wood have finite, visible storage that Granaries and Stockyards expand by construction; a month uses all it has before anything above capacity is lost at closing, and the loss is quantified in the forecast and report. Coin has no cap.
- **Expansion.** A Logging camp joins the Farm and Quarry. Costs rise gradually per built or open building of the same kind, are shown up front and locked at commission; there is no count limit. One action point per commission, priorities and no refund stay.
- **Housing and immigration.** Homes follow the current immigration limit (0/3/6 openings), at most two a month, from healthy free adults and materials in the existing priority order; Closed only repairs overcrowding. Newcomers still need fully supplied households and real spare homes.
- **Cover for the sick.** During an epidemic the plan may assign healthy free adults as temporary cover to jobs, projects and a same-month commission, never above the sick or the places; standing assignments persist and cover returns to the free adults after the month.
- **Taxes.** Revenue comes from adults who actually work plus a smaller share from healthy adults who do not; the sick pay nothing. Five stances; the top-up burden and transition shock stay; High and Very high add a lasting pressure burden, Very high also erodes Legitimacy; the risk stays exactly 0 below Unrest 80.
- **Crises.** Rare in the first year, regular by years 3–4, frequent, harsher and overlapping from year 5, through the same draw protocol; small stable towns remain valid.
- **Score and Legacy.** One-time milestones for sustained residents and actually staffed production places, plus diminishing, bounded survival rewards; only survived months score, only an actual defeat earns Legacy Points (floor(score / 100)) in a separate P12 profile; abandonment forfeits; practice is isolated. Target: a good first run of roughly 5–9 LP, with no guaranteed grant.
- **Versioning.** A fresh P12 Normal with its own saves, records and profile; the P11 settlement and profile stay in the Archive unchanged; one flat Challenges menu adds a P12 economy challenge; one APK with Debug.

## Accepted revision — Regional Market (P13)

**Status: Accepted (owner-approved P13 packet, 2026-12-27 02:18 CET).** The first implemented slice of Decision 015 for new P13 runs only; P13 is the P12 rule set plus trade, and every P1–P12 rule, save and challenge keeps its own rules. It supersedes nothing. Numbers are provisional. [P13 packet rules, coefficients and the Trade challenge](P13_REGIONAL_MARKET.md).

- **Standing orders.** One order per Food, Wood and Stone: Off, Import toward a reserve or Export above it, with a monthly limit, High/Normal/Low priority and an optional price cap or floor. Never both sides of one good; free edits; the orders persist like other standing choices.
- **Quotes and capacity.** Visible monthly buy and sell quotes and finite supply and demand per good, fixed for the open month by the season, drought (Food) or storms (Wood) and bounded, decaying momentum from sustained trade; buy always above sell; no draw. One shared trade capacity for all imports and exports, raised by a repeatable Market building (rising locked cost, no maintenance) from the month after completion.
- **Order of the month.** Imports after production and overrides, before households, toward the reserve above the protected household claim (ration cap and override respected), paid only from opening Coin left after the commission's up-front Coin; imports never pay a commission. Exports after every local use, only true surplus above the reserve and never a good households lack that month. Integer Coin, no lending, the store cap last.
- **Deferred.** Contracts, geography, regional investment, information uncertainty beyond the open month, research and new production chains.
- **Versioning.** A fresh P13 Normal and a short Trade practice challenge with their own saves, records and profile; P12 Normal joins the Archive; one consolidated Challenges menu; one APK with Debug.

## Accepted revision — Production and Market upgrades (P14)

**Status: Accepted (owner-approved P14 packet, 2026-12-27 17:14:50 CET).** One processing chain and one building upgrade for new P14 runs only; P14 is the P13 rule set plus Planks, the Sawmill and the Market upgrade, and every P1–P13 rule, save and challenge keeps its own rules. It supersedes nothing (the "new production chains" deferred by the P13 revision gain exactly this one chain). Numbers are provisional. [P14 packet rules, coefficients and the Production challenge](P14_PRODUCTION_MARKET_UPGRADES.md).

- **Planks.** A separate stored good with its own finite store (Stockyards add room); no spoilage, no feeding or heating, initial stock zero; no change to any existing store or quantity.
- **Sawmill.** A repeatable project (rising locked cost, completion next month) opening persistent Sawmill places; workers are a standing job inside the exact workforce (sickness, manual cover, proportional shrink), never filled automatically. Throughput is linear in healthy workers; 1 Wood → 1 Plank, no extra draw.
- **Order of the month.** Milling after imports and every household, home and project step, before exports: never while heating is short, always above a persistent Wood reserve that later Wood exports also keep, bounded by healthy labour, input and Plank room. New Planks can be sold that month and built with from the next; forecast milling and imports never fund a commission.
- **Plank trade.** One more standing order in the shared trade capacity, with a locked monthly quote above Wood's and buy always above sell.
- **Market upgrade.** At most one per finished Market (finished plus queued), paid in Planks and Coin; cancel frees the Market with no refund; +trade capacity from the month after completion. No other building upgrades.
- **Versioning.** A fresh P14 Normal and a short Production practice challenge with their own saves, records and profile; P13 Normal joins the Archive; one consolidated Challenges menu; one APK with Debug.

## Accepted revision — Starting geography (P16)

**Status: Accepted (owner-approved P16 packet, 2026-12-28 01:51:44 CET).** The first implemented slice of Decision 017 for new P16 runs only; P16 is the P15 rule set plus one fixed starting region per run, and every P1–P15 rule, save and challenge keeps its own rules. It supersedes nothing; the rest of Decision 017 (infrastructure and connection costs, remnants, Region Challenge Bonuses, Ambitions, manual selection, depletion, specialization) stays open. Numbers are provisional. [P16 packet rules, coefficients and the Timber Road challenge](P16_STARTING_GEOGRAPHY.md).

- **Region.** Three archetypes (Fertile plains, Wooded uplands, River crossroads), each with two compatible traits that carry one advantage and one drawback. Drawn once per run from its own seeded stream (no monthly draw), random by default with full reward, revealed before the first month, fixed for the run; no reroll or manual choice. A new region only comes with a new run (the existing abandonment rule).
- **Effects.** Bounded production % on healthy job output with an exact integer carry; shared trade capacity % and per-good import and export availability %; crisis severity % on the harm only (never schedule, duration or World Pressure). Unrelated values stay exactly 100; prices, reserves, limits, Coin and household rules are unchanged.
- **Score.** No regional score or Legacy bonus; the multiplier stays World Pressure only.
- **Versioning.** A fresh P16 Normal and a short Timber Road practice challenge with their own saves, records and profile; P15 Normal joins the Archive; one consolidated Challenges menu; one APK with Debug.

## Accepted revision - Milestone cards (P17)

**Status: Accepted design scope (owner-approved 2026-12-28 17:30:30 CET; implementation verified in full regression and owner accepted Charter Year and Debug MATCH 2026-12-28).** This revision supersedes Decision 003's AP-funded projects, section 3 Projects and P4 construction, and Decision 014/P15's research commissions and scholar jobs **for P17 and subsequent new runs only**. All previous versions retain their original rules, saves, challenges and records. See [P17 Milestone Cards](P17_MILESTONE_CARDS.md).

- **Unified progression.** One opening choice after fixed geography revelation, then highest-ever population milestones starting ten residents apart and gradually widening (provisional coefficients in the packet). Each persisted offer has three distinct eligible cards, choose exactly one free, immediate reward: one actual building, one applicable upgrade, one permanent technology, or advancement of future card options. No new purchases, construction queues, manual project workers or research progression. Automatic household housing still consumes materials and idle workers; cards can improve it. AP is hidden until meaningful future interventions.
- **Tiers and affinity.** Common, Advanced, Exceptional become available at population gates with weighted rarity. Every offer contains a useful basic infrastructure choice. Region and previous selections moderately weight affinities but do not lock identity or exclude other routes; formal Primary Specialization from Decision 012 follows a later packet. No new score bonuses. Rarity and reroll cards may improve future odds/options without bypassing tier gates.
- **Progress and safety.** Resolve opening and queued milestone choices in order before the next Seal. Rewards use peak population and cannot repeat after population loss/recovery, nor be earned on defeat. Independent deterministic card stream, persisted hand, reroll budget and claims, atomic choice/reroll generations, stale requests refused. One starting reroll, extra through cards/Legacy; reload and pre-first-Seal abandonment cannot reroll.
- **Legacy and economy.** Three Progression talents (shorter intervals, starting rerolls, higher eligible tier odds) accompany four previous talents. Real Normal runs earn LP only on defeat; independent practice earns none. Preserve P16 geography, existing resource production, household needs, housing, trade, crises, governance and score foundations without new maintenance. Coefficients remain provisional and playtest-calibrated.
- **Versioning.** Fresh P17 Normal, P17 profile, Charter Year focused practice; P16 Normal archived and older challenges remain grouped. Windows and one landscape ARM64 APK with Debug.


## Accepted design revision - Primary settlement specialization (P18)

**Status:** owner-approved scope 2026-12-28 21:34 CET; implementation under verification, physical gate pending. This is the first implemented slice of Decision 012 using P17 milestone cards. [P18 packet rules and provisional card catalogue](P18_SPECIALIZATION.md).

- Four primary identities: Agricultural, Forestry, Mining, Trading-Crafting. Preparedness and civic continue as secondary non-primary affinities; Scholarship and Religion await relevant systems.
- Selected cards alone grant exactly one printed affinity point; geography influences draw weighting but not recognition. First economic affinity to four locks the town's Primary permanently. Warn at three and on the locking card before it is claimed. Other affinities stay open. Tiers at 4/7/10, not passive bonuses; each new tier opens its exclusive card and guarantees it in the next eligible offer, including rerolls; if the population gate is not met, carry the promise. After resolution, ordinary weighted availability.
- Twelve exclusive and six single-use hybrid rewards enter the same three-card choice loop. Hybrid is eligible when either constituent is Primary and the other reaches three points. One printed affinity per hybrid; no second primary class. All benefits require selecting the card; no passive or mandatory paired penalties, no score bonuses. Existing P17 basic guarantee, free immediate choices, saved deterministic rerolls, automatic housing, and economy retained.
- P18 dedicated profile/save/records, P17 Normal and older challenges archived with original rules. Practice Guild Charter uses a deterministic verified prepared settlement to demonstrate recognition, tier II, hybrid eligibility and meaningful non-lock alternative. Visible identity badge, tier progress, explicit warnings and Chronicle recognition events. Android and Windows support; final physical acceptance remains separate.
