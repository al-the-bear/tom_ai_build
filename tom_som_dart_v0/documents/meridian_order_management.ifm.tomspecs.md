<!-- docspec: information-model/1.29 -->
<!-- markdownlint-disable MD024 -->
# <!--[IFM]--> <a id="IFM"></a> Information Model

## <!--[DAENT-ENTI-LST]--> <a id="DAENT-ENTI-LST"></a> Entities

### <!--[DAENT-ENTI-1]--> <a id="DAENT-ENTI-1"></a> Data Entity 1

[Also in [SBP DAENT-ENTI-1](meridian_order_management.tomspecs.md#DAENT-ENTI-1), held here]{.linked}

#### <!--[DAENT-IDEN]--> <a id="DAENT-ENTI-1/DAENT-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| EntityName | Order |
| TableName | mom_order |
| EntityAlias | ORD |
| EntityStereoType | Entity |

Description: A customer order captured from EDI or REST and driven through the lifecycle. Realizes FR-01, FR-04, FR-05, FR-06.

#### <!--[DAENT-CLAS]--> <a id="DAENT-ENTI-1/DAENT-CLAS"></a> Classification

| TomSpecField | Value |
| --- | --- |
| Category | Transactional |
| BoundedContext | Ordering |
| AggregateRoot | Order |
| OwningDomain | Order Management |
| DataOwner | Head of Order Operations |
| SourceSystem | MOM |

#### <!--[DAATT-ATTR-LST]--> <a id="DAENT-ENTI-1/DAATT-ATTR-LST"></a> Attributes

##### <!--[DAATT-ATTR-1]--> <a id="DAENT-ENTI-1/DAATT-ATTR-1"></a> orderId

[Also in [SBP DAATT-ATTR-1](meridian_order_management.tomspecs.md#DAENT-ENTI-1/DAATT-ATTR-1), held here]{.linked}

###### <!--[DAATT-IDEN]--> <a id="DAENT-ENTI-1/DAATT-ATTR-1/DAATT-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| ColumnName | order_id |

Description: Stable order identifier.

###### <!--[DAATT-DATA]--> <a id="DAENT-ENTI-1/DAATT-ATTR-1/DAATT-DATA"></a> Data Type Spec

| TomSpecField | Value |
| --- | --- |
| DataType | uuid |
| PhysicalType | uuid |

###### <!--[DAATT-SECU]--> <a id="DAENT-ENTI-1/DAATT-ATTR-1/DAATT-SECU"></a> Security Classification

| TomSpecField | Value |
| --- | --- |
| SensitivityLevel | [DCLSE-ITEM-1](#DCLSE-ITEM-1) |
| IsPii | false |

##### <!--[DAATT-ATTR-ORDER-CUSTOMER-ID]--> <a id="DAENT-ENTI-1/DAATT-ATTR-ORDER-CUSTOMER-ID"></a> customerId

[Also in [SBP DAATT-ATTR-ORDER-CUSTOMER-ID](meridian_order_management.tomspecs.md#DAENT-ENTI-1/DAATT-ATTR-ORDER-CUSTOMER-ID), held here]{.linked}

###### <!--[DAATT-IDEN]--> <a id="DAENT-ENTI-1/DAATT-ATTR-ORDER-CUSTOMER-ID/DAATT-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| ColumnName | customer_id |

Description: Reference to the ordering customer.

###### <!--[DAATT-DATA]--> <a id="DAENT-ENTI-1/DAATT-ATTR-ORDER-CUSTOMER-ID/DAATT-DATA"></a> Data Type Spec

| TomSpecField | Value |
| --- | --- |
| DataType | uuid |
| PhysicalType | uuid |

###### <!--[DAATT-SECU]--> <a id="DAENT-ENTI-1/DAATT-ATTR-ORDER-CUSTOMER-ID/DAATT-SECU"></a> Security Classification

| TomSpecField | Value |
| --- | --- |
| SensitivityLevel | [DCLSE-ITEM-1](#DCLSE-ITEM-1) |
| IsPii | false |

##### <!--[DAATT-ATTR-3]--> <a id="DAENT-ENTI-1/DAATT-ATTR-3"></a> channel

[Also in [SBP DAATT-ATTR-3](meridian_order_management.tomspecs.md#DAENT-ENTI-1/DAATT-ATTR-3), held here]{.linked}

###### <!--[DAATT-IDEN]--> <a id="DAENT-ENTI-1/DAATT-ATTR-3/DAATT-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| ColumnName | channel |

Description: Capture channel: EDI or REST.

###### <!--[DAATT-DATA]--> <a id="DAENT-ENTI-1/DAATT-ATTR-3/DAATT-DATA"></a> Data Type Spec

| TomSpecField | Value |
| --- | --- |
| DataType | enumeration |
| PhysicalType | varchar(8) |

###### <!--[DAATT-DTEN]--> <a id="DAENT-ENTI-1/DAATT-ATTR-3/DAATT-DTEN"></a> Enumeration Type Options

| TomSpecField | Value |
| --- | --- |
| DomainEnum | OrderChannel |

###### <!--[DAATT-SECU]--> <a id="DAENT-ENTI-1/DAATT-ATTR-3/DAATT-SECU"></a> Security Classification

| TomSpecField | Value |
| --- | --- |
| SensitivityLevel | [DCLSE-ITEM-1](#DCLSE-ITEM-1) |
| IsPii | false |

##### <!--[DAATT-ATTR-4]--> <a id="DAENT-ENTI-1/DAATT-ATTR-4"></a> status

[Also in [SBP DAATT-ATTR-4](meridian_order_management.tomspecs.md#DAENT-ENTI-1/DAATT-ATTR-4), held here]{.linked}

###### <!--[DAATT-IDEN]--> <a id="DAENT-ENTI-1/DAATT-ATTR-4/DAATT-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| ColumnName | status |

Description: Lifecycle state (Captured..Closed, with Hold).

###### <!--[DAATT-DATA]--> <a id="DAENT-ENTI-1/DAATT-ATTR-4/DAATT-DATA"></a> Data Type Spec

| TomSpecField | Value |
| --- | --- |
| DataType | enumeration |
| PhysicalType | varchar(16) |

###### <!--[DAATT-DTEN]--> <a id="DAENT-ENTI-1/DAATT-ATTR-4/DAATT-DTEN"></a> Enumeration Type Options

| TomSpecField | Value |
| --- | --- |
| DomainEnum | OrderStatus |

###### <!--[DAATT-SECU]--> <a id="DAENT-ENTI-1/DAATT-ATTR-4/DAATT-SECU"></a> Security Classification

| TomSpecField | Value |
| --- | --- |
| SensitivityLevel | [DCLSE-ITEM-1](#DCLSE-ITEM-1) |
| IsPii | false |

##### <!--[DAATT-ATTR-5]--> <a id="DAENT-ENTI-1/DAATT-ATTR-5"></a> createdAt

[Also in [SBP DAATT-ATTR-5](meridian_order_management.tomspecs.md#DAENT-ENTI-1/DAATT-ATTR-5), held here]{.linked}

###### <!--[DAATT-IDEN]--> <a id="DAENT-ENTI-1/DAATT-ATTR-5/DAATT-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| ColumnName | created_at |

Description: Capture timestamp (UTC).

###### <!--[DAATT-DATA]--> <a id="DAENT-ENTI-1/DAATT-ATTR-5/DAATT-DATA"></a> Data Type Spec

| TomSpecField | Value |
| --- | --- |
| DataType | dateTime |
| PhysicalType | timestamptz |

###### <!--[DAATT-SECU]--> <a id="DAENT-ENTI-1/DAATT-ATTR-5/DAATT-SECU"></a> Security Classification

| TomSpecField | Value |
| --- | --- |
| SensitivityLevel | [DCLSE-ITEM-1](#DCLSE-ITEM-1) |
| IsPii | false |

#### <!--[KEATT-KEYA-LST]--> <a id="DAENT-ENTI-1/KEATT-KEYA-LST"></a> Key Attributes

::: {.records}

| Id | Title | KeyType | KeyColumns | Description |
| --- | --- | --- | --- | --- |
| <a id="DAENT-ENTI-1/KEATT-KEYA-1"></a>KEATT-KEYA-1 | pk_order | Primary | order_id | Primary key of the order. |

:::

### <!--[DAENT-ENTI-2]--> <a id="DAENT-ENTI-2"></a> Data Entity 2

[Also in [SBP DAENT-ENTI-2](meridian_order_management.tomspecs.md#DAENT-ENTI-2), held here]{.linked}

#### <!--[DAENT-IDEN]--> <a id="DAENT-ENTI-2/DAENT-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| EntityName | OrderLine |
| TableName | mom_order_line |
| EntityAlias | OLN |
| EntityStereoType | Entity |

Description: A single product/quantity within an order, with a snapshotted price. Realizes FR-02, FR-03, FR-05.

#### <!--[DAENT-CLAS]--> <a id="DAENT-ENTI-2/DAENT-CLAS"></a> Classification

| TomSpecField | Value |
| --- | --- |
| Category | Transactional |
| BoundedContext | Ordering |
| AggregateRoot | Order |
| OwningDomain | Order Management |
| DataOwner | Head of Order Operations |
| SourceSystem | MOM |

#### <!--[DAATT-ATTR-LST]--> <a id="DAENT-ENTI-2/DAATT-ATTR-LST"></a> Attributes

##### <!--[DAATT-ATTR-1]--> <a id="DAENT-ENTI-2/DAATT-ATTR-1"></a> lineId

[Also in [SBP DAATT-ATTR-1](meridian_order_management.tomspecs.md#DAENT-ENTI-2/DAATT-ATTR-1), held here]{.linked}

###### <!--[DAATT-IDEN]--> <a id="DAENT-ENTI-2/DAATT-ATTR-1/DAATT-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| ColumnName | line_id |

Description: Stable line identifier.

###### <!--[DAATT-DATA]--> <a id="DAENT-ENTI-2/DAATT-ATTR-1/DAATT-DATA"></a> Data Type Spec

| TomSpecField | Value |
| --- | --- |
| DataType | uuid |
| PhysicalType | uuid |

###### <!--[DAATT-SECU]--> <a id="DAENT-ENTI-2/DAATT-ATTR-1/DAATT-SECU"></a> Security Classification

| TomSpecField | Value |
| --- | --- |
| SensitivityLevel | [DCLSE-ITEM-1](#DCLSE-ITEM-1) |
| IsPii | false |

##### <!--[DAATT-ATTR-ORDER-LINE-ORDER-ID]--> <a id="DAENT-ENTI-2/DAATT-ATTR-ORDER-LINE-ORDER-ID"></a> orderId

[Also in [SBP DAATT-ATTR-ORDER-LINE-ORDER-ID](meridian_order_management.tomspecs.md#DAENT-ENTI-2/DAATT-ATTR-ORDER-LINE-ORDER-ID), held here]{.linked}

###### <!--[DAATT-IDEN]--> <a id="DAENT-ENTI-2/DAATT-ATTR-ORDER-LINE-ORDER-ID/DAATT-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| ColumnName | order_id |

Description: Owning order reference.

###### <!--[DAATT-DATA]--> <a id="DAENT-ENTI-2/DAATT-ATTR-ORDER-LINE-ORDER-ID/DAATT-DATA"></a> Data Type Spec

| TomSpecField | Value |
| --- | --- |
| DataType | uuid |
| PhysicalType | uuid |

###### <!--[DAATT-SECU]--> <a id="DAENT-ENTI-2/DAATT-ATTR-ORDER-LINE-ORDER-ID/DAATT-SECU"></a> Security Classification

| TomSpecField | Value |
| --- | --- |
| SensitivityLevel | [DCLSE-ITEM-1](#DCLSE-ITEM-1) |
| IsPii | false |

##### <!--[DAATT-ATTR-ORDER-LINE-PRODUCT-ID]--> <a id="DAENT-ENTI-2/DAATT-ATTR-ORDER-LINE-PRODUCT-ID"></a> productId

[Also in [SBP DAATT-ATTR-ORDER-LINE-PRODUCT-ID](meridian_order_management.tomspecs.md#DAENT-ENTI-2/DAATT-ATTR-ORDER-LINE-PRODUCT-ID), held here]{.linked}

###### <!--[DAATT-IDEN]--> <a id="DAENT-ENTI-2/DAATT-ATTR-ORDER-LINE-PRODUCT-ID/DAATT-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| ColumnName | product_id |

Description: Referenced product.

###### <!--[DAATT-DATA]--> <a id="DAENT-ENTI-2/DAATT-ATTR-ORDER-LINE-PRODUCT-ID/DAATT-DATA"></a> Data Type Spec

| TomSpecField | Value |
| --- | --- |
| DataType | uuid |
| PhysicalType | uuid |

###### <!--[DAATT-SECU]--> <a id="DAENT-ENTI-2/DAATT-ATTR-ORDER-LINE-PRODUCT-ID/DAATT-SECU"></a> Security Classification

| TomSpecField | Value |
| --- | --- |
| SensitivityLevel | [DCLSE-ITEM-1](#DCLSE-ITEM-1) |
| IsPii | false |

##### <!--[DAATT-ATTR-4]--> <a id="DAENT-ENTI-2/DAATT-ATTR-4"></a> quantity

[Also in [SBP DAATT-ATTR-4](meridian_order_management.tomspecs.md#DAENT-ENTI-2/DAATT-ATTR-4), held here]{.linked}

###### <!--[DAATT-IDEN]--> <a id="DAENT-ENTI-2/DAATT-ATTR-4/DAATT-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| ColumnName | quantity |

Description: Ordered quantity.

###### <!--[DAATT-DATA]--> <a id="DAENT-ENTI-2/DAATT-ATTR-4/DAATT-DATA"></a> Data Type Spec

| TomSpecField | Value |
| --- | --- |
| DataType | integer |
| PhysicalType | int |

###### <!--[DATAA-CONS-LST]--> <a id="DAENT-ENTI-2/DAATT-ATTR-4/DATAA-CONS-LST"></a> Constraints

::: {.records}

| Id | Title | Mandatory | Nullable | ValidationRules | ConstraintExpression |
| --- | --- | --- | --- | --- | --- |
| <a id="DAENT-ENTI-2/DAATT-ATTR-4/DATAA-CONS-1"></a>DATAA-CONS-1 | quantity-positive | Required | No | required, min:1 | `quantity > 0` |

:::

###### <!--[DAATT-SECU]--> <a id="DAENT-ENTI-2/DAATT-ATTR-4/DAATT-SECU"></a> Security Classification

| TomSpecField | Value |
| --- | --- |
| SensitivityLevel | [DCLSE-ITEM-1](#DCLSE-ITEM-1) |
| IsPii | false |

##### <!--[DAATT-ATTR-5]--> <a id="DAENT-ENTI-2/DAATT-ATTR-5"></a> unitPrice

[Also in [SBP DAATT-ATTR-5](meridian_order_management.tomspecs.md#DAENT-ENTI-2/DAATT-ATTR-5), held here]{.linked}

###### <!--[DAATT-IDEN]--> <a id="DAENT-ENTI-2/DAATT-ATTR-5/DAATT-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| ColumnName | unit_price |

Description: Snapshotted unit price at pricing time.

###### <!--[DAATT-DATA]--> <a id="DAENT-ENTI-2/DAATT-ATTR-5/DAATT-DATA"></a> Data Type Spec

| TomSpecField | Value |
| --- | --- |
| DataType | decimal |
| PhysicalType | numeric(12,2) |

###### <!--[DATAA-CONS-LST]--> <a id="DAENT-ENTI-2/DAATT-ATTR-5/DATAA-CONS-LST"></a> Constraints

::: {.records}

| Id | Title | Mandatory | Nullable | ValidationRules | ConstraintExpression |
| --- | --- | --- | --- | --- | --- |
| <a id="DAENT-ENTI-2/DAATT-ATTR-5/DATAA-CONS-1"></a>DATAA-CONS-1 | unit-price-non-negative | Required | No | required, min:0 | `unit_price >= 0` |

:::

###### <!--[DAATT-SECU]--> <a id="DAENT-ENTI-2/DAATT-ATTR-5/DAATT-SECU"></a> Security Classification

| TomSpecField | Value |
| --- | --- |
| SensitivityLevel | [DCLSE-ITEM-1](#DCLSE-ITEM-1) |
| IsPii | false |

#### <!--[KEATT-KEYA-LST]--> <a id="DAENT-ENTI-2/KEATT-KEYA-LST"></a> Key Attributes

##### <!--[KEATT-KEYA-1]--> <a id="DAENT-ENTI-2/KEATT-KEYA-1"></a> pk_order_line

[Also in [SBP KEATT-KEYA-1](meridian_order_management.tomspecs.md#DAENT-ENTI-2/KEATT-KEYA-1), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| KeyType | Primary |
| KeyColumns | line_id |
| Description | Primary key of the order line. |

##### <!--[KEATT-KEYA-2]--> <a id="DAENT-ENTI-2/KEATT-KEYA-2"></a> fk_line_order

[Also in [SBP KEATT-KEYA-2](meridian_order_management.tomspecs.md#DAENT-ENTI-2/KEATT-KEYA-2), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| KeyType | Foreign |
| KeyColumns | order_id |
| Description | References the owning order. |

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="DAENT-ENTI-2/KEATT-KEYA-2/KEATT-REFE-REF"></a>KEATT-REFE-REF | Ref | [DAENT-ENTI-1](#DAENT-ENTI-1) |

### <!--[DAENT-ENTI-3]--> <a id="DAENT-ENTI-3"></a> Data Entity 3

[Also in [SBP DAENT-ENTI-3](meridian_order_management.tomspecs.md#DAENT-ENTI-3), held here]{.linked}

#### <!--[DAENT-IDEN]--> <a id="DAENT-ENTI-3/DAENT-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| EntityName | Customer |
| TableName | mom_customer |
| EntityAlias | CUS |
| EntityStereoType | Entity |

Description: A wholesale or e-commerce customer that places orders. Realizes FR-01.

#### <!--[DAENT-CLAS]--> <a id="DAENT-ENTI-3/DAENT-CLAS"></a> Classification

| TomSpecField | Value |
| --- | --- |
| Category | Master |
| BoundedContext | Customer |
| AggregateRoot | Customer |
| OwningDomain | Customer Management |
| DataOwner | Commercial |
| SourceSystem | MOM |

#### <!--[DAATT-ATTR-LST]--> <a id="DAENT-ENTI-3/DAATT-ATTR-LST"></a> Attributes

##### <!--[DAATT-ATTR-1]--> <a id="DAENT-ENTI-3/DAATT-ATTR-1"></a> customerId

[Also in [SBP DAATT-ATTR-1](meridian_order_management.tomspecs.md#DAENT-ENTI-3/DAATT-ATTR-1), held here]{.linked}

###### <!--[DAATT-IDEN]--> <a id="DAENT-ENTI-3/DAATT-ATTR-1/DAATT-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| ColumnName | customer_id |

Description: Stable customer identifier.

###### <!--[DAATT-DATA]--> <a id="DAENT-ENTI-3/DAATT-ATTR-1/DAATT-DATA"></a> Data Type Spec

| TomSpecField | Value |
| --- | --- |
| DataType | uuid |
| PhysicalType | uuid |

###### <!--[DAATT-SECU]--> <a id="DAENT-ENTI-3/DAATT-ATTR-1/DAATT-SECU"></a> Security Classification

| TomSpecField | Value |
| --- | --- |
| SensitivityLevel | [DCLSE-ITEM-1](#DCLSE-ITEM-1) |
| IsPii | false |

##### <!--[DAATT-ATTR-2]--> <a id="DAENT-ENTI-3/DAATT-ATTR-2"></a> name

[Also in [SBP DAATT-ATTR-2](meridian_order_management.tomspecs.md#DAENT-ENTI-3/DAATT-ATTR-2), held here]{.linked}

###### <!--[DAATT-IDEN]--> <a id="DAENT-ENTI-3/DAATT-ATTR-2/DAATT-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| ColumnName | name |

Description: Customer legal name (PII).

###### <!--[DAATT-DATA]--> <a id="DAENT-ENTI-3/DAATT-ATTR-2/DAATT-DATA"></a> Data Type Spec

| TomSpecField | Value |
| --- | --- |
| DataType | string |
| PhysicalType | varchar(200) |

###### <!--[DAATT-SECU]--> <a id="DAENT-ENTI-3/DAATT-ATTR-2/DAATT-SECU"></a> Security Classification

| TomSpecField | Value |
| --- | --- |
| SensitivityLevel | [DCLSE-ITEM-2](#DCLSE-ITEM-2) |
| IsPii | true |

##### <!--[DAATT-ATTR-3]--> <a id="DAENT-ENTI-3/DAATT-ATTR-3"></a> creditLimit

[Also in [SBP DAATT-ATTR-3](meridian_order_management.tomspecs.md#DAENT-ENTI-3/DAATT-ATTR-3), held here]{.linked}

###### <!--[DAATT-IDEN]--> <a id="DAENT-ENTI-3/DAATT-ATTR-3/DAATT-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| ColumnName | credit_limit |

Description: Approved credit limit used by validation.

###### <!--[DAATT-DATA]--> <a id="DAENT-ENTI-3/DAATT-ATTR-3/DAATT-DATA"></a> Data Type Spec

| TomSpecField | Value |
| --- | --- |
| DataType | decimal |
| PhysicalType | numeric(14,2) |

###### <!--[DATAA-CONS-LST]--> <a id="DAENT-ENTI-3/DAATT-ATTR-3/DATAA-CONS-LST"></a> Constraints

::: {.records}

| Id | Title | Mandatory | Nullable | ValidationRules | ConstraintExpression |
| --- | --- | --- | --- | --- | --- |
| <a id="DAENT-ENTI-3/DAATT-ATTR-3/DATAA-CONS-1"></a>DATAA-CONS-1 | credit-limit-non-negative | Required | No | required, min:0 | `credit_limit >= 0` |

:::

###### <!--[DAATT-SECU]--> <a id="DAENT-ENTI-3/DAATT-ATTR-3/DAATT-SECU"></a> Security Classification

| TomSpecField | Value |
| --- | --- |
| SensitivityLevel | [DCLSE-ITEM-2](#DCLSE-ITEM-2) |
| IsPii | false |

#### <!--[KEATT-KEYA-LST]--> <a id="DAENT-ENTI-3/KEATT-KEYA-LST"></a> Key Attributes

::: {.records}

| Id | Title | KeyType | KeyColumns | Description |
| --- | --- | --- | --- | --- |
| <a id="DAENT-ENTI-3/KEATT-KEYA-1"></a>KEATT-KEYA-1 | pk_customer | Primary | customer_id | Primary key of the customer. |

:::

### <!--[DAENT-ENTI-4]--> <a id="DAENT-ENTI-4"></a> Data Entity 4

[Also in [SBP DAENT-ENTI-4](meridian_order_management.tomspecs.md#DAENT-ENTI-4), held here]{.linked}

#### <!--[DAENT-IDEN]--> <a id="DAENT-ENTI-4/DAENT-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| EntityName | Product |
| TableName | mom_product |
| DataSourceName | catalog |
| Tenancy | system |
| EntityAlias | PRD |
| EntityStereoType | Entity |

Description: A sellable product referenced by order lines and priced by the price list. Realizes FR-02, FR-03.

#### <!--[DAENT-CLAS]--> <a id="DAENT-ENTI-4/DAENT-CLAS"></a> Classification

| TomSpecField | Value |
| --- | --- |
| Category | Master |
| BoundedContext | Catalogue |
| AggregateRoot | Product |
| OwningDomain | Merchandising |
| DataOwner | Merchandising |
| SourceSystem | MOM |

#### <!--[DAATT-ATTR-LST]--> <a id="DAENT-ENTI-4/DAATT-ATTR-LST"></a> Attributes

##### <!--[DAATT-ATTR-1]--> <a id="DAENT-ENTI-4/DAATT-ATTR-1"></a> productId

[Also in [SBP DAATT-ATTR-1](meridian_order_management.tomspecs.md#DAENT-ENTI-4/DAATT-ATTR-1), held here]{.linked}

###### <!--[DAATT-IDEN]--> <a id="DAENT-ENTI-4/DAATT-ATTR-1/DAATT-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| ColumnName | product_id |

Description: Stable product identifier.

###### <!--[DAATT-DATA]--> <a id="DAENT-ENTI-4/DAATT-ATTR-1/DAATT-DATA"></a> Data Type Spec

| TomSpecField | Value |
| --- | --- |
| DataType | uuid |
| PhysicalType | uuid |

###### <!--[DAATT-SECU]--> <a id="DAENT-ENTI-4/DAATT-ATTR-1/DAATT-SECU"></a> Security Classification

| TomSpecField | Value |
| --- | --- |
| SensitivityLevel | [DCLSE-ITEM-1](#DCLSE-ITEM-1) |
| IsPii | false |

##### <!--[DAATT-ATTR-2]--> <a id="DAENT-ENTI-4/DAATT-ATTR-2"></a> sku

[Also in [SBP DAATT-ATTR-2](meridian_order_management.tomspecs.md#DAENT-ENTI-4/DAATT-ATTR-2), held here]{.linked}

###### <!--[DAATT-IDEN]--> <a id="DAENT-ENTI-4/DAATT-ATTR-2/DAATT-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| ColumnName | sku |

Description: Stock-keeping unit.

###### <!--[DAATT-DATA]--> <a id="DAENT-ENTI-4/DAATT-ATTR-2/DAATT-DATA"></a> Data Type Spec

| TomSpecField | Value |
| --- | --- |
| DataType | string |
| PhysicalType | varchar(40) |

###### <!--[DATAA-CONS-LST]--> <a id="DAENT-ENTI-4/DAATT-ATTR-2/DATAA-CONS-LST"></a> Constraints

::: {.records}

| Id | Title | Mandatory | Nullable | Unique | ValidationRules | PatternRegex |
| --- | --- | --- | --- | --- | --- | --- |
| <a id="DAENT-ENTI-4/DAATT-ATTR-2/DATAA-CONS-1"></a>DATAA-CONS-1 | sku-format | Required | No | Unique | required, pattern:^[A-Z0-9]{4}-[A-Z0-9]{4}$ | `^[A-Z0-9]{4}-[A-Z0-9]{4}$` |

:::

###### <!--[DAATT-SECU]--> <a id="DAENT-ENTI-4/DAATT-ATTR-2/DAATT-SECU"></a> Security Classification

| TomSpecField | Value |
| --- | --- |
| SensitivityLevel | [DCLSE-ITEM-1](#DCLSE-ITEM-1) |
| IsPii | false |

##### <!--[DAATT-ATTR-3]--> <a id="DAENT-ENTI-4/DAATT-ATTR-3"></a> name

[Also in [SBP DAATT-ATTR-3](meridian_order_management.tomspecs.md#DAENT-ENTI-4/DAATT-ATTR-3), held here]{.linked}

###### <!--[DAATT-IDEN]--> <a id="DAENT-ENTI-4/DAATT-ATTR-3/DAATT-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| ColumnName | name |

Description: Product display name.

###### <!--[DAATT-DATA]--> <a id="DAENT-ENTI-4/DAATT-ATTR-3/DAATT-DATA"></a> Data Type Spec

| TomSpecField | Value |
| --- | --- |
| DataType | string |
| PhysicalType | varchar(200) |

###### <!--[DAATT-SECU]--> <a id="DAENT-ENTI-4/DAATT-ATTR-3/DAATT-SECU"></a> Security Classification

| TomSpecField | Value |
| --- | --- |
| SensitivityLevel | [DCLSE-ITEM-1](#DCLSE-ITEM-1) |
| IsPii | false |

#### <!--[KEATT-KEYA-LST]--> <a id="DAENT-ENTI-4/KEATT-KEYA-LST"></a> Key Attributes

::: {.records}

| Id | Title | KeyType | KeyColumns | Description |
| --- | --- | --- | --- | --- |
| <a id="DAENT-ENTI-4/KEATT-KEYA-1"></a>KEATT-KEYA-1 | pk_product | Primary | product_id | Primary key of the product. |

:::

## <!--[ENREL]--> <a id="ENREL"></a> Entity Relationships

[Also in [SBP ENREL](meridian_order_management.tomspecs.md#ENREL), held here]{.linked}

The foreign-key relationships binding the ordering core together.

### <!--[ENRLE-ITEM-LST]--> <a id="ENRLE-ITEM-LST"></a> Items

#### <!--[ENRLE-ITEM-1]--> <a id="ENRLE-ITEM-1"></a> Order-owns-Lines

[Also in [SBP ENRLE-ITEM-1](meridian_order_management.tomspecs.md#ENRLE-ITEM-1), held here]{.linked}

##### <!--[ENRLE-IDEN]--> <a id="ENRLE-ITEM-1/ENRLE-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| RelationshipType | Composition |
| BusinessJustification | Maintains referential integrity across the ordering core. |
| ImplementationType | Foreign Key |

Description: An order owns one or more order lines.

##### <!--[ENRLE-CARD]--> <a id="ENRLE-ITEM-1/ENRLE-CARD"></a> Cardinality

| TomSpecField | Value |
| --- | --- |
| SourceCardinality | 1 |
| TargetCardinality | 1..* |

##### <!--[ENRLE-NAVI]--> <a id="ENRLE-ITEM-1/ENRLE-NAVI"></a> Navigation

| TomSpecField | Value |
| --- | --- |
| Navigability | Bidirectional |
| ForeignKeyLocation | target |
| ForeignKeyAttribute | [DAATT-ATTR-ORDER-LINE-ORDER-ID](#DAENT-ENTI-2/DAATT-ATTR-ORDER-LINE-ORDER-ID) |

##### <!--[ENRLE-SOUR-REF]--> <a id="ENRLE-ITEM-1/ENRLE-SOUR-REF"></a> Source Entity Ref

| TomSpecField | Value |
| --- | --- |
| Ref | [DAENT-ENTI-1](#DAENT-ENTI-1) |

##### <!--[ENRLE-TARG-REF]--> <a id="ENRLE-ITEM-1/ENRLE-TARG-REF"></a> Target Entity Ref

| TomSpecField | Value |
| --- | --- |
| Ref | [DAENT-ENTI-2](#DAENT-ENTI-2) |

#### <!--[ENRLE-ITEM-2]--> <a id="ENRLE-ITEM-2"></a> Order-placed-by-Customer

[Also in [SBP ENRLE-ITEM-2](meridian_order_management.tomspecs.md#ENRLE-ITEM-2), held here]{.linked}

##### <!--[ENRLE-IDEN]--> <a id="ENRLE-ITEM-2/ENRLE-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| RelationshipType | Association |
| BusinessJustification | Maintains referential integrity across the ordering core. |
| ImplementationType | Foreign Key |

Description: Each order is placed by exactly one customer.

##### <!--[ENRLE-CARD]--> <a id="ENRLE-ITEM-2/ENRLE-CARD"></a> Cardinality

| TomSpecField | Value |
| --- | --- |
| SourceCardinality | * |
| TargetCardinality | 1 |

##### <!--[ENRLE-NAVI]--> <a id="ENRLE-ITEM-2/ENRLE-NAVI"></a> Navigation

| TomSpecField | Value |
| --- | --- |
| Navigability | Bidirectional |
| ForeignKeyLocation | source |
| ForeignKeyAttribute | [DAATT-ATTR-ORDER-CUSTOMER-ID](#DAENT-ENTI-1/DAATT-ATTR-ORDER-CUSTOMER-ID) |

##### <!--[ENRLE-SOUR-REF]--> <a id="ENRLE-ITEM-2/ENRLE-SOUR-REF"></a> Source Entity Ref

| TomSpecField | Value |
| --- | --- |
| Ref | [DAENT-ENTI-1](#DAENT-ENTI-1) |

##### <!--[ENRLE-TARG-REF]--> <a id="ENRLE-ITEM-2/ENRLE-TARG-REF"></a> Target Entity Ref

| TomSpecField | Value |
| --- | --- |
| Ref | [DAENT-ENTI-3](#DAENT-ENTI-3) |

#### <!--[ENRLE-ITEM-3]--> <a id="ENRLE-ITEM-3"></a> Line-references-Product

[Also in [SBP ENRLE-ITEM-3](meridian_order_management.tomspecs.md#ENRLE-ITEM-3), held here]{.linked}

##### <!--[ENRLE-IDEN]--> <a id="ENRLE-ITEM-3/ENRLE-IDEN"></a> Identity

| TomSpecField | Value |
| --- | --- |
| RelationshipType | Association |
| BusinessJustification | Maintains referential integrity across the ordering core. |
| ImplementationType | Foreign Key |

Description: Each order line references exactly one product.

##### <!--[ENRLE-CARD]--> <a id="ENRLE-ITEM-3/ENRLE-CARD"></a> Cardinality

| TomSpecField | Value |
| --- | --- |
| SourceCardinality | * |
| TargetCardinality | 1 |

##### <!--[ENRLE-NAVI]--> <a id="ENRLE-ITEM-3/ENRLE-NAVI"></a> Navigation

| TomSpecField | Value |
| --- | --- |
| Navigability | Bidirectional |
| ForeignKeyLocation | source |
| ForeignKeyAttribute | [DAATT-ATTR-ORDER-LINE-PRODUCT-ID](#DAENT-ENTI-2/DAATT-ATTR-ORDER-LINE-PRODUCT-ID) |

##### <!--[ENRLE-SOUR-REF]--> <a id="ENRLE-ITEM-3/ENRLE-SOUR-REF"></a> Source Entity Ref

| TomSpecField | Value |
| --- | --- |
| Ref | [DAENT-ENTI-2](#DAENT-ENTI-2) |

##### <!--[ENRLE-TARG-REF]--> <a id="ENRLE-ITEM-3/ENRLE-TARG-REF"></a> Target Entity Ref

| TomSpecField | Value |
| --- | --- |
| Ref | [DAENT-ENTI-4](#DAENT-ENTI-4) |

## <!--[DATCL]--> <a id="DATCL"></a> Data Classification

[Also in [SBP DATCL](meridian_order_management.tomspecs.md#DATCL), held here]{.linked}

### <!--[DCLSE-ITEM-LST]--> <a id="DCLSE-ITEM-LST"></a> Items

#### <!--[DCLSE-ITEM-1]--> <a id="DCLSE-ITEM-1"></a> Internal

[Also in [SBP DCLSE-ITEM-1](meridian_order_management.tomspecs.md#DCLSE-ITEM-1), held here]{.linked}

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="DCLSE-ITEM-1/DCLSE-IDEN"></a>DCLSE-IDEN | ClassificationLevel | Internal |
| | Description | Internal data of the ordering core. |

#### <!--[DCLSE-ITEM-2]--> <a id="DCLSE-ITEM-2"></a> Confidential

[Also in [SBP DCLSE-ITEM-2](meridian_order_management.tomspecs.md#DCLSE-ITEM-2), held here]{.linked}

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="DCLSE-ITEM-2/DCLSE-IDEN"></a>DCLSE-IDEN | ClassificationLevel | Confidential |
| | Description | Confidential data of the ordering core. |

## <!--[DOMEN]--> <a id="DOMEN"></a> Domain Enum Registry

[Also in [SBP DOMEN](meridian_order_management.tomspecs.md#DOMEN), held here]{.linked}

### <!--[DMENE-ENUM-LST]--> <a id="DMENE-ENUM-LST"></a> Enums

#### <!--[DMENE-ENUM-1]--> <a id="DMENE-ENUM-1"></a> OrderChannel

[Also in [SBP DMENE-ENUM-1](meridian_order_management.tomspecs.md#DMENE-ENUM-1), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| EnumName | OrderChannel |
| Description | The capture channel an order arrived through. Types the Order.channel attribute. |
| BackingType | String |

##### <!--[DMEVA-VALU-LST]--> <a id="DMENE-ENUM-1/DMEVA-VALU-LST"></a> Values

::: {.records}

| Id | Title | ValueId | BackingValue | CopyKey | Description |
| --- | --- | --- | --- | --- | --- |
| <a id="DMENE-ENUM-1/DMEVA-VALU-1"></a>DMEVA-VALU-1 | edi | edi | EDI | enum.orderChannel.edi | The wholesale electronic data interchange channel. |
| <a id="DMENE-ENUM-1/DMEVA-VALU-2"></a>DMEVA-VALU-2 | rest | rest | REST | enum.orderChannel.rest | The public REST order API. |

:::

#### <!--[DMENE-ENUM-2]--> <a id="DMENE-ENUM-2"></a> OrderStatus

[Also in [SBP DMENE-ENUM-2](meridian_order_management.tomspecs.md#DMENE-ENUM-2), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| EnumName | OrderStatus |
| Description | The order lifecycle state (Captured -> Validated -> Priced -> Reserved -> Confirmed -> Fulfilled -> Closed, with Hold and Cancelled). Types the Order.status attribute. |
| BackingType | String |
| DefaultValue | captured |

##### <!--[DMEVA-VALU-LST]--> <a id="DMENE-ENUM-2/DMEVA-VALU-LST"></a> Values

::: {.records}

| Id | Title | ValueId | BackingValue | CopyKey | Description |
| --- | --- | --- | --- | --- | --- |
| <a id="DMENE-ENUM-2/DMEVA-VALU-1"></a>DMEVA-VALU-1 | captured | captured | Captured | enum.orderStatus.captured | Accepted from EDI or REST; lifecycle entry state. |
| <a id="DMENE-ENUM-2/DMEVA-VALU-2"></a>DMEVA-VALU-2 | validated | validated | Validated | enum.orderStatus.validated | Customer and product references verified. |
| <a id="DMENE-ENUM-2/DMEVA-VALU-3"></a>DMEVA-VALU-3 | priced | priced | Priced | enum.orderStatus.priced | Unit prices snapshotted onto every line. |
| <a id="DMENE-ENUM-2/DMEVA-VALU-4"></a>DMEVA-VALU-4 | reserved | reserved | Reserved | enum.orderStatus.reserved | Stock reserved for every line. |
| <a id="DMENE-ENUM-2/DMEVA-VALU-5"></a>DMEVA-VALU-5 | confirmed | confirmed | Confirmed | enum.orderStatus.confirmed | Confirmed to the customer with a fulfilment window. |
| <a id="DMENE-ENUM-2/DMEVA-VALU-6"></a>DMEVA-VALU-6 | fulfilled | fulfilled | Fulfilled | enum.orderStatus.fulfilled | Dispatched; the public tracking page reflects it. |
| <a id="DMENE-ENUM-2/DMEVA-VALU-7"></a>DMEVA-VALU-7 | closed | closed | Closed | enum.orderStatus.closed | Invoiced and complete; terminal state. |
| <a id="DMENE-ENUM-2/DMEVA-VALU-8"></a>DMEVA-VALU-8 | hold | hold | Hold | enum.orderStatus.hold | Awaiting manual review; resumes at the transition that placed it on hold. |
| <a id="DMENE-ENUM-2/DMEVA-VALU-9"></a>DMEVA-VALU-9 | cancelled | cancelled | Cancelled | enum.orderStatus.cancelled | Cancelled before dispatch, with an audited reason; terminal state. |

:::

## <!--[ERCRG]--> <a id="ERCRG"></a> Error Code Registry

[Also in [SBP ERCRG](meridian_order_management.tomspecs.md#ERCRG), held here]{.linked}

The shared application error codes the Result envelope's error arm carries.

### <!--[ERCEN-CODE-LST]--> <a id="ERCEN-CODE-LST"></a> Error Codes

#### <!--[ERCEN-CODE-1]--> <a id="ERCEN-CODE-1"></a> Validation failed

[Also in [SBP ERCEN-CODE-1](meridian_order_management.tomspecs.md#ERCEN-CODE-1), held here]{.linked}

A request member failed its declared validation rules; field-level details name the offending members.

| TomSpecField | Value |
| --- | --- |
| Code | VALIDATION_FAILED |
| Category | Validation |
| Severity | Error |
| Retryable | false |
| CopyKey | screen.order.amend.error |

#### <!--[ERCEN-CODE-2]--> <a id="ERCEN-CODE-2"></a> Order already dispatched

[Also in [SBP ERCEN-CODE-2](meridian_order_management.tomspecs.md#ERCEN-CODE-2), held here]{.linked}

The order left the amendable window before the command arrived (FR-05: amendments only before dispatch).

| TomSpecField | Value |
| --- | --- |
| Code | ORDER_ALREADY_DISPATCHED |
| Category | BusinessRule |
| Severity | Error |
| Retryable | false |
| CopyKey | screen.order.amend.error |

#### <!--[ERCEN-CODE-3]--> <a id="ERCEN-CODE-3"></a> Order version conflict

[Also in [SBP ERCEN-CODE-3](meridian_order_management.tomspecs.md#ERCEN-CODE-3), held here]{.linked}

The order changed between the clerk's read and the amendment; the client reloads and may retry.

| TomSpecField | Value |
| --- | --- |
| Code | ORDER_VERSION_CONFLICT |
| Category | Conflict |
| Severity | Warning |
| Retryable | true |
| CopyKey | error.order.versionConflict |

## <!--[RSLTE]--> <a id="RSLTE"></a> Result Envelope

[Also in [SBP RSLTE](meridian_order_management.tomspecs.md#RSLTE), held here]{.linked}

Every operation returns this one envelope: a success arm carrying the operation's response members, or an error arm carrying a code from the error code registry.

| TomSpecField | Value |
| --- | --- |
| DiscriminatorField | success |
| SuccessArm | value |
| ErrorArm | error |
| Retryable | true |
| Severity | Info \| Warning \| Error \| Fatal |

### <!--[RSFDE-FLDD-LST]--> <a id="RSFDE-FLDD-LST"></a> Field Details

::: {.records}

| Id | Title | FieldPath | ErrorCodeRef | Message |
| --- | --- | --- | --- | --- |
| <a id="RSFDE-FLDD-1"></a>RSFDE-FLDD-1 | Invalid quantity detail | newQuantity | VALIDATION_FAILED | The quantity must be a positive whole number |

:::

## <!--[MSGKR]--> <a id="MSGKR"></a> Message Key Registry

[Also in [SBP MSGKR](meridian_order_management.tomspecs.md#MSGKR), held here]{.linked}

### <!--[MSGKE-MKEY-LST]--> <a id="MSGKE-MKEY-LST"></a> Message Keys

::: {.records}

| Id | Title | Key | DefaultCopy | Placeholders | Description |
| --- | --- | --- | --- | --- | --- |
| <a id="MSGKE-MKEY-1"></a>MSGKE-MKEY-1 | Work list title | screen.orders.title | Orders | | Page title of the order work list (SCR-01). |
| <a id="MSGKE-MKEY-2"></a>MSGKE-MKEY-2 | State filter label | screen.orders.filter.state | State | | Label of the state selector on the work list filter bar. |
| <a id="MSGKE-MKEY-3"></a>MSGKE-MKEY-3 | State filter hint | screen.orders.filter.state.hint | Show only orders in the selected lifecycle state | | Helper text of the state selector. |
| <a id="MSGKE-MKEY-4"></a>MSGKE-MKEY-4 | Open order action | screen.orders.action.open | Open | | Row action that navigates from the work list to order detail. |
| <a id="MSGKE-MKEY-5"></a>MSGKE-MKEY-5 | Refresh work list action | screen.orders.action.refresh | Refresh | | Header action that loads the work list again. |
| <a id="MSGKE-MKEY-6"></a>MSGKE-MKEY-6 | Empty queue message | screen.orders.empty | No orders match the selected state filter | | Shown on the work list when the filtered queue is empty, and as the status column's empty-data copy. |
| <a id="MSGKE-MKEY-7"></a>MSGKE-MKEY-7 | Clear filter action | screen.orders.empty.action.clear | Clear filter | | Recovery action offered on the empty work list. |
| <a id="MSGKE-MKEY-8"></a>MSGKE-MKEY-8 | Order detail title | screen.order.title | Order {orderId} | orderId | Page title of order detail (SCR-02). |
| <a id="MSGKE-MKEY-9"></a>MSGKE-MKEY-9 | Amend line action | screen.order.action.amend | Amend line | | Submit action on an order line. |
| <a id="MSGKE-MKEY-10"></a>MSGKE-MKEY-10 | Release hold action | screen.order.action.release | Release hold | | Header action that releases a credit or stock hold. |
| <a id="MSGKE-MKEY-11"></a>MSGKE-MKEY-11 | Amendment rejected message | screen.order.amend.error | The amendment could not be applied | | Shown on order detail when a line amendment fails validation or reservation. |
| <a id="MSGKE-MKEY-12"></a>MSGKE-MKEY-12 | Retry amendment action | screen.order.amend.action.retry | Retry | | Recovery action offered after a rejected amendment. |
| <a id="MSGKE-MKEY-13"></a>MSGKE-MKEY-13 | Version conflict message | error.order.versionConflict | The order changed while you were editing; reload and retry | | Copy of the ORDER_VERSION_CONFLICT error code. |
| <a id="MSGKE-MKEY-14"></a>MSGKE-MKEY-14 | Amend line operation description | op.order.amendLine | Re-prices and re-reserves an amended order line | | Description of the amendOrderLine server operation. |
| <a id="MSGKE-MKEY-15"></a>MSGKE-MKEY-15 | Work list operation description | op.order.fetchWorkList | Fetches a state-filtered page of the order work list | | Description of the fetchOrderWorkList server operation. |
| <a id="MSGKE-MKEY-16"></a>MSGKE-MKEY-16 | Order channel EDI | enum.orderChannel.edi | EDI | | The label of the order channel edi. |
| <a id="MSGKE-MKEY-17"></a>MSGKE-MKEY-17 | Order channel REST | enum.orderChannel.rest | REST | | The label of the order channel rest. |
| <a id="MSGKE-MKEY-18"></a>MSGKE-MKEY-18 | Order status Captured | enum.orderStatus.captured | Captured | | The label of the order status captured. |
| <a id="MSGKE-MKEY-19"></a>MSGKE-MKEY-19 | Order status Validated | enum.orderStatus.validated | Validated | | The label of the order status validated. |
| <a id="MSGKE-MKEY-20"></a>MSGKE-MKEY-20 | Order status Priced | enum.orderStatus.priced | Priced | | The label of the order status priced. |
| <a id="MSGKE-MKEY-21"></a>MSGKE-MKEY-21 | Order status Reserved | enum.orderStatus.reserved | Reserved | | The label of the order status reserved. |
| <a id="MSGKE-MKEY-22"></a>MSGKE-MKEY-22 | Order status Confirmed | enum.orderStatus.confirmed | Confirmed | | The label of the order status confirmed. |
| <a id="MSGKE-MKEY-23"></a>MSGKE-MKEY-23 | Order status Fulfilled | enum.orderStatus.fulfilled | Fulfilled | | The label of the order status fulfilled. |
| <a id="MSGKE-MKEY-24"></a>MSGKE-MKEY-24 | Order status Closed | enum.orderStatus.closed | Closed | | The label of the order status closed. |
| <a id="MSGKE-MKEY-25"></a>MSGKE-MKEY-25 | Order status On hold | enum.orderStatus.hold | On hold | | The label of the order status hold. |
| <a id="MSGKE-MKEY-26"></a>MSGKE-MKEY-26 | Order status Cancelled | enum.orderStatus.cancelled | Cancelled | | The label of the order status cancelled. |

:::

## <!--[SVOPR]--> <a id="SVOPR"></a> Server Operation Registry

[Also in [SBP SVOPR](meridian_order_management.tomspecs.md#SVOPR), held here]{.linked}

The application's own operation surface. Both operations return the shared
Result envelope; the client-side handling of each call is stated on the
interaction step that cites the operation.

### <!--[SVOPE-OPER-LST]--> <a id="SVOPE-OPER-LST"></a> Operations

#### <!--[SVOPE-OPER-1]--> <a id="SVOPE-OPER-1"></a> Amend Order Line

[Also in [SBP SVOPE-OPER-1](meridian_order_management.tomspecs.md#SVOPE-OPER-1), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| OperationName | amendOrderLine |
| DescriptionKey | op.order.amendLine |
| PrimaryDataEntity | OrderLine |
| ErrorCodes | VALIDATION_FAILED, ORDER_ALREADY_DISPATCHED, ORDER_VERSION_CONFLICT |

Purpose: Applies a quantity change to one order line before dispatch, re-pricing and re-reserving only the affected line under optimistic concurrency.

##### <!--[AZREQ]--> <a id="SVOPE-OPER-1/AZREQ"></a> Authorization

| TomSpecField | Value |
| --- | --- |
| RequirementKind | role |

Rationale: Amending a line is a clerk action on the order queue; the supervisor role inherits it via Order Clerk.

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="SVOPE-OPER-1/AZREQ/AZREQ-ROLE"></a>AZREQ-ROLE | Roles | Order Clerk |

##### <!--[SVOPM-REQM-LST]--> <a id="SVOPE-OPER-1/SVOPM-REQM-LST"></a> Request Members

::: {.records}

| Id | Title | MemberType | Required | Description |
| --- | --- | --- | --- | --- |
| <a id="SVOPE-OPER-1/SVOPM-REQM-1"></a>SVOPM-REQM-1 | orderId | Text | true | The order the amended line belongs to. |
| <a id="SVOPE-OPER-1/SVOPM-REQM-2"></a>SVOPM-REQM-2 | lineId | Text | true | The line whose quantity changes. |
| <a id="SVOPE-OPER-1/SVOPM-REQM-3"></a>SVOPM-REQM-3 | newQuantity | Integer | true | The new ordered quantity; must satisfy the quantity-positive constraint on OrderLine.quantity. |
| <a id="SVOPE-OPER-1/SVOPM-REQM-4"></a>SVOPM-REQM-4 | orderVersion | Integer | true | The order version the clerk read; a stale version is rejected with ORDER_VERSION_CONFLICT. |
| <a id="SVOPE-OPER-1/SVOPM-REQM-5"></a>SVOPM-REQM-5 | justification | Text | false | The clerk's justification note, when one was entered. |

:::

##### <!--[SVOPM-RESM-LST]--> <a id="SVOPE-OPER-1/SVOPM-RESM-LST"></a> Response Members

::: {.records}

| Id | Title | MemberType | Required | Description |
| --- | --- | --- | --- | --- |
| <a id="SVOPE-OPER-1/SVOPM-RESM-1"></a>SVOPM-RESM-1 | unitPrice | Decimal | true | The fresh price snapshot applied to the amended line. |
| <a id="SVOPE-OPER-1/SVOPM-RESM-2"></a>SVOPM-RESM-2 | reserved | Boolean | true | Whether stock was re-reserved for the amended line. |
| <a id="SVOPE-OPER-1/SVOPM-RESM-3"></a>SVOPM-RESM-3 | orderStatus | Text | true | The order state after the amendment (Confirmed when fully satisfied); a value of the OrderStatus domain enum. |
| <a id="SVOPE-OPER-1/SVOPM-RESM-4"></a>SVOPM-RESM-4 | orderVersion | Integer | true | The order version after the amendment, for the next optimistic write. |

:::

##### <!--[SVOCT]--> <a id="SVOPE-OPER-1/SVOCT"></a> Controls

| TomSpecField | Value |
| --- | --- |
| RateLimitClass | interactive |
| ApiStyle | tomPost |

#### <!--[SVOPE-OPER-2]--> <a id="SVOPE-OPER-2"></a> Fetch Order Work List

[Also in [SBP SVOPE-OPER-2](meridian_order_management.tomspecs.md#SVOPE-OPER-2), held here]{.linked}

| TomSpecField | Value |
| --- | --- |
| OperationName | fetchOrderWorkList |
| DescriptionKey | op.order.fetchWorkList |
| PrimaryDataEntity | Order |
| ErrorCodes | VALIDATION_FAILED |

Purpose: Returns one state-filtered page of the order work list in queue order.

##### <!--[AZREQ]--> <a id="SVOPE-OPER-2/AZREQ"></a> Authorization

| TomSpecField | Value |
| --- | --- |
| RequirementKind | role |

Rationale: The work list exposes every open order, so the query is limited to the two roles that work the queue.

| Section | TomSpecField | Value |
| --- | --- | --- |
| <a id="SVOPE-OPER-2/AZREQ/AZREQ-ROLE"></a>AZREQ-ROLE | Roles | Order Clerk, Order Supervisor |

##### <!--[SVOPM-REQM-LST]--> <a id="SVOPE-OPER-2/SVOPM-REQM-LST"></a> Request Members

::: {.records}

| Id | Title | MemberType | Required | DomainEnum | Description |
| --- | --- | --- | --- | --- | --- |
| <a id="SVOPE-OPER-2/SVOPM-REQM-1"></a>SVOPM-REQM-1 | stateFilter | DomainEnum | false | OrderStatus | Show only orders in this lifecycle state; absent means every open state. |
| <a id="SVOPE-OPER-2/SVOPM-REQM-2"></a>SVOPM-REQM-2 | page | Integer | false | | Zero-based page index; defaults to the first page. |

:::

##### <!--[SVOPM-RESM-LST]--> <a id="SVOPE-OPER-2/SVOPM-RESM-LST"></a> Response Members

::: {.records}

| Id | Title | MemberType | MultiValued | Required | DataEntity | Description |
| --- | --- | --- | --- | --- | --- | --- |
| <a id="SVOPE-OPER-2/SVOPM-RESM-1"></a>SVOPM-RESM-1 | orders | DataEntity | true | true | Order | The page of matching orders in queue order. |
| <a id="SVOPE-OPER-2/SVOPM-RESM-2"></a>SVOPM-RESM-2 | totalCount | Integer | | true | | Total matching orders across all pages. |

:::

##### <!--[SVOCT]--> <a id="SVOPE-OPER-2/SVOCT"></a> Controls

| TomSpecField | Value |
| --- | --- |
| RateLimitClass | interactive |

### <!--[RLCLS-CLAS-LST]--> <a id="RLCLS-CLAS-LST"></a> Rate Limit Classes

::: {.records}

| Id | ClassName | Limit | Window | Scope |
| --- | --- | --- | --- | --- |
| <a id="RLCLS-CLAS-1"></a>RLCLS-CLAS-1 | interactive | 120 | 1 minute | per user |

:::
