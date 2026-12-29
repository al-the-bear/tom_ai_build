<!-- docspec: security-access-specification/1.28 -->
<!-- markdownlint-disable MD024 -->
# <!--[SAS]--> <a id="SAS"></a> Security & Access Specification

## <!--[RESPRO]--> <a id="RESPRO"></a> Resource Protection

[Also in [SBP RESPRO](meridian_order_management.tomspecs.md#RESPRO), held here]{.linked}

### <!--[DALESE]--> <a id="DALESE"></a> Data Level Security

#### <!--[TDIP]--> <a id="TDIP"></a> Tenant Data Isolation Policy

| TomSpecField | Value |
| --- | --- |
| TenantIsolationModel | SharedDatabase_SharedSchema |

## <!--[USAU]--> <a id="USAU"></a> User Authorization

[Also in [SBP USAU](meridian_order_management.tomspecs.md#USAU), held here]{.linked}

### <!--[AZRO-ROLE-LST]--> <a id="AZRO-ROLE-LST"></a> Role Definitions

#### <!--[AZRO-ROLE-1]--> <a id="AZRO-ROLE-1"></a> Order Clerk

[Also in [SBP AZRO-ROLE-1](meridian_order_management.tomspecs.md#AZRO-ROLE-1), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| RoleName | Order Clerk |
| RoleCategory | Business |

Description: Works the order queue: captures, amends, and confirms orders.

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="AZRO-ROLE-1/ARES"></a>ARES | RoleScope | Global |
| | InheritsFrom | none |
| | PermissionSet | order.read, order.amend |

#### <!--[AZRO-ROLE-2]--> <a id="AZRO-ROLE-2"></a> Order Supervisor

[Also in [SBP AZRO-ROLE-2](meridian_order_management.tomspecs.md#AZRO-ROLE-2), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| RoleName | Order Supervisor |
| RoleCategory | Business |

Description: Everything a clerk may do, plus releasing credit and stock holds.

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="AZRO-ROLE-2/ARES"></a>ARES | RoleScope | Global |
| | InheritsFrom | Order Clerk |
| | PermissionSet | order.read, order.amend, order.hold.release |

### <!--[ENT-ENTI-LST]--> <a id="ENT-ENTI-LST"></a> Entitlements

#### <!--[ENT-ENTI-1]--> <a id="ENT-ENTI-1"></a> order.read

[Also in [SBP ENT-ENTI-1](meridian_order_management.tomspecs.md#ENT-ENTI-1), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| EntitlementName | order.read |
| AccessType | Read |

Description: See orders in the work list and open their detail.

#### <!--[ENT-ENTI-2]--> <a id="ENT-ENTI-2"></a> order.amend

[Also in [SBP ENT-ENTI-2](meridian_order_management.tomspecs.md#ENT-ENTI-2), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| EntitlementName | order.amend |
| AccessType | Write |

Description: Change quantities and lines on an order that is not yet dispatched.

#### <!--[ENT-ENTI-3]--> <a id="ENT-ENTI-3"></a> order.hold.release

[Also in [SBP ENT-ENTI-3](meridian_order_management.tomspecs.md#ENT-ENTI-3), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| EntitlementName | order.hold.release |
| AccessType | Approve |

Description: Release a credit or stock hold placed on an order.
