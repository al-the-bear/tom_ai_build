<!-- docspec: architecture-technology-specification/1.29 -->
<!-- markdownlint-disable MD024 -->
# <!--[ATS]--> <a id="ATS"></a> Architecture & Technology Specification

## <!--[BTREQ]--> <a id="BTREQ"></a> Basic Technical Requirements

[Also in [SBP BTREQ](meridian_order_management.tomspecs.md#BTREQ), held here]{.linked}

### <!--[PLLNG]--> <a id="PLLNG"></a> Platform And Language

#### <!--[DEPTAR-DEPL-LST]--> <a id="DEPTAR-DEPL-LST"></a> Deployment Targets

##### <!--[DEPTAR-DEPL-1]--> <a id="DEPTAR-DEPL-1"></a> Back-office web client

[Also in [SBP DEPTAR-DEPL-1](meridian_order_management.tomspecs.md#DEPTAR-DEPL-1), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| TargetCategory | Web |

TargetEnvironment: Production

##### <!--[DEPTAR-DEPL-2]--> <a id="DEPTAR-DEPL-2"></a> Order service

[Also in [SBP DEPTAR-DEPL-2](meridian_order_management.tomspecs.md#DEPTAR-DEPL-2), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| TargetCategory | Container |

TargetEnvironment: Production

### <!--[AS]--> <a id="AS"></a> Architecture Style

#### <!--[ARCM-COMP-LST]--> <a id="ARCM-COMP-LST"></a> Components

::: {.records}

| Id | Title | ComponentType | Domain |
| --- | --- | --- | --- |
| <a id="ARCM-COMP-1"></a>ARCM-COMP-1 | Order contract package | Package | Order capture and fulfilment |

:::

#### <!--[GENUN-UNIT-LST]--> <a id="GENUN-UNIT-LST"></a> Generation Units

##### <!--[GENUN-UNIT-1]--> <a id="GENUN-UNIT-1"></a> meridian_codespec_shared

[Also in [SBP GENUN-UNIT-1](meridian_order_management.tomspecs.md#GENUN-UNIT-1), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| UnitId | meridian_codespec_shared |
| Kind | shared |
| Component | [ARCM-COMP-1](#ARCM-COMP-1) |

###### <!--[GEMAP-MAPP-LST]--> <a id="GENUN-UNIT-1/GEMAP-MAPP-LST"></a> Mappings

::: {.records}

| Id | Title | Area | Mapping |
| --- | --- | --- | --- |
| <a id="GENUN-UNIT-1/GEMAP-MAPP-1"></a>GEMAP-MAPP-1 | CE-API | CE-API | dart-tom |
| <a id="GENUN-UNIT-1/GEMAP-MAPP-2"></a>GEMAP-MAPP-2 | CE-AZ | CE-AZ | dart-tom |
| <a id="GENUN-UNIT-1/GEMAP-MAPP-3"></a>GEMAP-MAPP-3 | CE-EN | CE-EN | dart-tom |
| <a id="GENUN-UNIT-1/GEMAP-MAPP-4"></a>GEMAP-MAPP-4 | CE-ER | CE-ER | dart-tom |
| <a id="GENUN-UNIT-1/GEMAP-MAPP-5"></a>GEMAP-MAPP-5 | CE-TX | CE-TX | dart-tom |

:::

##### <!--[GENUN-UNIT-2]--> <a id="GENUN-UNIT-2"></a> meridian_codespec_client

[Also in [SBP GENUN-UNIT-2](meridian_order_management.tomspecs.md#GENUN-UNIT-2), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| UnitId | meridian_codespec_client |
| Kind | client |
| DeploymentTarget | [DEPTAR-DEPL-1](#DEPTAR-DEPL-1) |

###### <!--[GEMAP-MAPP-LST]--> <a id="GENUN-UNIT-2/GEMAP-MAPP-LST"></a> Mappings

::: {.records}

| Id | Title | Area | Mapping | Note |
| --- | --- | --- | --- | --- |
| <a id="GENUN-UNIT-2/GEMAP-MAPP-1"></a>GEMAP-MAPP-1 | CE-LO | CE-LO | dart-tom | |
| <a id="GENUN-UNIT-2/GEMAP-MAPP-2"></a>GEMAP-MAPP-2 | CE-NV | CE-NV | dart-tom | |
| <a id="GENUN-UNIT-2/GEMAP-MAPP-3"></a>GEMAP-MAPP-3 | CE-SC | CE-SC | dart-tom | |
| <a id="GENUN-UNIT-2/GEMAP-MAPP-4"></a>GEMAP-MAPP-4 | CE-TX | CE-TX | dart-tom | The client's own interface texts; the message-key registry names the shared unit alone. |

:::

##### <!--[GENUN-UNIT-3]--> <a id="GENUN-UNIT-3"></a> meridian_codespec_server

[Also in [SBP GENUN-UNIT-3](meridian_order_management.tomspecs.md#GENUN-UNIT-3), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| UnitId | meridian_codespec_server |
| Kind | server |
| DeploymentTarget | [DEPTAR-DEPL-2](#DEPTAR-DEPL-2) |

###### <!--[GEMAP-MAPP-LST]--> <a id="GENUN-UNIT-3/GEMAP-MAPP-LST"></a> Mappings

::: {.records}

| Id | Title | Area | Mapping |
| --- | --- | --- | --- |
| <a id="GENUN-UNIT-3/GEMAP-MAPP-1"></a>GEMAP-MAPP-1 | CE-CF | CE-CF | dart-tom |
| <a id="GENUN-UNIT-3/GEMAP-MAPP-2"></a>GEMAP-MAPP-2 | CE-DB | CE-DB | dart-tom |
| <a id="GENUN-UNIT-3/GEMAP-MAPP-3"></a>GEMAP-MAPP-3 | CE-SU | CE-SU | dart-tom |

:::

###### <!--[GEEMI-EMIT-LST]--> <a id="GENUN-UNIT-3/GEEMI-EMIT-LST"></a> Emitters

::: {.records}

| Id | Title | Emitter | Note |
| --- | --- | --- | --- |
| <a id="GENUN-UNIT-3/GEEMI-EMIT-1"></a>GEEMI-EMIT-1 | openapi | openapi | The order service operations, for the web client and the partner integrations. |
| <a id="GENUN-UNIT-3/GEEMI-EMIT-2"></a>GEEMI-EMIT-2 | jsonschema | jsonschema | The wire types the operations carry. |

:::

## <!--[SDR]--> <a id="SDR"></a> Software Design Requirements

[Also in [SBP SDR](meridian_order_management.tomspecs.md#SDR), held here]{.linked}

### <!--[LAMS]--> <a id="LAMS"></a> Layering And Module Structure

#### <!--[BCE-BOUN-LST]--> <a id="BCE-BOUN-LST"></a> Bounded Contexts

##### <!--[BCE-BOUN-1]--> <a id="BCE-BOUN-1"></a> Ordering

[Also in [SBP BCE-BOUN-1](meridian_order_management.tomspecs.md#BCE-BOUN-1), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| ContextName | Ordering |
| DomainArea | Order capture and fulfilment |
| OwningTeam | Order Management |

###### <!--[BCES]--> <a id="BCE-BOUN-1/BCES"></a> Scope

Purpose: Owns the order aggregate and its lifecycle from capture to dispatch.

##### <!--[BCE-BOUN-2]--> <a id="BCE-BOUN-2"></a> Customer

[Also in [SBP BCE-BOUN-2](meridian_order_management.tomspecs.md#BCE-BOUN-2), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| ContextName | Customer |
| DomainArea | Customer master data |
| OwningTeam | Order Management |

###### <!--[BCES]--> <a id="BCE-BOUN-2/BCES"></a> Scope

Purpose: Owns customer identity and the credit standing orders are checked against.

##### <!--[BCE-BOUN-3]--> <a id="BCE-BOUN-3"></a> Catalogue

[Also in [SBP BCE-BOUN-3](meridian_order_management.tomspecs.md#BCE-BOUN-3), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| ContextName | Catalogue |
| DomainArea | Product catalogue and pricing |
| OwningTeam | Order Management |

###### <!--[BCES]--> <a id="BCE-BOUN-3/BCES"></a> Scope

Purpose: Owns the product master and the price list orders are priced from.
