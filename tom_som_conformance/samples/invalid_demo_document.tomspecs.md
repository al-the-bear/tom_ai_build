<!-- docspec: demo-document/1.0 -->
# <!--[D00]--> Demo Document

INVALID ON PURPOSE. Do not repair. See samples/README.md.

## <!--[D00-OVR]--> Overview

## <!--[D00-HDR]--> Header

Reviewer: bob

## <!--[GOALS]--> Goals

### <!--[GOAL-ITEM-B]--> Goal with a non-numeric id

First goal.

### <!--[GSUM]--> Summary

Short.

### <!--[GSUM]--> Second summary

This summary body is far longer than the twenty characters allowed.

## <!--[GOALS-2]--> Goals without items

No goal items at all.

## <!--[STEPS]--> Steps

### <!--[STEP-1]--> The only step

One step, where the schema demands two.

## <!--[DIAG]--> Diagram

No fenced block here.

## <!--[EMBS]--> Embedded sections

### <!--[EMB-MISSING]--> No yaml block

Text only, where the section demands one fenced yaml block.

### <!--[EMB-PARSE]--> A key that is not a string

```yaml
- id: E-1
  title: First
  7: seven
```

### <!--[EMB-COMMENTED]--> A comment

```yaml
- id: E-1
  title: First # a remark
```

### <!--[EMB-TWICE]--> The same id twice

```yaml
- id: E-1
  title: First
- id: E-1
  title: Again
```

### <!--[EMB-WRONG]--> A title that is no string

```yaml
- id: E-1
  title: 42
```

### <!--[LOST]--> A schema that is not there

```yaml
- id: E-1
```

### <!--[FREE]--> A schema keyword not supported

```yaml
- id: E-1
  title: First
```

## <!--[XYZ-1]--> Section of no known type

Body.

## Heading with no headline comment

Body.

## <!--[D00-OVR-2]--> Overview again, after the other sections

Out of the order of the document sections.
