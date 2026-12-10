<!-- docspec: solution-blueprint/1.23 -->
# <!--[SBP]--> <a id="SBP"></a> Solution Blueprint

The shop: a fixture Blueprint filling every release field.

## <!--[INSC]--> <a id="INSC"></a> Introduction And Scope

### <!--[SYDSC]--> <a id="SYDSC"></a> System Description

#### <!--[SYPUP]--> <a id="SYPUP"></a> System Purpose

##### <!--[SCBND]--> <a id="SCBND"></a> Scope Boundaries

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="DFSCP-DEFE-LOYALTY"></a>DFSCP-DEFE-LST / DFSCP-DEFE-LOYALTY | ItemDescription | Loyalty points |
|  | Dependencies | The CRM vendor's points API |

## <!--[DTRO]--> <a id="DTRO"></a> Delivery Transition And Rollout

### <!--[SSPL]--> <a id="SSPL"></a> System Stage Plan

[Derived from [STAGE-STAG-LST](#STAGE-STAG-LST): totalStagesPlanned]{.linked}

#### <!--[STAGOV]--> <a id="STAGOV"></a> Stage Overview

[Also in [DRM STAGOV](shop.drm.tomspecs.md#STAGOV), held there; Derived from [STAGE-STAG-LST](#STAGE-STAG-LST): numberOfStages]{.linked}

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="SGOVBS"></a>SGOVBS | BaselineVersion | v2.1 |
|  | BaselineApprovalDate | 2026-03-15 |
|  | BaselineApprovedBy | Steering board |
|  | PlannedStartDate | 2026-04-01 |
|  | PlannedEndDate | 2027-09-30 |
|  | LastPlanRevisionDate | 2026-06-01 |
|  | RevisionCount | 3 |
|  | NextScheduledReview | 2026-07-15 |

#### <!--[STAGE-STAG-LST]--> <a id="STAGE-STAG-LST"></a> Stages

##### <!--[STAGE-STAG-PILOT]--> <a id="STAGE-STAG-PILOT"></a> Stage 1

[Also in DRM STAGE-STAG-PILOT, held there]{.linked}

| TomSpecField | Value |
| --- | --- |
| StageNumber | 1 |

<!-- slot: featureScope -->

Checkout and payment for the pilot shops. Release 1.0 delivers card payment only.

#### <!--[FEPR]--> <a id="FEPR"></a> Feature Prioritization

[Also in DRM FEPR, held there]{.linked}

##### <!--[FEPRRE]--> <a id="FEPRRE"></a> Feature Priority Register

[Derived from [FPE-ITEM-LST](#FPE-ITEM-LST): totalRegisteredFeatures]{.linked}

###### <!--[FPE-ITEM-LST]--> <a id="FPE-ITEM-LST"></a> Items

####### <!--[FPE-ITEM-CHECKOUT]--> <a id="FPE-ITEM-CHECKOUT"></a> Feature Priority 1

[Also in DRM FPE-ITEM-CHECKOUT, held there; Derived from [FDE-ITEM-LST](#FDE-ITEM-LST): FEDEIN.dependsOnFeatures, FEDEIN.blocksFeatures]{.linked}

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="FPE-ITEM-CHECKOUT/FEDEIN"></a>FEDEIN | ExternalDependencies | Payment provider API v3 |
| <a id="FPE-ITEM-CHECKOUT/FS"></a>FS | PrioritizationStatus | Approved |
|  | DeliveryStatus | InDevelopment |
|  | ChangeHistory | 2026-05-02 moved to stage 1 |

####### <!--[FPE-ITEM-SEARCH]--> <a id="FPE-ITEM-SEARCH"></a> Feature Priority 2

[Also in DRM FPE-ITEM-SEARCH, held there]{.linked}

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="FPE-ITEM-SEARCH/FS"></a>FS | PrioritizationStatus | Approved |
|  | DeliveryStatus | Planned |

