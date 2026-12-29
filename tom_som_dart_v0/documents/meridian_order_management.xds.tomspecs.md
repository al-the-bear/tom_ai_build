<!-- docspec: experience-design-specification/1.29 -->
<!-- markdownlint-disable MD024 -->
# <!--[XDS]--> <a id="XDS"></a> Experience Design Specification

## <!--[SCRDZ]--> <a id="SCRDZ"></a> Screens

[Also in [SBP SCRDZ](meridian_order_management.tomspecs.md#SCRDZ), held here]{.linked}

### <!--[SCRINV]--> <a id="SCRINV"></a> Screen Inventory

#### <!--[SCREN-ITEM-LST]--> <a id="SCREN-ITEM-LST"></a> Items

##### <!--[SCREN-ITEM-SCR-01]--> <a id="SCREN-ITEM-SCR-01"></a> Order Work List

[Also in [SBP SCREN-ITEM-SCR-01](meridian_order_management.tomspecs.md#SCREN-ITEM-SCR-01), held here; Summarised in [SCRTEN-ROUT-1](#SCRTEN-ROUT-1)]{.linked}

Purpose: The single, state-filtered queue from which clerks work every order.

###### <!--[SCECL]--> <a id="SCREN-ITEM-SCR-01/SCECL"></a> Classification

| TomSpecField | Value |
| --- | --- |
| ScreenCategory | List |
| RoutePattern | order-work-list |

###### <!--[AZREQ]--> <a id="SCREN-ITEM-SCR-01/AZREQ"></a> Access

| TomSpecField | Value |
| --- | --- |
| RequirementKind | role |

Rationale: The work list exposes every open order, so it is limited to the two roles that work the queue.

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="SCREN-ITEM-SCR-01/AZREQ/AZREQ-ROLE"></a>AZREQ-ROLE | Roles | Order Clerk, Order Supervisor |

###### <!--[SCETR]--> <a id="SCREN-ITEM-SCR-01/SCETR"></a> Traceability

| TomSpecField | Value |
| --- | --- |
| RelatedUseCases | [INEN-INTE-UC-01](meridian_order_management.isc.tomspecs.md#INEN-INTE-UC-01), [INEN-INTE-UC-02](meridian_order_management.isc.tomspecs.md#INEN-INTE-UC-02) |
| RelatedRequirements | [FRE-REQU-ORDER-CAPTURE](meridian_order_management.rsp.tomspecs.md#FRE-REQU-ORDER-CAPTURE), [FRE-REQU-CONFIRM-SLA](meridian_order_management.rsp.tomspecs.md#FRE-REQU-CONFIRM-SLA), [FRE-REQU-HOLD-RELEASE](meridian_order_management.rsp.tomspecs.md#FRE-REQU-HOLD-RELEASE) |
| DataEntities | Order |
| PrimaryAction | fetchOrderWorkList |

###### <!--[SCENPR]--> <a id="SCREN-ITEM-SCR-01/SCENPR"></a> Presentation

| TomSpecField | Value |
| --- | --- |
| PageTitleResource | screen.orders.title |

Layout: Master-detail

###### <!--[SCSE]--> <a id="SCREN-ITEM-SCR-01/SCSE"></a> Sections

####### <!--[SCRSC-ITEM-LST]--> <a id="SCREN-ITEM-SCR-01/SCSE/SCRSC-ITEM-LST"></a> Items

######## <!--[SCRSC-ITEM-1]--> <a id="SCREN-ITEM-SCR-01/SCSE/SCRSC-ITEM-1"></a> State filter bar

| TomSpecField | Value |
| --- | --- |
| SectionId | SCR-01-SEC-1 |
| SectionType | Toolbar |

Purpose: Filter the queue by lifecycle state.

######### <!--[SSEL]--> <a id="SCREN-ITEM-SCR-01/SCSE/SCRSC-ITEM-1/SSEL"></a> Layout

| TomSpecField | Value |
| --- | --- |
| LayoutDirection | Horizontal |
| DisplayOrder | 1 |

######### <!--[SCREL-ELEM-LST]--> <a id="SCREN-ITEM-SCR-01/SCSE/SCRSC-ITEM-1/SCREL-ELEM-LST"></a> Elements

########## <!--[SCREL-ELEM-1]--> <a id="SCREN-ITEM-SCR-01/SCSE/SCRSC-ITEM-1/SCREL-ELEM-1"></a> State selector

| TomSpecField | Value |
| --- | --- |
| ElementId | SCR-01-EL-1 |
| ElementType | selectField |

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="SCREN-ITEM-SCR-01/SCSE/SCRSC-ITEM-1/SCREL-ELEM-1/SEER"></a>SEER | LabelResource | screen.orders.filter.state |
| | HintResource | screen.orders.filter.state.hint |

######## <!--[SCRSC-ITEM-2]--> <a id="SCREN-ITEM-SCR-01/SCSE/SCRSC-ITEM-2"></a> Order table

| TomSpecField | Value |
| --- | --- |
| SectionId | SCR-01-SEC-2 |
| SectionType | DataTable |

Purpose: The work list itself, keyboard-navigable for high-volume clerks.

######### <!--[SSEL]--> <a id="SCREN-ITEM-SCR-01/SCSE/SCRSC-ITEM-2/SSEL"></a> Layout

| TomSpecField | Value |
| --- | --- |
| LayoutDirection | Vertical |
| DisplayOrder | 2 |

######### <!--[SCREL-ELEM-LST]--> <a id="SCREN-ITEM-SCR-01/SCSE/SCRSC-ITEM-2/SCREL-ELEM-LST"></a> Elements

########## <!--[SCREL-ELEM-1]--> <a id="SCREN-ITEM-SCR-01/SCSE/SCRSC-ITEM-2/SCREL-ELEM-1"></a> Order ID column

| TomSpecField | Value |
| --- | --- |
| ElementId | SCR-01-EL-2 |
| ElementType | textField |

########### <!--[SEFS]--> <a id="SCREN-ITEM-SCR-01/SCSE/SCRSC-ITEM-2/SCREL-ELEM-1/SEFS"></a> Field Spec

| TomSpecField | Value |
| --- | --- |
| FieldName | orderId |
| DataType | string |

########## <!--[SCREL-ELEM-2]--> <a id="SCREN-ITEM-SCR-01/SCSE/SCRSC-ITEM-2/SCREL-ELEM-2"></a> Status column

| TomSpecField | Value |
| --- | --- |
| ElementId | SCR-01-EL-3 |
| ElementType | statusIndicator |

########### <!--[SEDD]--> <a id="SCREN-ITEM-SCR-01/SCSE/SCRSC-ITEM-2/SCREL-ELEM-2/SEDD"></a> Data Display

| TomSpecField | Value |
| --- | --- |
| DataSource | Order.status |
| DisplayFormat | Coloured state chip, one colour per lifecycle state |
| EmptyStateMessageResource | screen.orders.empty |

###### <!--[SCAC]--> <a id="SCREN-ITEM-SCR-01/SCAC"></a> Actions

####### <!--[SCRAC-ITEM-LST]--> <a id="SCREN-ITEM-SCR-01/SCAC/SCRAC-ITEM-LST"></a> Items

######## <!--[SCRAC-ITEM-1]--> <a id="SCREN-ITEM-SCR-01/SCAC/SCRAC-ITEM-1"></a> Open order

| TomSpecField | Value |
| --- | --- |
| ActionId | SCR-01-ACT-1 |
| ActionType | Navigate |
| OwningController | Order |
| ContextType | OrderViewModel |

Description: Opens the selected order's detail screen.

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="SCREN-ITEM-SCR-01/SCAC/SCRAC-ITEM-1/SAEV"></a>SAEV | LabelResource | screen.orders.action.open |
| | Placement | Row |
| | ButtonStyle | Primary |

######## <!--[SCRAC-ITEM-2]--> <a id="SCREN-ITEM-SCR-01/SCAC/SCRAC-ITEM-2"></a> Refresh work list

| TomSpecField | Value |
| --- | --- |
| ActionId | SCR-01-ACT-2 |
| ActionType | Query |
| OwningController | Order |
| ContextType | OrderViewModel |

Description: Loads the current page of the work list again.

| TomSpecField | Value |
| --- | --- |
| Operations | fetchOrderWorkList |

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="SCREN-ITEM-SCR-01/SCAC/SCRAC-ITEM-2/SAEV"></a>SAEV | LabelResource | screen.orders.action.refresh |
| | Placement | Header |
| | ButtonStyle | Secondary |

###### <!--[SCST]--> <a id="SCREN-ITEM-SCR-01/SCST"></a> States

####### <!--[SCRST-ITEM-LST]--> <a id="SCREN-ITEM-SCR-01/SCST/SCRST-ITEM-LST"></a> Items

######## <!--[SCRST-ITEM-1]--> <a id="SCREN-ITEM-SCR-01/SCST/SCRST-ITEM-1"></a> Empty queue

| TomSpecField | Value |
| --- | --- |
| StateId | empty-queue |
| PrimaryActionLabel | screen.orders.empty.action.clear |
| MessageResource | screen.orders.empty |
| PrimaryActionTarget | SCR-01-EL-1 |

Description: No orders match the selected state filter.

##### <!--[SCREN-ITEM-SCR-02]--> <a id="SCREN-ITEM-SCR-02"></a> Order Detail

[Also in [SBP SCREN-ITEM-SCR-02](meridian_order_management.tomspecs.md#SCREN-ITEM-SCR-02), held here; Summarised in [SCRTEN-ROUT-2](#SCRTEN-ROUT-2)]{.linked}

Purpose: The lifecycle timeline and inline actions for a single order.

###### <!--[SCECL]--> <a id="SCREN-ITEM-SCR-02/SCECL"></a> Classification

| TomSpecField | Value |
| --- | --- |
| ScreenCategory | Detail |
| ParentScreenId | [SCREN-ITEM-SCR-01](#SCREN-ITEM-SCR-01) |
| RoutePattern | order-detail |

###### <!--[AZREQ]--> <a id="SCREN-ITEM-SCR-02/AZREQ"></a> Access

| TomSpecField | Value |
| --- | --- |
| RequirementKind | role |

Rationale: Order detail carries the amendment actions, so it is held to the same two roles as the work list it is reached from.

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="SCREN-ITEM-SCR-02/AZREQ/AZREQ-ROLE"></a>AZREQ-ROLE | Roles | Order Clerk, Order Supervisor |

###### <!--[SCETR]--> <a id="SCREN-ITEM-SCR-02/SCETR"></a> Traceability

| TomSpecField | Value |
| --- | --- |
| RelatedUseCases | [INEN-INTE-UC-02](meridian_order_management.isc.tomspecs.md#INEN-INTE-UC-02), [INEN-INTE-UC-03](meridian_order_management.isc.tomspecs.md#INEN-INTE-UC-03) |
| RelatedRequirements | [FRE-REQU-AMEND-CANCEL](meridian_order_management.rsp.tomspecs.md#FRE-REQU-AMEND-CANCEL), [FRE-REQU-HOLD-RELEASE](meridian_order_management.rsp.tomspecs.md#FRE-REQU-HOLD-RELEASE) |
| DataEntities | Order, OrderLine |
| PrimaryAction | amendOrderLine |

###### <!--[SCENPR]--> <a id="SCREN-ITEM-SCR-02/SCENPR"></a> Presentation

| TomSpecField | Value |
| --- | --- |
| PageTitleResource | screen.order.title |

Layout: Single column

###### <!--[SCSE]--> <a id="SCREN-ITEM-SCR-02/SCSE"></a> Sections

####### <!--[SCRSC-ITEM-LST]--> <a id="SCREN-ITEM-SCR-02/SCSE/SCRSC-ITEM-LST"></a> Items

######## <!--[SCRSC-ITEM-1]--> <a id="SCREN-ITEM-SCR-02/SCSE/SCRSC-ITEM-1"></a> Lifecycle timeline

| TomSpecField | Value |
| --- | --- |
| SectionId | SCR-02-SEC-1 |
| SectionType | Timeline |

Purpose: Show every state transition with its authenticated actor.

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="SCREN-ITEM-SCR-02/SCSE/SCRSC-ITEM-1/SSEL"></a>SSEL | LayoutDirection | Vertical |
| | DisplayOrder | 1 |

######## <!--[SCRSC-ITEM-2]--> <a id="SCREN-ITEM-SCR-02/SCSE/SCRSC-ITEM-2"></a> Order lines

| TomSpecField | Value |
| --- | --- |
| SectionId | SCR-02-SEC-2 |
| SectionType | EditableTable |

Purpose: Editable list of lines with price and reservation status.

######### <!--[SSEL]--> <a id="SCREN-ITEM-SCR-02/SCSE/SCRSC-ITEM-2/SSEL"></a> Layout

| TomSpecField | Value |
| --- | --- |
| LayoutDirection | Vertical |
| DisplayOrder | 2 |

######### <!--[SCREL-ELEM-LST]--> <a id="SCREN-ITEM-SCR-02/SCSE/SCRSC-ITEM-2/SCREL-ELEM-LST"></a> Elements

########## <!--[SCREL-ELEM-1]--> <a id="SCREN-ITEM-SCR-02/SCSE/SCRSC-ITEM-2/SCREL-ELEM-1"></a> Quantity field

| TomSpecField | Value |
| --- | --- |
| ElementId | SCR-02-EL-1 |
| ElementType | numberField |

########### <!--[SEEB]--> <a id="SCREN-ITEM-SCR-02/SCSE/SCRSC-ITEM-2/SCREL-ELEM-1/SEEB"></a> Behavior

| TomSpecField | Value |
| --- | --- |
| ReadonlyCondition | order.status == "Dispatched" |

########### <!--[SEFS]--> <a id="SCREN-ITEM-SCR-02/SCSE/SCRSC-ITEM-2/SCREL-ELEM-1/SEFS"></a> Field Spec

| TomSpecField | Value |
| --- | --- |
| FieldName | quantity |
| DataType | integer |

###### <!--[SCAC]--> <a id="SCREN-ITEM-SCR-02/SCAC"></a> Actions

####### <!--[SCRAC-ITEM-LST]--> <a id="SCREN-ITEM-SCR-02/SCAC/SCRAC-ITEM-LST"></a> Items

######## <!--[SCRAC-ITEM-1]--> <a id="SCREN-ITEM-SCR-02/SCAC/SCRAC-ITEM-1"></a> Amend line

| TomSpecField | Value |
| --- | --- |
| ActionId | SCR-02-ACT-1 |
| ActionType | Submit |
| OwningController | Order |
| ContextType | OrderViewModel |

Description: Submits the amended line quantity for revalidation.

| TomSpecField | Value |
| --- | --- |
| Operations | amendOrderLine |

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="SCREN-ITEM-SCR-02/SCAC/SCRAC-ITEM-1/SAEV"></a>SAEV | LabelResource | screen.order.action.amend |
| | Placement | Row |
| | ButtonStyle | Primary |

######## <!--[SCRAC-ITEM-2]--> <a id="SCREN-ITEM-SCR-02/SCAC/SCRAC-ITEM-2"></a> Release hold

| TomSpecField | Value |
| --- | --- |
| ActionId | SCR-02-ACT-2 |
| ActionType | Submit |
| OwningController | Order |
| ContextType | OrderViewModel |

Description: Releases the credit hold on the order.

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="SCREN-ITEM-SCR-02/SCAC/SCRAC-ITEM-2/SAEV"></a>SAEV | LabelResource | screen.order.action.release |
| | Placement | Header |
| | ButtonStyle | Secondary |

###### <!--[SCST]--> <a id="SCREN-ITEM-SCR-02/SCST"></a> States

####### <!--[SCRST-ITEM-LST]--> <a id="SCREN-ITEM-SCR-02/SCST/SCRST-ITEM-LST"></a> Items

######## <!--[SCRST-ITEM-1]--> <a id="SCREN-ITEM-SCR-02/SCST/SCRST-ITEM-1"></a> Amendment rejected

| TomSpecField | Value |
| --- | --- |
| StateId | amendment-rejected |
| PrimaryActionLabel | screen.order.amend.action.retry |
| MessageResource | screen.order.amend.error |
| PrimaryActionTarget | SCR-02-ACT-1 |

Description: The new quantity failed validation or reservation.

## <!--[SCFLST]--> <a id="SCFLST"></a> Screen Flow

[Also in [SBP SCFLST](meridian_order_management.tomspecs.md#SCFLST), held here]{.linked}

### <!--[NAMO]--> <a id="NAMO"></a> Navigation Model

#### <!--[NAOV]--> <a id="NAOV"></a> Overview

| TomSpecField | Value |
| --- | --- |
| DefaultLandingScreen | [SCREN-ITEM-SCR-01](#SCREN-ITEM-SCR-01) |

### <!--[SCRTMP]--> <a id="SCRTMP"></a> Screen Route Map

#### <!--[SCRTEN-ROUT-LST]--> <a id="SCRTEN-ROUT-LST"></a> Routes

::: {.records}

| Id | Title | RouteId | RoutePath | ScreenId | RouteParameters |
| --- | --- | --- | --- | --- | --- |
| <a id="SCRTEN-ROUT-1"></a>SCRTEN-ROUT-1 | Order work list route | order-work-list | /orders | [SCREN-ITEM-SCR-01](#SCREN-ITEM-SCR-01) | |
| <a id="SCRTEN-ROUT-2"></a>SCRTEN-ROUT-2 | Order detail route | order-detail | /orders/:orderId | [SCREN-ITEM-SCR-02](#SCREN-ITEM-SCR-02) | orderId |

:::

#### <!--[SCTREN-TRAN-LST]--> <a id="SCTREN-TRAN-LST"></a> Transitions

::: {.records}

| Id | Title | SourceRouteId | ActionId | Outcome | TargetRouteId | PresentationMode |
| --- | --- | --- | --- | --- | --- | --- |
| <a id="SCTREN-TRAN-1"></a>SCTREN-TRAN-1 | Open an order from the work list | order-work-list | SCR-01-ACT-1 | success | order-detail | replace |

:::

## <!--[ACCESS]--> <a id="ACCESS"></a> Accessibility

[Also in [SBP ACCESS](meridian_order_management.tomspecs.md#ACCESS), held here]{.linked}

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="ACCESS-ACCE"></a>ACCESS-ACCE | AccessibilityStatement | true |
