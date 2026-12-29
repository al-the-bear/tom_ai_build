<!-- docspec: requirements-specification/1.29 -->
<!-- markdownlint-disable MD024 -->
# <!--[RSP]--> <a id="RSP"></a> Requirements Specification

## <!--[FR]--> <a id="FR"></a> Functional Requirements (FR)

[Also in [SBP FR](meridian_order_management.tomspecs.md#FR), held here]{.linked}

### <!--[FRE-REQU-LST]--> <a id="FRE-REQU-LST"></a> Requirements

#### <!--[FRE-REQU-ORDER-CAPTURE]--> <a id="FRE-REQU-ORDER-CAPTURE"></a> FR-01 — Capture orders from EDI and REST channels

[Also in [SBP FRE-REQU-ORDER-CAPTURE](meridian_order_management.tomspecs.md#FRE-REQU-ORDER-CAPTURE), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| Status | approved |

##### <!--[FRED]--> <a id="FRE-REQU-ORDER-CAPTURE/FRED"></a> Details

| TomSpecField | Value |
| --- | --- |
| Category | Order Capture |

Description: The system must accept orders from the wholesale EDI adapter and the public REST order API, translating both into a single internal order-capture command so downstream processing is channel-agnostic.

##### <!--[FREP]--> <a id="FRE-REQU-ORDER-CAPTURE/FREP"></a> Priority

| TomSpecField | Value |
| --- | --- |
| Priority | must |
| BusinessValue | high |
| Effort | M |
| RiskLevel | medium |

##### <!--[FRES]--> <a id="FRE-REQU-ORDER-CAPTURE/FRES"></a> Source

| TomSpecField | Value |
| --- | --- |
| RequestDate | 2026-04-02 |

Source: VP Operations

Rationale: Both channels must feed the same lifecycle to retire re-keying.

##### <!--[FREV]--> <a id="FRE-REQU-ORDER-CAPTURE/FREV"></a> Verification

| TomSpecField | Value |
| --- | --- |
| CustomerSatisfaction | 5 |
| CustomerDissatisfaction | 1 |

##### <!--[RAC]--> <a id="FRE-REQU-ORDER-CAPTURE/RAC"></a> Acceptance Criteria

###### <!--[ACE-CRIT-LST]--> <a id="FRE-REQU-ORDER-CAPTURE/RAC/ACE-CRIT-LST"></a> Criteria

::: {.records}

| Id | Title | Given | When | Then | VerificationMethod | TestType | Priority | Status |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| <a id="FRE-REQU-ORDER-CAPTURE/RAC/ACE-CRIT-1"></a>ACE-CRIT-1 | FR-01-AC-1 — EDI order accepted | a well-formed EDI 850 purchase order | the EDI adapter submits it to the capture API | an Order is created in state Captured and a domain event is emitted | Automated test | Integration | critical | Draft |
| <a id="FRE-REQU-ORDER-CAPTURE/RAC/ACE-CRIT-2"></a>ACE-CRIT-2 | FR-01-AC-2 — REST order accepted | a valid REST order payload from an authenticated partner | POST /orders is called | an Order is created in state Captured with the same shape as EDI | Automated test | Integration | critical | Draft |

:::

##### <!--[RT]--> <a id="FRE-REQU-ORDER-CAPTURE/RT"></a> Traceability

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="FRE-REQU-ORDER-CAPTURE/RT/RETRAR"></a>RETRAR | RelatedScreens | [SCREN-ITEM-SCR-01](meridian_order_management.xds.tomspecs.md#SCREN-ITEM-SCR-01) |

#### <!--[FRE-REQU-SYNC-PRICING]--> <a id="FRE-REQU-SYNC-PRICING"></a> FR-02 — Price orders synchronously at capture time

[Also in [SBP FRE-REQU-SYNC-PRICING](meridian_order_management.tomspecs.md#FRE-REQU-SYNC-PRICING), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| Status | approved |

##### <!--[FRED]--> <a id="FRE-REQU-SYNC-PRICING/FRED"></a> Details

| TomSpecField | Value |
| --- | --- |
| Category | Pricing |

Description: Pricing must be computed synchronously during order processing and the resulting unit price snapshotted onto each order line, eliminating the nightly batch and making historical orders reproducible.

##### <!--[FREP]--> <a id="FRE-REQU-SYNC-PRICING/FREP"></a> Priority

| TomSpecField | Value |
| --- | --- |
| Priority | must |
| BusinessValue | high |
| Effort | M |
| RiskLevel | medium |

##### <!--[RAC]--> <a id="FRE-REQU-SYNC-PRICING/RAC"></a> Acceptance Criteria

###### <!--[ACE-CRIT-LST]--> <a id="FRE-REQU-SYNC-PRICING/RAC/ACE-CRIT-LST"></a> Criteria

::: {.records}

| Id | Title | Given | When | Then | VerificationMethod | TestType | Priority | Status |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| <a id="FRE-REQU-SYNC-PRICING/RAC/ACE-CRIT-1"></a>ACE-CRIT-1 | FR-02-AC-1 — Price snapshotted onto line | an order with two lines | the order is priced | each line stores the resolved unit price as of the pricing timestamp | Automated test | Integration | critical | Draft |

:::

#### <!--[FRE-REQU-STOCK-RESERVATION]--> <a id="FRE-REQU-STOCK-RESERVATION"></a> FR-03 — Reserve stock before confirmation

[Also in [SBP FRE-REQU-STOCK-RESERVATION](meridian_order_management.tomspecs.md#FRE-REQU-STOCK-RESERVATION), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| Status | approved |

##### <!--[FRED]--> <a id="FRE-REQU-STOCK-RESERVATION/FRED"></a> Details

| TomSpecField | Value |
| --- | --- |
| Category | Fulfilment |

Description: Before an order is confirmed the system must reserve stock for every line; insufficient stock places the affected line on Hold rather than failing the whole order.

##### <!--[FREP]--> <a id="FRE-REQU-STOCK-RESERVATION/FREP"></a> Priority

| TomSpecField | Value |
| --- | --- |
| Priority | must |
| BusinessValue | high |
| Effort | L |
| RiskLevel | high |

##### <!--[RAC]--> <a id="FRE-REQU-STOCK-RESERVATION/RAC"></a> Acceptance Criteria

###### <!--[ACE-CRIT-LST]--> <a id="FRE-REQU-STOCK-RESERVATION/RAC/ACE-CRIT-LST"></a> Criteria

::: {.records}

| Id | Title | Given | When | Then | VerificationMethod | TestType | Priority | Status |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| <a id="FRE-REQU-STOCK-RESERVATION/RAC/ACE-CRIT-1"></a>ACE-CRIT-1 | FR-03-AC-1 — Stock reserved when available | an order whose lines all have sufficient stock on hand | the order is submitted for confirmation | every line reserves its quantity and the order is eligible to confirm | Automated test | Integration | critical | Draft |
| <a id="FRE-REQU-STOCK-RESERVATION/RAC/ACE-CRIT-2"></a>ACE-CRIT-2 | FR-03-AC-2 — Short line placed on Hold | an order with one line whose demand exceeds available stock | reservation runs before confirmation | only the short line is placed on Hold while the remaining lines reserve normally | Automated test | Integration | critical | Draft |

:::

#### <!--[FRE-REQU-CONFIRM-SLA]--> <a id="FRE-REQU-CONFIRM-SLA"></a> FR-04 — Confirm orders within five minutes

[Also in [SBP FRE-REQU-CONFIRM-SLA](meridian_order_management.tomspecs.md#FRE-REQU-CONFIRM-SLA), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| Status | approved |

##### <!--[FRED]--> <a id="FRE-REQU-CONFIRM-SLA/FRED"></a> Details

| TomSpecField | Value |
| --- | --- |
| Category | Order Lifecycle |

Description: An order that passes validation, pricing, and reservation must reach state Confirmed within five minutes of capture, with the confirmation communicated on the operations work list and the public tracking page.

##### <!--[FREP]--> <a id="FRE-REQU-CONFIRM-SLA/FREP"></a> Priority

| TomSpecField | Value |
| --- | --- |
| Priority | must |
| BusinessValue | high |
| Effort | M |
| RiskLevel | medium |

##### <!--[RAC]--> <a id="FRE-REQU-CONFIRM-SLA/RAC"></a> Acceptance Criteria

###### <!--[ACE-CRIT-LST]--> <a id="FRE-REQU-CONFIRM-SLA/RAC/ACE-CRIT-LST"></a> Criteria

::: {.records}

| Id | Title | Given | When | Then | VerificationMethod | TestType | Priority | Status |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| <a id="FRE-REQU-CONFIRM-SLA/RAC/ACE-CRIT-1"></a>ACE-CRIT-1 | FR-04-AC-1 — Order confirmed within budget | a captured order that passes validation, pricing, and reservation | the lifecycle processes it under normal load | the order reaches state Confirmed within five minutes of capture | Automated test | Integration | critical | Draft |
| <a id="FRE-REQU-CONFIRM-SLA/RAC/ACE-CRIT-2"></a>ACE-CRIT-2 | FR-04-AC-2 — Confirmation surfaced to operations and tracking | an order that has just reached state Confirmed | the confirmation event is published | the order appears as Confirmed on the operations work list and the public tracking page | Automated test | Integration | critical | Draft |

:::

##### <!--[RT]--> <a id="FRE-REQU-CONFIRM-SLA/RT"></a> Traceability

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="FRE-REQU-CONFIRM-SLA/RT/RETRAR"></a>RETRAR | RelatedScreens | [SCREN-ITEM-SCR-01](meridian_order_management.xds.tomspecs.md#SCREN-ITEM-SCR-01) |

#### <!--[FRE-REQU-AMEND-CANCEL]--> <a id="FRE-REQU-AMEND-CANCEL"></a> FR-05 — Amend or cancel an order before dispatch

[Also in [SBP FRE-REQU-AMEND-CANCEL](meridian_order_management.tomspecs.md#FRE-REQU-AMEND-CANCEL), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| Status | approved |

##### <!--[FRED]--> <a id="FRE-REQU-AMEND-CANCEL/FRED"></a> Details

| TomSpecField | Value |
| --- | --- |
| Category | Order Amendment |

Description: Until an order is dispatched, a clerk must be able to amend line quantities and cancel lines or the whole order; each amendment re-runs pricing and reservation for the affected lines and is fully audited.

##### <!--[FREP]--> <a id="FRE-REQU-AMEND-CANCEL/FREP"></a> Priority

| TomSpecField | Value |
| --- | --- |
| Priority | should |
| BusinessValue | medium |
| Effort | M |
| RiskLevel | medium |

##### <!--[RAC]--> <a id="FRE-REQU-AMEND-CANCEL/RAC"></a> Acceptance Criteria

###### <!--[ACE-CRIT-LST]--> <a id="FRE-REQU-AMEND-CANCEL/RAC/ACE-CRIT-LST"></a> Criteria

::: {.records}

| Id | Title | Given | When | Then | VerificationMethod | TestType | Priority | Status |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| <a id="FRE-REQU-AMEND-CANCEL/RAC/ACE-CRIT-1"></a>ACE-CRIT-1 | FR-05-AC-1 — Amendment re-runs pricing and reservation | a confirmed order that has not yet dispatched | a clerk changes a line quantity | pricing and reservation re-run for the affected line and the change is written to the audit trail | Automated test | Integration | critical | Draft |
| <a id="FRE-REQU-AMEND-CANCEL/RAC/ACE-CRIT-2"></a>ACE-CRIT-2 | FR-05-AC-2 — Cancellation blocked after dispatch | an order that has already dispatched | a clerk attempts to cancel it | the cancellation is rejected and the rejection is recorded in the audit trail | Automated test | Integration | critical | Draft |

:::

##### <!--[RT]--> <a id="FRE-REQU-AMEND-CANCEL/RT"></a> Traceability

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="FRE-REQU-AMEND-CANCEL/RT/RETRAR"></a>RETRAR | RelatedScreens | [SCREN-ITEM-SCR-02](meridian_order_management.xds.tomspecs.md#SCREN-ITEM-SCR-02) |

#### <!--[FRE-REQU-HOLD-RELEASE]--> <a id="FRE-REQU-HOLD-RELEASE"></a> FR-06 — Release a manual hold

[Also in [SBP FRE-REQU-HOLD-RELEASE](meridian_order_management.tomspecs.md#FRE-REQU-HOLD-RELEASE), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| Status | approved |

##### <!--[FRED]--> <a id="FRE-REQU-HOLD-RELEASE/FRED"></a> Details

| TomSpecField | Value |
| --- | --- |
| Category | Exception Handling |

Description: An Order Supervisor must be able to review an order on Hold and release it back into the lifecycle, recording a reason that is attached to the audit trail.

##### <!--[FREP]--> <a id="FRE-REQU-HOLD-RELEASE/FREP"></a> Priority

| TomSpecField | Value |
| --- | --- |
| Priority | must |
| BusinessValue | high |
| Effort | S |
| RiskLevel | low |

##### <!--[RAC]--> <a id="FRE-REQU-HOLD-RELEASE/RAC"></a> Acceptance Criteria

###### <!--[ACE-CRIT-LST]--> <a id="FRE-REQU-HOLD-RELEASE/RAC/ACE-CRIT-LST"></a> Criteria

::: {.records}

| Id | Title | Given | When | Then | VerificationMethod | TestType | Priority | Status |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| <a id="FRE-REQU-HOLD-RELEASE/RAC/ACE-CRIT-1"></a>ACE-CRIT-1 | FR-06-AC-1 — Supervisor releases hold | an order in state Hold | a supervisor releases it with a reason | the order resumes at the transition that placed it on Hold and the reason is audited | Automated test | Integration | critical | Draft |

:::

##### <!--[RT]--> <a id="FRE-REQU-HOLD-RELEASE/RT"></a> Traceability

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="FRE-REQU-HOLD-RELEASE/RT/RETRAR"></a>RETRAR | RelatedScreens | [SCREN-ITEM-SCR-01](meridian_order_management.xds.tomspecs.md#SCREN-ITEM-SCR-01), [SCREN-ITEM-SCR-02](meridian_order_management.xds.tomspecs.md#SCREN-ITEM-SCR-02) |

## <!--[TR1]--> <a id="TR1"></a> Technical Requirements

[Also in [SBP TR1](meridian_order_management.tomspecs.md#TR1), held here]{.linked}

### <!--[TERQ-REQU-LST]--> <a id="TERQ-REQU-LST"></a> Requirements

#### <!--[TERQ-REQU-CONFIRM-LATENCY]--> <a id="TERQ-REQU-CONFIRM-LATENCY"></a> TR-01 — Confirmation latency budget

[Also in [SBP TERQ-REQU-CONFIRM-LATENCY](meridian_order_management.tomspecs.md#TERQ-REQU-CONFIRM-LATENCY), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| Status | approved |

##### <!--[TRED]--> <a id="TERQ-REQU-CONFIRM-LATENCY/TRED"></a> Details

| TomSpecField | Value |
| --- | --- |
| Priority | critical |
| Category | Performance |
| Subcategory | Latency |
| Rationale | Sub-30s p95 keeps the five-minute business promise safe under 3x peak. |

Description: The 95th-percentile order-confirmation latency must stay within budget under peak load.

Source: Operations SLA

##### <!--[TREM]--> <a id="TERQ-REQU-CONFIRM-LATENCY/TREM"></a> Measurement

| TomSpecField | Value |
| --- | --- |
| Metric | p95 capture-to-confirmation latency |
| CurrentValue | 4.2h (legacy) |
| TargetValue | < 30s |
| MeasurementMethod | Distributed tracing over the confirmation span |
| MeasurementEnvironment | Load test at 3x peak-hour volume |
| MeasurementFrequency | Per release + continuous in production |

#### <!--[TERQ-REQU-CAPTURE-AVAILABILITY]--> <a id="TERQ-REQU-CAPTURE-AVAILABILITY"></a> TR-02 — Capture API availability

[Also in [SBP TERQ-REQU-CAPTURE-AVAILABILITY](meridian_order_management.tomspecs.md#TERQ-REQU-CAPTURE-AVAILABILITY), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| Status | approved |

##### <!--[TRED]--> <a id="TERQ-REQU-CAPTURE-AVAILABILITY/TRED"></a> Details

| TomSpecField | Value |
| --- | --- |
| Priority | critical |
| Category | Reliability |
| Subcategory | Availability |
| Rationale | Marketplace partners depend on the capture API being continuously reachable. |

Description: The order-capture API must meet a 99.9% monthly availability target.

Source: Partner integration agreement

##### <!--[TREM]--> <a id="TERQ-REQU-CAPTURE-AVAILABILITY/TREM"></a> Measurement

| TomSpecField | Value |
| --- | --- |
| Metric | Monthly capture-API availability |

TargetValue: >= 99.9%

| TomSpecField | Value |
| --- | --- |
| MeasurementMethod | Synthetic probes + gateway success-rate metrics |
| MeasurementFrequency | Monthly |

#### <!--[TERQ-REQU-EVENT-SOURCED]--> <a id="TERQ-REQU-EVENT-SOURCED"></a> TR-03 — Event-sourced order service

[Also in [SBP TERQ-REQU-EVENT-SOURCED](meridian_order_management.tomspecs.md#TERQ-REQU-EVENT-SOURCED), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| Status | approved |

##### <!--[TRED]--> <a id="TERQ-REQU-EVENT-SOURCED/TRED"></a> Details

| TomSpecField | Value |
| --- | --- |
| Priority | critical |
| Category | Architecture |
| Subcategory | Persistence |
| Rationale | Reproducible history and rebuildable projections are core to auditability. |

Description: The order service must be event-sourced: the append-only event log is the system of record and all read models are projections rebuildable from the log.

Source: Enterprise Architecture Board

## <!--[SR1]--> <a id="SR1"></a> Security Requirements

[Also in [SBP SR1](meridian_order_management.tomspecs.md#SR1), held here]{.linked}

### <!--[SECRQ-REQU-LST]--> <a id="SECRQ-REQU-LST"></a> Requirements

#### <!--[SECRQ-REQU-RBAC]--> <a id="SECRQ-REQU-RBAC"></a> SR-01 — Role-based access control

[Also in [SBP SECRQ-REQU-RBAC](meridian_order_management.tomspecs.md#SECRQ-REQU-RBAC), held here]{.linked}

Description: Access is governed by the roles Order Clerk, Order Supervisor, Pricing Admin, and Integration (machine) accounts scoped to specific channels; every state transition is attributed to an authenticated principal.

##### <!--[SEREENCL]--> <a id="SECRQ-REQU-RBAC/SEREENCL"></a> Classification

| TomSpecField | Value |
| --- | --- |
| Priority | critical |
| Category | Access Control |
| Subcategory | Authorization |
| Rationale | Least privilege across human and machine actors. |
| ThreatMitigated | Unauthorized order manipulation |
| DataClassification | Internal |

Source: Security chapter

##### <!--[SEREENCO]--> <a id="SECRQ-REQU-RBAC/SEREENCO"></a> Compliance

| TomSpecField | Value |
| --- | --- |
| OwaspCategory | A01:2021 Broken Access Control |
| NistControl | AC-6 |
| ComplianceReference | Corporate IAM policy v3 |

#### <!--[SECRQ-REQU-PII-AT-REST]--> <a id="SECRQ-REQU-PII-AT-REST"></a> SR-02 — Encrypt customer PII at rest

[Also in [SBP SECRQ-REQU-PII-AT-REST](meridian_order_management.tomspecs.md#SECRQ-REQU-PII-AT-REST), held here]{.linked}

Description: All customer personally identifiable information must be encrypted at rest.

##### <!--[SEREENCL]--> <a id="SECRQ-REQU-PII-AT-REST/SEREENCL"></a> Classification

| TomSpecField | Value |
| --- | --- |
| Priority | critical |
| Category | Data Protection |
| Subcategory | Encryption |
| Rationale | GDPR obligations on customer records with a 7-year retention. |
| ThreatMitigated | PII disclosure from storage compromise |
| DataClassification | Confidential |

Source: Data Protection Officer

##### <!--[SEREENCO]--> <a id="SECRQ-REQU-PII-AT-REST/SEREENCO"></a> Compliance

| TomSpecField | Value |
| --- | --- |
| NistControl | SC-28 |
| ComplianceReference | GDPR Art. 32 |

#### <!--[SECRQ-REQU-OAUTH2-PARTNERS]--> <a id="SECRQ-REQU-OAUTH2-PARTNERS"></a> SR-03 — OAuth2 client credentials on the public API

[Also in [SBP SECRQ-REQU-OAUTH2-PARTNERS](meridian_order_management.tomspecs.md#SECRQ-REQU-OAUTH2-PARTNERS), held here]{.linked}

Description: The public order API must authenticate partners with OAuth2 client-credentials tokens and enforce per-partner rate limits at the gateway.

##### <!--[SEREENCL]--> <a id="SECRQ-REQU-OAUTH2-PARTNERS/SEREENCL"></a> Classification

| TomSpecField | Value |
| --- | --- |
| Priority | critical |
| Category | API Security |
| Subcategory | Authentication |
| Rationale | Machine-to-machine partner access without shared secrets in code. |
| ThreatMitigated | Credential replay and partner impersonation |
| DataClassification | Internal |

Source: Security chapter

##### <!--[SEREENCO]--> <a id="SECRQ-REQU-OAUTH2-PARTNERS/SEREENCO"></a> Compliance

| TomSpecField | Value |
| --- | --- |
| OwaspCategory | API2:2023 Broken Authentication |
| NistControl | IA-5 |

## <!--[OR]--> <a id="OR"></a> Organizational Requirements

[Also in [SBP OR](meridian_order_management.tomspecs.md#OR), held here]{.linked}

### <!--[ORRQ-REQU-LST]--> <a id="ORRQ-REQU-LST"></a> Requirements

#### <!--[ORRQ-REQU-TRAIN-OPS-DESK]--> <a id="ORRQ-REQU-TRAIN-OPS-DESK"></a> OR-01 — Train the operations desk on MOM

[Also in [SBP ORRQ-REQU-TRAIN-OPS-DESK](meridian_order_management.tomspecs.md#ORRQ-REQU-TRAIN-OPS-DESK), held here]{.linked}

Description: Before cutover the order-operations desk must be trained to run the full order lifecycle on MOM alone, including hold release and amendments.

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="ORRQ-REQU-TRAIN-OPS-DESK/OREI"></a>OREI | ImpactedGroups | Order Operations desk |
| | ImpactedUserCount | 25 |
| | ChangeType | Process + tooling |
| | ChangeComplexity | medium |
| | Resistance | low |

#### <!--[ORRQ-REQU-PARALLEL-RUN-STAFFING]--> <a id="ORRQ-REQU-PARALLEL-RUN-STAFFING"></a> OR-02 — Staff the parallel run

[Also in [SBP ORRQ-REQU-PARALLEL-RUN-STAFFING](meridian_order_management.tomspecs.md#ORRQ-REQU-PARALLEL-RUN-STAFFING), held here]{.linked}

Description: The two-week parallel run against OrderDesk requires staffing to reconcile both systems daily until the < 0.1% variance gate passes.

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="ORRQ-REQU-PARALLEL-RUN-STAFFING/OREI"></a>OREI | ImpactedGroups | Order Operations, Finance |
| | ImpactedUserCount | 30 |
| | ChangeType | Temporary dual-running |
| | ChangeComplexity | medium |
| | Resistance | medium |

## <!--[RSP-TRAC]--> <a id="RSP-TRAC"></a> Traceability Matrix

::: {.derived label="Generated from each requirement's traceability; edit it there"}

| Requirement | Use cases | Screens | Data entities | Tests |
| --- | --- | --- | --- | --- |
| [FRE-REQU-ORDER-CAPTURE](#FRE-REQU-ORDER-CAPTURE) | | [SCREN-ITEM-SCR-01](meridian_order_management.xds.tomspecs.md#SCREN-ITEM-SCR-01) | | |
| [FRE-REQU-SYNC-PRICING](#FRE-REQU-SYNC-PRICING) | | | | |
| [FRE-REQU-STOCK-RESERVATION](#FRE-REQU-STOCK-RESERVATION) | | | | |
| [FRE-REQU-CONFIRM-SLA](#FRE-REQU-CONFIRM-SLA) | | [SCREN-ITEM-SCR-01](meridian_order_management.xds.tomspecs.md#SCREN-ITEM-SCR-01) | | |
| [FRE-REQU-AMEND-CANCEL](#FRE-REQU-AMEND-CANCEL) | | [SCREN-ITEM-SCR-02](meridian_order_management.xds.tomspecs.md#SCREN-ITEM-SCR-02) | | |
| [FRE-REQU-HOLD-RELEASE](#FRE-REQU-HOLD-RELEASE) | | [SCREN-ITEM-SCR-01](meridian_order_management.xds.tomspecs.md#SCREN-ITEM-SCR-01), [SCREN-ITEM-SCR-02](meridian_order_management.xds.tomspecs.md#SCREN-ITEM-SCR-02) | | |
| [TERQ-REQU-CONFIRM-LATENCY](#TERQ-REQU-CONFIRM-LATENCY) | | | | |
| [TERQ-REQU-CAPTURE-AVAILABILITY](#TERQ-REQU-CAPTURE-AVAILABILITY) | | | | |
| [TERQ-REQU-EVENT-SOURCED](#TERQ-REQU-EVENT-SOURCED) | | | | |
| [SECRQ-REQU-RBAC](#SECRQ-REQU-RBAC) | | | | |
| [SECRQ-REQU-PII-AT-REST](#SECRQ-REQU-PII-AT-REST) | | | | |
| [SECRQ-REQU-OAUTH2-PARTNERS](#SECRQ-REQU-OAUTH2-PARTNERS) | | | | |
| [ORRQ-REQU-TRAIN-OPS-DESK](#ORRQ-REQU-TRAIN-OPS-DESK) | | | | |
| [ORRQ-REQU-PARALLEL-RUN-STAFFING](#ORRQ-REQU-PARALLEL-RUN-STAFFING) | | | | |

:::

## <!--[REQCOV]--> <a id="REQCOV"></a> Requirement Coverage

[Also in [SBP REQCOV](meridian_order_management.tomspecs.md#REQCOV), held here]{.linked}

::: {.derived label="Generated from each requirement's test cases; edit them there"}

| Requirement | Covered | By |
| --- | --- | --- |
| [FRE-REQU-ORDER-CAPTURE](#FRE-REQU-ORDER-CAPTURE) | no | |
| [FRE-REQU-SYNC-PRICING](#FRE-REQU-SYNC-PRICING) | no | |
| [FRE-REQU-STOCK-RESERVATION](#FRE-REQU-STOCK-RESERVATION) | no | |
| [FRE-REQU-CONFIRM-SLA](#FRE-REQU-CONFIRM-SLA) | no | |
| [FRE-REQU-AMEND-CANCEL](#FRE-REQU-AMEND-CANCEL) | no | |
| [FRE-REQU-HOLD-RELEASE](#FRE-REQU-HOLD-RELEASE) | no | |
| [TERQ-REQU-CONFIRM-LATENCY](#TERQ-REQU-CONFIRM-LATENCY) | no | |
| [TERQ-REQU-CAPTURE-AVAILABILITY](#TERQ-REQU-CAPTURE-AVAILABILITY) | no | |
| [TERQ-REQU-EVENT-SOURCED](#TERQ-REQU-EVENT-SOURCED) | no | |
| [SECRQ-REQU-RBAC](#SECRQ-REQU-RBAC) | no | |
| [SECRQ-REQU-PII-AT-REST](#SECRQ-REQU-PII-AT-REST) | no | |
| [SECRQ-REQU-OAUTH2-PARTNERS](#SECRQ-REQU-OAUTH2-PARTNERS) | no | |
| [ORRQ-REQU-TRAIN-OPS-DESK](#ORRQ-REQU-TRAIN-OPS-DESK) | no | |
| [ORRQ-REQU-PARALLEL-RUN-STAFFING](#ORRQ-REQU-PARALLEL-RUN-STAFFING) | no | |

:::
