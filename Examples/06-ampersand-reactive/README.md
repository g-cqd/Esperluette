# 06 · Ampersand Reactive Board

A self-contained live web application built with **EsperluetteHTML** + **Ampersand** + **AemiCSS** + **AemiHTTP**.

This example shows how to step up from a zero-JavaScript static site to an interactive, streaming, capability-checked web app — while keeping **zero raw HTML strings**, **zero raw CSS strings**, and **zero `innerHTML` sinks**.

## What This Example Demonstrates

1. **`AmpersandThemeBundle.compile` (`BoardTheme.swift`)** — compiles and compacts a typed `AemiCSS` stylesheet once at startup so HTML, CSS, and compiled client JS always agree on class names.
2. **`ClientProjection` & `Authorized<Cap>` (`BoardModels.swift`)** — separates internal server records (which hold private audit notes) from client-safe projections, and requires an unforgeable `Authorized<ManageTasksCapability>` proof before mutating state.
3. **`Signal<T>`, `Derived<T>`, `ReactiveText`, `ReactiveClassToggle`, `ReactiveActionTrigger`, `ReactiveForEach` (`BoardPage.swift`)** — declares client state, derived counters, class toggles, delegated clicks, and keyed-LIS `<template>` lists in typed Swift, compiled into a deterministic ES module with SHA-256 SRI/CSP hashes.
4. **`AmpersandDocument.render`, `ReactiveStreamingSSR.streamDocument`, and `AmpersandHTTP` (`AppMain.swift`)** — flushes the HTML shell immediately, streams an asynchronous `AsyncSlot` out of order, and enforces strict Content-Security-Policy + Trusted Types headers.

## Run It

```sh
cd Examples/06-ampersand-reactive
swift run App --verify     # Run built-in self-verification (HTML, CSS, IR, RBAC, HLC rebase)
swift run App              # Start live HTTP server at http://127.0.0.1:8080/
```
