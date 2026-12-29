<!-- docspec: interaction-scenarios/1.28 -->
<!-- markdownlint-disable MD024 -->
# <!--[ISC]--> <a id="ISC"></a> Interaction Scenarios

## <!--[ACOV]--> <a id="ACOV"></a> Actor Overview

[Also in [SBP ACOV](meridian_order_management.tomspecs.md#ACOV), held here]{.linked}

### <!--[ACEN-ACTO-LST]--> <a id="ACEN-ACTO-LST"></a> Actors

#### <!--[ACEN-ACTO-1]--> <a id="ACEN-ACTO-1"></a> ACT-01 Order Clerk

[Also in [SBP ACEN-ACTO-1](meridian_order_management.tomspecs.md#ACEN-ACTO-1), held here]{.linked}

##### <!--[ACID]--> <a id="ACEN-ACTO-1/ACID"></a> Identification

| TomSpecField | Value |
| --- | --- |
| ActorType | Human |
| ActorKind | human |
| Category | Primary |
| OrganizationalUnit | Order Operations |
| EstimatedCount | 25 |
| GeographicDistribution | Single distribution centre |

Description: Clears the order work list, amends lines, and cancels orders before dispatch.

##### <!--[ACINSU]--> <a id="ACEN-ACTO-1/ACINSU"></a> Interactions

| TomSpecField | Value |
| --- | --- |
| PrimaryInteractions | [INEN-INTE-UC-03](#INEN-INTE-UC-03) |
| SecondaryInteractions | [INEN-INTE-UC-01](#INEN-INTE-UC-01) |

#### <!--[ACEN-ACTO-2]--> <a id="ACEN-ACTO-2"></a> ACT-02 Order Supervisor

[Also in [SBP ACEN-ACTO-2](meridian_order_management.tomspecs.md#ACEN-ACTO-2), held here]{.linked}

##### <!--[ACID]--> <a id="ACEN-ACTO-2/ACID"></a> Identification

| TomSpecField | Value |
| --- | --- |
| ActorType | Human |
| ActorKind | human |
| Category | Primary |
| OrganizationalUnit | Order Operations |
| EstimatedCount | 4 |
| GeographicDistribution | Single distribution centre |

Description: Reviews orders on Hold and releases them back into the lifecycle.

##### <!--[ACINSU]--> <a id="ACEN-ACTO-2/ACINSU"></a> Interactions

| TomSpecField | Value |
| --- | --- |
| PrimaryInteractions | [INEN-INTE-UC-02](#INEN-INTE-UC-02) |

#### <!--[ACEN-ACTO-3]--> <a id="ACEN-ACTO-3"></a> ACT-03 Pricing Admin

[Also in [SBP ACEN-ACTO-3](meridian_order_management.tomspecs.md#ACEN-ACTO-3), held here]{.linked}

##### <!--[ACID]--> <a id="ACEN-ACTO-3/ACID"></a> Identification

| TomSpecField | Value |
| --- | --- |
| ActorType | Human |
| ActorKind | human |
| Category | Supporting |
| OrganizationalUnit | Commercial |
| EstimatedCount | 3 |
| GeographicDistribution | Single distribution centre |

Description: Maintains the price lists that the synchronous pricing step consumes.

#### <!--[ACEN-ACTO-4]--> <a id="ACEN-ACTO-4"></a> ACT-04 EDI Integration Account

[Also in [SBP ACEN-ACTO-4](meridian_order_management.tomspecs.md#ACEN-ACTO-4), held here]{.linked}

##### <!--[ACID]--> <a id="ACEN-ACTO-4/ACID"></a> Identification

| TomSpecField | Value |
| --- | --- |
| ActorType | System |
| ActorKind | internalSystem |
| Category | Primary |
| OrganizationalUnit | Integration |
| EstimatedCount | 1 |
| GeographicDistribution | Single distribution centre |

Description: Machine account through which the wholesale EDI adapter submits orders.

##### <!--[ACINSU]--> <a id="ACEN-ACTO-4/ACINSU"></a> Interactions

| TomSpecField | Value |
| --- | --- |
| PrimaryInteractions | [INEN-INTE-UC-01](#INEN-INTE-UC-01) |

## <!--[INCA]--> <a id="INCA"></a> Interaction Catalog

[Also in [SBP INCA](meridian_order_management.tomspecs.md#INCA), held here]{.linked}

### <!--[INEN-INTE-LST]--> <a id="INEN-INTE-LST"></a> Interactions

#### <!--[INEN-INTE-UC-01]--> <a id="INEN-INTE-UC-01"></a> Interaction 1

[Also in [SBP INEN-INTE-UC-01](meridian_order_management.tomspecs.md#INEN-INTE-UC-01), held here]{.linked}

##### <!--[INID]--> <a id="INEN-INTE-UC-01/INID"></a> Identification

| TomSpecField | Value |
| --- | --- |
| UseCaseName | Capture Wholesale Order (EDI) |
| BriefDescription | A wholesale EDI purchase order is captured, validated, priced, reserved, and confirmed. |
| FullDescription | The EDI adapter submits a translated purchase order to the capture command API. The system validates the customer and lines, prices each line synchronously, reserves stock, and confirms the order — emitting a domain event at every transition so the work list and public tracking page stay current. |
| PrimaryActor | ACT-04 EDI Integration Account |
| SupportingActors | ACT-01 Order Clerk |
| GoalLevel | User goal |
| DesignScope | System |

##### <!--[PRANTR-PREC-LST]--> <a id="INEN-INTE-UC-01/PRANTR-PREC-LST"></a> Preconditions

###### <!--[PRANTR-PREC-1]--> <a id="INEN-INTE-UC-01/PRANTR-PREC-1"></a> Preconditions And Triggers 1

| TomSpecField | Value |
| --- | --- |
| Trigger | An EDI 850 purchase order arrives at the wholesale adapter. |
| TriggerType | External |
| TriggerSource | EDI gateway |
| TriggerData | EDI 850 document |

Precondition: The submitting Integration account is authenticated and scoped to the wholesale channel.

##### <!--[POANGU-POST-LST]--> <a id="INEN-INTE-UC-01/POANGU-POST-LST"></a> Postconditions

###### <!--[POANGU-POST-1]--> <a id="INEN-INTE-UC-01/POANGU-POST-1"></a> Postconditions And Guarantees 1

| TomSpecField | Value |
| --- | --- |
| MinimalGuarantees | Either an Order exists in a well-defined state or the submission is rejected with a reason; no partial order is persisted. |
| DataPostcondition | Order and OrderLine rows persisted; reservation recorded against Product stock. |

SuccessGuarantees: The Order is in state Confirmed with priced, reserved lines and a full event history.

##### <!--[MASUSC]--> <a id="INEN-INTE-UC-01/MASUSC"></a> Main Scenario

[Derived from [MNSST-STEP-LST](#INEN-INTE-UC-01/MASUSC/MNSST-STEP-LST): stepCount]{.linked}

###### <!--[MNSST-STEP-LST]--> <a id="INEN-INTE-UC-01/MASUSC/MNSST-STEP-LST"></a> Steps

####### <!--[MNSST-STEP-1]--> <a id="INEN-INTE-UC-01/MASUSC/MNSST-STEP-1"></a> Main Scenario Step 1

| TomSpecField | Value |
| --- | --- |
| StepNumber | 1 |
| ActorAction | EDI adapter submits the translated order to the capture API. |
| SystemResponse | System creates the Order in state Captured and emits OrderCaptured. |
| DataInvolved | Order, OrderLine |
| UiElementUsed | — |

####### <!--[MNSST-STEP-2]--> <a id="INEN-INTE-UC-01/MASUSC/MNSST-STEP-2"></a> Main Scenario Step 2

| TomSpecField | Value |
| --- | --- |
| StepNumber | 2 |
| ActorAction | System validates customer credit and line stock references. |
| SystemResponse | Order moves to Validated; invalid references are flagged per line. |
| DataInvolved | Customer, Product |

BusinessRuleApplied: Credit limit not exceeded

####### <!--[MNSST-STEP-3]--> <a id="INEN-INTE-UC-01/MASUSC/MNSST-STEP-3"></a> Main Scenario Step 3

| TomSpecField | Value |
| --- | --- |
| StepNumber | 3 |
| ActorAction | System prices each line against the active price list. |
| SystemResponse | Unit price is snapshotted onto each line; Order moves to Priced. |
| DataInvolved | PriceList, OrderLine |

BusinessRuleApplied: FR-02 price snapshot

####### <!--[MNSST-STEP-4]--> <a id="INEN-INTE-UC-01/MASUSC/MNSST-STEP-4"></a> Main Scenario Step 4

| TomSpecField | Value |
| --- | --- |
| StepNumber | 4 |
| ActorAction | System reserves stock for every line. |
| SystemResponse | Reservations recorded; Order moves to Reserved. |
| DataInvolved | Product |

BusinessRuleApplied: FR-03 reserve before confirm

####### <!--[MNSST-STEP-5]--> <a id="INEN-INTE-UC-01/MASUSC/MNSST-STEP-5"></a> Main Scenario Step 5

| TomSpecField | Value |
| --- | --- |
| StepNumber | 5 |
| ActorAction | System confirms the order. |
| SystemResponse | Order moves to Confirmed within five minutes and appears on the work list. |
| DataInvolved | Order |

BusinessRuleApplied: FR-04 five-minute confirmation

##### <!--[USCAEX]--> <a id="INEN-INTE-UC-01/USCAEX"></a> Extensions

[Derived from [EXTEN-EXTE-LST](#INEN-INTE-UC-01/USCAEX/EXTEN-EXTE-LST): extensionCount]{.linked}

###### <!--[EXTEN-EXTE-LST]--> <a id="INEN-INTE-UC-01/USCAEX/EXTEN-EXTE-LST"></a> Extensions

####### <!--[EXTEN-EXTE-1]--> <a id="INEN-INTE-UC-01/USCAEX/EXTEN-EXTE-1"></a> 2a Credit limit exceeded

| TomSpecField | Value |
| --- | --- |
| ReturnKind | resumeAtStep |
| BranchPoint | MNSST-STEP-2 |
| Condition | Customer credit limit would be exceeded |
| ExtensionType | Exception |
| Outcome | Order is placed on Hold for supervisor review (see UC-02). |
| Severity | High |

Description: Validation detects the order exceeds the customer credit limit.

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="INEN-INTE-UC-01/USCAEX/EXTEN-EXTE-1/EXTEN-RESU"></a>EXTEN-RESU | ResumeStep | [MNSST-STEP-3](#INEN-INTE-UC-01/MASUSC/MNSST-STEP-3) |
| <a id="INEN-INTE-UC-01/USCAEX/EXTEN-EXTE-1/EXTST-STEP-1"></a>EXTST-STEP-LST / EXTST-STEP-1 | StepNumber | 2a.1 |
| | Action | System places the Order on Hold and emits OrderHeld. |
| | Response | Order appears in the Hold filter of the work list with reason "Credit exceeded". |

####### <!--[EXTEN-EXTE-2]--> <a id="INEN-INTE-UC-01/USCAEX/EXTEN-EXTE-2"></a> 4a Insufficient stock

| TomSpecField | Value |
| --- | --- |
| ReturnKind | resumeAtStep |
| BranchPoint | [MNSST-STEP-4](#INEN-INTE-UC-01/MASUSC/MNSST-STEP-4) |
| Condition | Insufficient stock for one or more lines |
| ExtensionType | Exception |
| Outcome | The affected line is placed on Hold; other lines proceed. |
| Severity | Medium |

Description: Reservation cannot be fully satisfied for a line.

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="INEN-INTE-UC-01/USCAEX/EXTEN-EXTE-2/EXTEN-RESU"></a>EXTEN-RESU | ResumeStep | [MNSST-STEP-5](#INEN-INTE-UC-01/MASUSC/MNSST-STEP-5) |
| <a id="INEN-INTE-UC-01/USCAEX/EXTEN-EXTE-2/EXTST-STEP-1"></a>EXTST-STEP-LST / EXTST-STEP-1 | StepNumber | 4a.1 |
| | Action | System holds the unsatisfiable line and reserves the rest. |
| | Response | The order is partially reserved; the held line is flagged for follow-up. |

#### <!--[INEN-INTE-UC-02]--> <a id="INEN-INTE-UC-02"></a> Interaction 2

[Also in [SBP INEN-INTE-UC-02](meridian_order_management.tomspecs.md#INEN-INTE-UC-02), held here]{.linked}

##### <!--[INID]--> <a id="INEN-INTE-UC-02/INID"></a> Identification

| TomSpecField | Value |
| --- | --- |
| UseCaseName | Release Order Hold |
| BriefDescription | A supervisor reviews an order on Hold and releases it back into the lifecycle. |
| FullDescription | A supervisor opens an order on Hold from the work list, reviews the hold reason, and either releases it — resuming the lifecycle at the transition that placed it on Hold — or cancels it, recording a reason in both cases. |
| PrimaryActor | ACT-02 Order Supervisor |
| GoalLevel | User goal |
| DesignScope | System |

##### <!--[PRANTR-PREC-LST]--> <a id="INEN-INTE-UC-02/PRANTR-PREC-LST"></a> Preconditions

###### <!--[PRANTR-PREC-1]--> <a id="INEN-INTE-UC-02/PRANTR-PREC-1"></a> Preconditions And Triggers 1

| TomSpecField | Value |
| --- | --- |
| Trigger | Supervisor selects a held order from the work list. |
| TriggerType | User |
| TriggerSource | Order Work List screen |

Precondition: An order exists in state Hold and the actor holds the Order Supervisor role.

##### <!--[POANGU-POST-LST]--> <a id="INEN-INTE-UC-02/POANGU-POST-LST"></a> Postconditions

###### <!--[POANGU-POST-1]--> <a id="INEN-INTE-UC-02/POANGU-POST-1"></a> Postconditions And Guarantees 1

| TomSpecField | Value |
| --- | --- |
| AuditTrail | Release attributed to the supervisor principal with timestamp and reason. |

SuccessGuarantees: The order resumes at the transition that placed it on Hold, with the release reason audited.

##### <!--[MASUSC]--> <a id="INEN-INTE-UC-02/MASUSC"></a> Main Scenario

[Derived from [MNSST-STEP-LST](#INEN-INTE-UC-02/MASUSC/MNSST-STEP-LST): stepCount]{.linked}

###### <!--[MNSST-STEP-LST]--> <a id="INEN-INTE-UC-02/MASUSC/MNSST-STEP-LST"></a> Steps

####### <!--[MNSST-STEP-1]--> <a id="INEN-INTE-UC-02/MASUSC/MNSST-STEP-1"></a> Main Scenario Step 1

| TomSpecField | Value |
| --- | --- |
| StepNumber | 1 |
| ActorAction | Supervisor opens the held order and reviews the reason. |
| SystemResponse | System shows the lifecycle timeline and the hold reason. |
| DataInvolved | Order |
| UiElementUsed | Order Detail timeline |

####### <!--[MNSST-STEP-2]--> <a id="INEN-INTE-UC-02/MASUSC/MNSST-STEP-2"></a> Main Scenario Step 2

| TomSpecField | Value |
| --- | --- |
| StepNumber | 2 |
| ActorAction | Supervisor releases the order with a reason. |
| SystemResponse | System resumes the lifecycle and emits OrderHoldReleased. |
| DataInvolved | Order |

BusinessRuleApplied: FR-06 hold release

#### <!--[INEN-INTE-UC-03]--> <a id="INEN-INTE-UC-03"></a> Interaction 3

[Also in [SBP INEN-INTE-UC-03](meridian_order_management.tomspecs.md#INEN-INTE-UC-03), held here]{.linked}

##### <!--[INID]--> <a id="INEN-INTE-UC-03/INID"></a> Identification

| TomSpecField | Value |
| --- | --- |
| UseCaseName | Amend Order Line Before Dispatch |
| BriefDescription | A clerk changes a line quantity before dispatch, re-running pricing and reservation. |
| FullDescription | A clerk edits the quantity of a line on a not-yet-dispatched order. The system re-prices and re-reserves only the affected line and records the amendment on the audit trail. |
| PrimaryActor | ACT-01 Order Clerk |
| GoalLevel | User goal |
| DesignScope | System |

##### <!--[PRANTR-PREC-LST]--> <a id="INEN-INTE-UC-03/PRANTR-PREC-LST"></a> Preconditions

###### <!--[PRANTR-PREC-1]--> <a id="INEN-INTE-UC-03/PRANTR-PREC-1"></a> Preconditions And Triggers 1

| TomSpecField | Value |
| --- | --- |
| Trigger | Clerk edits a line quantity on the Order Detail screen. |
| TriggerType | User |
| TriggerSource | Order Detail screen |

Precondition: The order is not yet dispatched and the actor holds the Order Clerk role.

##### <!--[POANGU-POST-LST]--> <a id="INEN-INTE-UC-03/POANGU-POST-LST"></a> Postconditions

###### <!--[POANGU-POST-1]--> <a id="INEN-INTE-UC-03/POANGU-POST-1"></a> Postconditions And Guarantees 1

| TomSpecField | Value |
| --- | --- |
| DataPostcondition | OrderLine updated; prior values retained in the event history. |

SuccessGuarantees: The amended line carries a fresh price snapshot and reservation; the amendment is audited.

##### <!--[MASUSC]--> <a id="INEN-INTE-UC-03/MASUSC"></a> Main Scenario

[Derived from [MNSST-STEP-LST](#INEN-INTE-UC-03/MASUSC/MNSST-STEP-LST): stepCount]{.linked}

###### <!--[MNSST-STEP-LST]--> <a id="INEN-INTE-UC-03/MASUSC/MNSST-STEP-LST"></a> Steps

####### <!--[MNSST-STEP-1]--> <a id="INEN-INTE-UC-03/MASUSC/MNSST-STEP-1"></a> Main Scenario Step 1

| TomSpecField | Value |
| --- | --- |
| StepNumber | 1 |
| ActorAction | Clerk changes the quantity of a line and saves. |
| SystemResponse | System validates the new quantity and re-prices the line. |
| ServerOperation | amendOrderLine |
| DataInvolved | OrderLine, PriceList |

BusinessRuleApplied: FR-05 amend before dispatch

######## <!--[SVCST-STEP-LST]--> <a id="INEN-INTE-UC-03/MASUSC/MNSST-STEP-1/SVCST-STEP-LST"></a> Server Call Steps

::: {.records}

| Id | Title | Role | SystemAction | Condition |
| --- | --- | --- | --- | --- |
| <a id="INEN-INTE-UC-03/MASUSC/MNSST-STEP-1/SVCST-STEP-1"></a>SVCST-STEP-1 | Stage the core fields | assembleRequest | Puts the line id, the new quantity and the order version onto the amendment command. | |
| <a id="INEN-INTE-UC-03/MASUSC/MNSST-STEP-1/SVCST-STEP-2"></a>SVCST-STEP-2 | Attach the justification | assembleRequest | Adds the clerk's justification note to the command. | Only when the clerk entered a justification |
| <a id="INEN-INTE-UC-03/MASUSC/MNSST-STEP-1/SVCST-STEP-3"></a>SVCST-STEP-3 | Apply the price snapshot | handleResponse | Applies the returned price snapshot and reservation state to the open line. | |
| <a id="INEN-INTE-UC-03/MASUSC/MNSST-STEP-1/SVCST-STEP-4"></a>SVCST-STEP-4 | Surface the rejection | handleError | Leaves the line at its stored quantity and shows screen.order.amend.error beside the field. | |

:::

####### <!--[MNSST-STEP-2]--> <a id="INEN-INTE-UC-03/MASUSC/MNSST-STEP-2"></a> Main Scenario Step 2

| TomSpecField | Value |
| --- | --- |
| StepNumber | 2 |
| ActorAction | System re-reserves stock for the amended line. |
| SystemResponse | Reservation is adjusted; the order returns to Confirmed if fully satisfied. |
| DataInvolved | Product |

BusinessRuleApplied: FR-03 reserve before confirm

## <!--[KESC]--> <a id="KESC"></a> Key Scenarios

[Also in [SBP KESC](meridian_order_management.tomspecs.md#KESC), held here]{.linked}

### <!--[SCNRY-SCEN-LST]--> <a id="SCNRY-SCEN-LST"></a> Scenarios

#### <!--[SCNRY-SCEN-1]--> <a id="SCNRY-SCEN-1"></a> SCN-01 Happy-path wholesale order, capture to fulfilment

[Also in [SBP SCNRY-SCEN-1](meridian_order_management.tomspecs.md#SCNRY-SCEN-1), held here]{.linked}

##### <!--[SCID]--> <a id="SCNRY-SCEN-1/SCID"></a> Identification

| TomSpecField | Value |
| --- | --- |
| ScenarioType | End-to-end |
| Description | A clean wholesale order flows from EDI capture through to fulfilment with no holds. |
| BusinessGoal | Confirm and fulfil a wholesale order without manual intervention. |
| PrimaryActor | ACT-04 EDI Integration Account |
| SupportingActors | ACT-01 Order Clerk |
| Priority | high |
| Complexity | Medium |

##### <!--[SCNST-STEP-LST]--> <a id="SCNRY-SCEN-1/SCNST-STEP-LST"></a> Steps

###### <!--[SCNST-STEP-1]--> <a id="SCNRY-SCEN-1/SCNST-STEP-1"></a> Scenario Step 1

| TomSpecField | Value |
| --- | --- |
| StepNumber | 1 |
| Actor | ACT-04 EDI Integration Account |
| Action | Submits a two-line wholesale order. |
| SystemResponse | Order captured, validated, priced, reserved, and confirmed within five minutes. |

###### <!--[SCNST-STEP-2]--> <a id="SCNRY-SCEN-1/SCNST-STEP-2"></a> Scenario Step 2

| TomSpecField | Value |
| --- | --- |
| StepNumber | 2 |
| Actor | ACT-01 Order Clerk |
| Action | Observes the confirmed order on the work list. |
| SystemResponse | Order shows state Confirmed with both lines priced and reserved. |
| ServerOperation | fetchOrderWorkList |

####### <!--[SVCST-STEP-LST]--> <a id="SCNRY-SCEN-1/SCNST-STEP-2/SVCST-STEP-LST"></a> Server Call Steps

::: {.records}

| Id | Title | Role | SystemAction |
| --- | --- | --- | --- |
| <a id="SCNRY-SCEN-1/SCNST-STEP-2/SVCST-STEP-1"></a>SVCST-STEP-1 | Render the work list page | handleResponse | Renders the returned page of work-list rows into the order table. |

:::

###### <!--[SCNST-STEP-3]--> <a id="SCNRY-SCEN-1/SCNST-STEP-3"></a> Scenario Step 3

| TomSpecField | Value |
| --- | --- |
| StepNumber | 3 |
| Actor | System |
| Action | Receives the warehouse dispatch webhook. |
| SystemResponse | Order moves to Fulfilled and the public tracking page updates. |

## <!--[USCATR]--> <a id="USCATR"></a> Use Case Traceability

[Also in [SBP USCATR](meridian_order_management.tomspecs.md#USCATR), held here]{.linked}

::: {.derived label="Generated from each use case's traceability; edit it there"}

| Use case | Process | Requirements | Tests |
| --- | --- | --- | --- |
| [INEN-INTE-UC-01](#INEN-INTE-UC-01) | | | |
| [INEN-INTE-UC-02](#INEN-INTE-UC-02) | | | |
| [INEN-INTE-UC-03](#INEN-INTE-UC-03) | | | |

:::
